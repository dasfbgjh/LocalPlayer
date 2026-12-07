import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/video_model.dart';
import 'app_logger.dart';
import 'media_metadata_service.dart';
import 'storage/json_file_store.dart';

// 视频封面抽帧加载器，带内存缓存与并发去重
class VideoThumbnailService {
  static const MethodChannel _channel =
      MethodChannel('com.example.lp/media/methods');
  static const int _thumbWidth = 480;
  static const int _thumbHeight = 270;

  static final Map<String, Uint8List?> _cache = {};
  static final Map<String, Future<Uint8List?>> _pending = {};

  static Uint8List? cached(String path) => _cache[path];

  static Future<Uint8List?> load(String path) {
    if (_cache.containsKey(path)) {
      return Future.value(_cache[path]);
    }

    final pending = _pending[path];
    if (pending != null) return pending;

    final future = _fetch(path);
    _pending[path] = future;
    return future;
  }

  static Future<Uint8List?> _fetch(String path) async {
    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'videoThumbnail',
        {
          'path': path,
          'width': _thumbWidth,
          'height': _thumbHeight,
        },
      );
      _cache[path] = bytes;
      return bytes;
    } on PlatformException {
      _cache[path] = null;
      return null;
    } on MissingPluginException {
      _cache[path] = null;
      return null;
    } finally {
      _pending.remove(path);
    }
  }
}

class VideoLibraryService {
  static const String _customPathsKey = 'video_custom_scan_paths';
  static const String _excludePathsKey = 'video_exclude_paths';
  static const String _cacheFileName = 'video_library';

  static const List<String> _videoExtensions = [
    '.mp4',
    '.mkv',
    '.avi',
    '.mov',
    '.wmv',
    '.flv',
    '.webm',
    '.m4v',
    '.3gp',
    '.ts',
    '.mpg',
    '.mpeg',
    '.rmvb',
    '.rm',
    '.vob',
    '.m2ts',
  ];

  Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    return Permission.storage.isGranted;
  }

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    if (await hasPermission()) return true;

    final manageStatus = await Permission.manageExternalStorage.request();
    if (manageStatus.isGranted) return true;

    final storageStatus = await Permission.storage.request();
    return storageStatus.isGranted;
  }

  Future<List<String>> getCustomPaths() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_customPathsKey) ?? [];
  }

  Future<void> addCustomPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_customPathsKey) ?? [];
    if (!paths.contains(path)) {
      paths.add(path);
      await prefs.setStringList(_customPathsKey, paths);
    }
  }

  Future<void> removeCustomPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_customPathsKey) ?? [];
    paths.remove(path);
    await prefs.setStringList(_customPathsKey, paths);
  }

  Future<List<String>> getExcludePaths() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_excludePathsKey) ?? [];
  }

  Future<void> addExcludePath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_excludePathsKey) ?? [];
    if (!paths.contains(path)) {
      paths.add(path);
      await prefs.setStringList(_excludePathsKey, paths);
    }
  }

  Future<void> removeExcludePath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_excludePathsKey) ?? [];
    paths.remove(path);
    await prefs.setStringList(_excludePathsKey, paths);
  }

  Future<List<VideoModel>> loadCachedVideos() async {
    final items = await JsonFileStore.readList(_cacheFileName);
    final videos = <VideoModel>[];
    for (final item in items) {
      try {
        videos.add(VideoModel.fromJson(item));
      } catch (_) {}
    }
    AppLog.debug('从缓存加载视频：${videos.length} 个', tag: '视频');
    return videos;
  }

  Future<void> saveVideos(List<VideoModel> videos) {
    AppLog.debug('保存视频缓存：${videos.length} 个', tag: '视频');
    return JsonFileStore.writeList(
      _cacheFileName,
      [for (final video in videos) video.toJson()],
    );
  }

  Future<void> clearCache() => JsonFileStore.delete(_cacheFileName);

  Future<List<VideoModel>> getAllVideos() async {
    final excludePaths = await getExcludePaths();
    final videos = <VideoModel>[];

    for (final path in await getCustomPaths()) {
      videos.addAll(await scanPath(path, excludePaths: excludePaths));
    }

    final seen = <String>{};
    final merged = <VideoModel>[];
    for (final video in videos) {
      if (seen.add(video.path)) merged.add(video);
    }
    AppLog.debug('视频库扫描完成：共 ${merged.length} 个', tag: '视频');
    return merged;
  }

  Future<List<VideoModel>> scanPath(
    String path, {
    List<String> excludePaths = const [],
  }) async {
    final videos = <VideoModel>[];
    final dir = Directory(path);

    if (!await dir.exists()) return videos;
    if (_isUnderExcludedPath(path, excludePaths)) return videos;

    try {
      final contents = await dir.list(recursive: true).toList();
      final candidates = <File>[];

      for (final entity in contents) {
        if (entity is! File) continue;

        final filePath = entity.path;
        final lowerPath = filePath.toLowerCase();

        if (_isUnderExcludedPath(filePath, excludePaths)) continue;
        if (_isHiddenPath(filePath)) continue;
        if (!_isVideoFile(lowerPath)) continue;

        candidates.add(entity);
      }

      const batchSize = 8;
      for (var i = 0; i < candidates.length; i += batchSize) {
        final end = i + batchSize > candidates.length
            ? candidates.length
            : i + batchSize;
        final batch = await Future.wait(
          candidates.sublist(i, end).map((file) => _buildVideoFromFile(file)),
        );
        for (final video in batch) {
          if (video != null) videos.add(video);
        }
      }
      AppLog.debug('扫描视频目录 $path：${videos.length} 个', tag: '视频');
    } catch (e, s) {
      AppLog.warn('扫描视频目录失败：$path', tag: '视频', error: e, stackTrace: s);
    }

    return videos;
  }

  Future<VideoModel?> _buildVideoFromFile(File file) async {
    try {
      final size = await file.length();
      if (size < 64 * 1024) return null;

      final filePath = file.path;
      final fileName = filePath.split(Platform.pathSeparator).last;
      final dotIndex = fileName.lastIndexOf('.');
      final title = dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
      final parentPath = file.parent.path;

      final metadata = await MediaMetadataService.loadVideo(filePath);

      return VideoModel(
        id: filePath.hashCode,
        title: title,
        path: filePath,
        folder: _folderName(parentPath),
        folderPath: parentPath,
        duration: metadata.duration,
        size: size,
        width: metadata.width > 0 ? metadata.width : null,
        height: metadata.height > 0 ? metadata.height : null,
      );
    } catch (_) {
      return null;
    }
  }

  String _folderName(String path) {
    final parts = path.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  bool _isVideoFile(String lowerPath) {
    return _videoExtensions.any((ext) => lowerPath.endsWith(ext));
  }

  bool _isHiddenPath(String path) {
    final segments = path.split(Platform.pathSeparator);
    return segments
        .any((segment) => segment.length > 1 && segment.startsWith('.'));
  }

  bool _isUnderExcludedPath(String path, List<String> excludePaths) {
    for (final excluded in excludePaths) {
      if (excluded.isEmpty) continue;
      if (path == excluded) return true;
      final prefix = excluded.endsWith(Platform.pathSeparator)
          ? excluded
          : '$excluded${Platform.pathSeparator}';
      if (path.startsWith(prefix)) return true;
    }
    return false;
  }
}
