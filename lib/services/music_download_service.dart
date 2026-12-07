import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/song_model.dart';
import 'app_logger.dart';
import 'audio_tag_writer.dart';
import 'media_metadata_service.dart';

// 在线音乐下载：把页面解析出的音频地址与歌词保存到本地目录。
// 目录优先选公共 Music 目录，权限不足时退回应用专属外部目录。
class MusicDownloadResult {
  final String? path;
  final String? lyricPath;
  final String? error;

  const MusicDownloadResult({this.path, this.lyricPath, this.error});

  bool get success => error == null && path != null;
}

class MusicDownloadService {
  static const String _folderName = 'LocalPlayer';
  static const String _publicRoot = '/storage/emulated/0/Music';
  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static const List<String> _audioExtensions = <String>[
    'mp3',
    'flac',
    'm4a',
    'aac',
    'ogg',
    'opus',
    'wav',
    'wma',
  ];

  // 封面单张最大 8MB，超过就放弃嵌入
  static const int _maxCoverBytes = 8 * 1024 * 1024;

  static Directory? _cachedDirectory;

  // 部分平台 CDN 会校验来源页，下载时带上对应站点 Referer
  static String refererFor(String source) {
    switch (source) {
      case 'kw':
        return 'http://www.kuwo.cn/';
      case 'kg':
        return 'https://www.kugou.com/';
      case 'tx':
        return 'https://y.qq.com/';
      case 'wy':
        return 'https://music.163.com/';
      case 'mg':
        return 'https://music.migu.cn/';
      default:
        return '';
    }
  }

  static Future<MusicDownloadResult> download({
    required String url,
    required String name,
    String singer = '',
    String album = '',
    String lyric = '',
    String cover = '',
    String referer = '',
    void Function(int received, int total)? onProgress,
  }) async {
    File? temp;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) {
        throw const FormatException('下载地址无效');
      }

      final directory = await _resolveDirectory();
      final baseName = _safeName(name, singer);
      final extension = _guessExtension(uri);
      final target = _uniqueTarget(directory, baseName, extension);

      temp = File('${target.path}.part');
      await _fetchToFile(uri, temp, referer: referer, onProgress: onProgress);
      await temp.rename(target.path);
      temp = null;

      String? lyricPath;
      final lyricText = lyric.trim();
      if (lyricText.isNotEmpty) {
        final lrc =
            File('${target.path.replaceAll(RegExp(r'\.[^.]+$'), '')}.lrc');
        await lrc.writeAsString(lyricText, flush: true);
        lyricPath = lrc.path;
      }

      await _embedCover(target.path,
          name: name,
          singer: singer,
          album: album,
          cover: cover,
          referer: referer);

