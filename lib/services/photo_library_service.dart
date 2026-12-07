import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/photo_model.dart';
import 'app_logger.dart';
import 'media_metadata_service.dart';
import 'storage/json_file_store.dart';

class PhotoLibraryService {
  static const String _customPathsKey = 'photo_custom_scan_paths';
  static const String _excludePathsKey = 'photo_exclude_paths';
  static const String _cacheFileName = 'photo_library';

  static const List<String> _photoExtensions = [
    '.jpg',
    '.jpeg',
    '.jpe',
    '.png',
    '.webp',
    '.bmp',
    '.gif',
    '.heic',
    '.heif',
    '.avif',
    '.tif',
    '.tiff',
  ];

  // 小于该体积的图片多为图标、缩略图缓存，扫描时忽略
  static const int _minFileSize = 8 * 1024;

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

  Future<List<PhotoModel>> loadCachedPhotos() async {
    final items = await JsonFileStore.readList(_cacheFileName);
    final photos = <PhotoModel>[];
    for (final item in items) {
      try {
        photos.add(PhotoModel.fromJson(item));
      } catch (_) {}
    }
    AppLog.debug('从缓存加载图片：${photos.length} 张', tag: '图片');
    return photos;
  }

  Future<void> savePhotos(List<PhotoModel> photos) {
    AppLog.debug('保存图片缓存：${photos.length} 张', tag: '图片');
    return JsonFileStore.writeList(
      _cacheFileName,
      [for (final photo in photos) photo.toJson()],
    );
  }

  Future<void> clearCache() => JsonFileStore.delete(_cacheFileName);

  Future<List<PhotoModel>> getAllPhotos() async {
    final excludePaths = await getExcludePaths();
    final photos = <PhotoModel>[];

    for (final path in await getCustomPaths()) {
      photos.addAll(await scanPath(path, excludePaths: excludePaths));
    }

    final seen = <String>{};
    final merged = <PhotoModel>[];
    for (final photo in photos) {
      if (seen.add(photo.path)) merged.add(photo);
    }
    AppLog.debug('图片库扫描完成：共 ${merged.length} 张', tag: '图片');
    return merged;
  }

  Future<List<PhotoModel>> scanPath(
    String path, {
    List<String> excludePaths = const [],
  }) async {
    final photos = <PhotoModel>[];
    final dir = Directory(path);

    if (!await dir.exists()) return photos;
    if (_isUnderExcludedPath(path, excludePaths)) return photos;

    try {
      final contents = await dir.list(recursive: true).toList();
      final candidates = <File>[];

      for (final entity in contents) {
        if (entity is! File) continue;

        final filePath = entity.path;
        final lowerPath = filePath.toLowerCase();

        if (_isUnderExcludedPath(filePath, excludePaths)) continue;
        if (_isHiddenPath(filePath)) continue;
        if (!_isPhotoFile(lowerPath)) continue;

        candidates.add(entity);
      }

      const batchSize = 12;
      for (var i = 0; i < candidates.length; i += batchSize) {
        final end = i + batchSize > candidates.length
            ? candidates.length
            : i + batchSize;
        final batch = await Future.wait(
          candidates.sublist(i, end).map((file) => _buildPhotoFromFile(file)),
        );
        for (final photo in batch) {
          if (photo != null) photos.add(photo);
        }
      }
      AppLog.debug('扫描图片目录 $path：${photos.length} 张', tag: '图片');
    } catch (e, s) {
      AppLog.warn('扫描图片目录失败：$path', tag: '图片', error: e, stackTrace: s);
    }

    return photos;
  }

  Future<PhotoModel?> _buildPhotoFromFile(File file) async {
    try {
      final size = await file.length();
      if (size < _minFileSize) return null;

      final filePath = file.path;
      final fileName = filePath.split(Platform.pathSeparator).last;
      final dotIndex = fileName.lastIndexOf('.');
      final title = dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
      final parentPath = file.parent.path;

      final metadata = await MediaMetadataService.loadImage(filePath);

      return PhotoModel(
        id: filePath.hashCode,
        title: title,
        path: filePath,
        folder: _folderName(parentPath),
        folderPath: parentPath,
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

  bool _isPhotoFile(String lowerPath) {
    return _photoExtensions.any((ext) => lowerPath.endsWith(ext));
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