      return MusicDownloadResult(path: target.path, lyricPath: lyricPath);
    } catch (e) {
      if (temp != null) {
        try {
          if (await temp.exists()) await temp.delete();
        } catch (_) {}
      }
      return MusicDownloadResult(error: _describe(e));
    }
  }

  // 下载管理页读取下载目录里的音频文件，按修改时间从新到旧
  static Future<List<SongModel>> listSongs() async {
    final directory = await _resolveDirectory();
    if (!await directory.exists()) return const <SongModel>[];

    final files = <File>[];
    try {
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        if (!_audioExtensions.any((ext) => lower.endsWith('.$ext'))) continue;
        files.add(entity);
      }
    } catch (_) {
      return const <SongModel>[];
    }

    // 元数据读取要走原生通道，分批并发避免一次性压满
    final songs = <SongModel>[];
    const batchSize = 8;
    for (var i = 0; i < files.length; i += batchSize) {
      final end = i + batchSize > files.length ? files.length : i + batchSize;
      final batch = await Future.wait(
        files.sublist(i, end).map(_buildSongFromFile),
      );
      for (final song in batch) {
        if (song != null) songs.add(song);
      }
    }

    songs.sort((a, b) => b.createdTime.compareTo(a.createdTime));
    return songs;
  }

  // 删除已下载的音频与同名歌词，歌词不存在时忽略
  static Future<void> deleteSong(SongModel song) async {
    final audio = File(song.path);
    if (await audio.exists()) await audio.delete();

    final lrc = File('${song.path.replaceAll(RegExp(r'\.[^.]+$'), '')}.lrc');
    if (await lrc.exists()) await lrc.delete();
  }

  static Future<SongModel?> _buildSongFromFile(File file) async {
    try {
      final fileName = file.path.split(Platform.pathSeparator).last;
      final dotIndex = fileName.lastIndexOf('.');
      final fallback =
          dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;

      final stat = await file.stat();
      final size = await file.length();
      final metadata = await MediaMetadataService.loadAudio(file.path);

      var title = metadata.title.isNotEmpty ? metadata.title : fallback;
      var artist = metadata.artist;
      // 下载文件名是「歌名 - 歌手」，没有内嵌标签时按文件名拆分
      if (artist.isEmpty && title.contains(' - ')) {
        final parts = title.split(' - ');
        title = parts.first.trim();
        artist = parts.sublist(1).join(' - ').trim();
      }

      return SongModel(
        id: file.path.hashCode,
        title: title.isEmpty ? fallback : title,
        artist: artist.isEmpty ? '未知艺术家' : artist,
        album: metadata.album.isNotEmpty ? metadata.album : '未知专辑',
        path: file.path,
        duration: metadata.duration,
        size: size,
        createdAt: stat.modified.millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _fetchToFile(
    Uri uri,
    File file, {
    String referer = '',
    void Function(int received, int total)? onProgress,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 20),
          );
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      if (referer.isNotEmpty) {
        request.headers.set(HttpHeaders.refererHeader, referer);
      }
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );

      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.partialContent) {
        throw HttpException('服务器返回 ${response.statusCode}');
      }

      final length = response.contentLength > 0 ? response.contentLength : 0;
      final sink = file.openWrite();
      var received = 0;
      // 进度回包直接跨到 WebView，按时间节流避免刷屏
      final stopwatch = Stopwatch()..start();
      try {
        await for (final chunk
            in response.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (onProgress != null && stopwatch.elapsedMilliseconds >= 200) {
            stopwatch.reset();
            onProgress(received, length);
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      if (received == 0) throw const HttpException('下载内容为空');
      onProgress?.call(received, length);
    } finally {
      client.close(force: true);
    }
  }

  // 封面嵌入是附加效果，任何环节失败都不影响已经落盘的音频
  static Future<void> _embedCover(
    String path, {
    required String name,
    required String singer,
    required String album,
    required String cover,
    String referer = '',
  }) async {
    if (cover.trim().isEmpty) {
      AppLog.debug('无封面地址，仅写入文本标签：$path', tag: '封面');
      try {
        await AudioTagWriter.embed(
          path: path,
          title: name,
          artist: singer,
          album: album,
        );
      } catch (_) {}
      return;
    }
    try {
      final bytes = await _fetchCover(cover, referer: referer);
      if (bytes == null) {
        AppLog.warn('封面下载失败，仅写入文本标签：$cover', tag: '封面');
      }
      final ok = await AudioTagWriter.embed(
        path: path,
        title: name,
        artist: singer,
        album: album,
        cover: bytes,
      );
      final size = bytes == null ? '无封面' : '${bytes.length}B';
      if (ok) {
        AppLog.info('封面写入成功 $size / $path', tag: '封面');
      } else {
        AppLog.warn('封面格式不支持或写入失败 $size / $path', tag: '封面');
      }
    } catch (e, s) {
      AppLog.error('封面嵌入异常', tag: '封面', error: e, stackTrace: s);
    }
  }

  // 网易云默认返回缩略图，带上 param 参数才能拿到 500x500 的大图
  static String _normalizeCoverUrl(String url) {
    final value = url.trim();
    if (value.isEmpty) return value;
    if (value.contains('music.126.net') && !value.contains('param=')) {
      return '$value${value.contains('?') ? '&' : '?'}param=500y500';
    }
    return value;
  }

  // 各平台返回的封面地址常常是 http，而这些 CDN 基本都已支持 https。
  // 按「https 优先、原地址兜底」的顺序生成候选，逐个尝试。
  static List<Uri> _coverCandidates(String url) {
    final normalized = _normalizeCoverUrl(url);
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasScheme) return const <Uri>[];
    if (uri.scheme != 'http') return <Uri>[uri];

    final secure = uri.replace(scheme: 'https');
    if (secure.toString() == uri.toString()) return <Uri>[uri];
    return <Uri>[secure, uri];
  }

  static Future<Uint8List?> _fetchCover(
    String url, {
    String referer = '',
  }) async {
    for (final uri in _coverCandidates(url)) {
      final bytes = await _fetchCoverOnce(uri, referer: referer);
      if (bytes != null) return bytes;
    }
    return null;
  }

  static Future<Uint8List?> _fetchCoverOnce(
    Uri uri, {
    String referer = '',
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 10),
          );
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'image/*');
      if (referer.isNotEmpty) {
        request.headers.set(HttpHeaders.refererHeader, referer);
      }
      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      if (response.statusCode != HttpStatus.ok) {
        AppLog.warn('$uri 返回 ${response.statusCode}', tag: '封面');
        return null;
      }

      // 封面只需要一张图，超过上限直接放弃，避免拖慢整个下载任务
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in response) {
        buffer.add(chunk);
        if (buffer.length > _maxCoverBytes) {
          AppLog.warn('$uri 超过大小上限，放弃', tag: '封面');
          return null;
        }
      }
      final bytes = buffer.takeBytes();
      if (bytes.isEmpty) {
        AppLog.warn('$uri 内容为空', tag: '封面');
        return null;
      }
      // 有些 CDN 出错时会返回 200 + 一段 JSON/HTML，校验图片魔数避免把无效数据写进标签
      if (!_looksLikeImage(bytes)) {
        AppLog.warn('$uri 返回的不是图片', tag: '封面');
        return null;
      }
      return bytes;
    } catch (e, s) {
      AppLog.warn('$uri 请求失败', tag: '封面', error: e, stackTrace: s);
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // jpeg
    if (bytes[0] == 0xFF && bytes[1] == 0xD8) return true;
    // png
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // gif
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) return true;
    // webp
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // bmp
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) return true;
    return false;
  }

  // 公共 Music 目录可被系统媒体库扫描到，权限不足时退回应用专属目录
  static Future<Directory> _resolveDirectory() async {
    final cached = _cachedDirectory;
    if (cached != null && await cached.exists()) return cached;

    if (Platform.isAndroid) {
      if (await _ensureStoragePermission()) {
        final publicDir = Directory('$_publicRoot/$_folderName');
        if (await _isWritable(publicDir)) {
          _cachedDirectory = publicDir;
          return publicDir;
        }
      }
      final external = await getExternalStorageDirectory();
      final fallback = Directory(
        '${external?.path ?? (await getApplicationDocumentsDirectory()).path}'
        '/$_folderName',
      );
      await fallback.create(recursive: true);
      _cachedDirectory = fallback;
      return fallback;
    }

    final downloads = await getDownloadsDirectory();
    final base =
        downloads?.path ?? (await getApplicationDocumentsDirectory()).path;
    final dir = Directory('$base/$_folderName');
    await dir.create(recursive: true);
    _cachedDirectory = dir;
    return dir;
  }

  static Future<bool> _ensureStoragePermission() async {
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      if (await Permission.storage.isGranted) return true;
      final status = await Permission.manageExternalStorage.request();
      if (status.isGranted) return true;
      return await Permission.storage.request().isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _isWritable(Directory dir) async {
    try {
      await dir.create(recursive: true);
      final probe = File('${dir.path}/.probe');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  // 重名时追加序号，避免覆盖已有下载
  static File _uniqueTarget(Directory dir, String baseName, String extension) {
    var target = File('${dir.path}/$baseName.$extension');
    if (!target.existsSync()) return target;
    for (var i = 1; i < 100; i += 1) {
      target = File('${dir.path}/$baseName ($i).$extension');
      if (!target.existsSync()) return target;
    }
    return File(
        '${dir.path}/$baseName-${DateTime.now().millisecondsSinceEpoch}.$extension');
  }

  static String _safeName(String name, String singer) {
    final title = _sanitize(name);
    final artist = _sanitize(singer);
    final raw = artist.isEmpty ? title : '$title - $artist';
    final value = raw.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    final trimmed = value.replaceAll(RegExp(r'[. ]+$'), '');
    if (trimmed.isEmpty) return '未命名歌曲';
    return trimmed.length > 120 ? trimmed.substring(0, 120) : trimmed;
  }

  static String _sanitize(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _guessExtension(Uri uri) {
    final last = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    final dot = last.lastIndexOf('.');
    if (dot >= 0) {
      final ext = last.substring(dot + 1).toLowerCase();
      if (_audioExtensions.contains(ext)) return ext;
    }
    return 'mp3';
  }

  static String _describe(Object error) {
    if (error is HttpException) return error.message;
    if (error is TimeoutException) return '下载超时';
    if (error is SocketException) return '网络连接失败';
    if (error is FileSystemException) return '文件写入失败';
    if (error is FormatException) return error.message;
    return error.toString();
  }
}
