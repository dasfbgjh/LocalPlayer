import 'dart:convert';
import 'dart:io';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../models/scan_options.dart';
import '../models/song_model.dart' as app;
import 'app_logger.dart';
import 'media_metadata_service.dart';
import 'scan_settings_service.dart';
import 'storage/app_database.dart';
import 'storage/json_file_store.dart';

class MusicLibraryService {
  final OnAudioQuery _audioQuery = OnAudioQuery();
  final ScanSettingsService _scanSettings = ScanSettingsService();
  static const String _customPathsKey = 'custom_scan_paths';
  static const String _cacheFileName = 'music_library';

  Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    if (await Permission.storage.isGranted) return true;
    return await _audioQuery.permissionsStatus();
  }

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    if (await hasPermission()) return true;

    final manageStatus = await Permission.manageExternalStorage.request();
    if (manageStatus.isGranted) return true;

    final storageStatus = await Permission.storage.request();
    if (storageStatus.isGranted) return true;

    return await _audioQuery.permissionsRequest();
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

  Future<void> clearCustomPaths() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_customPathsKey);
  }

  Future<List<String>> getExcludePaths() => _scanSettings.getExcludePaths();

  Future<void> addExcludePath(String path) =>
      _scanSettings.addExcludePath(path);

  Future<void> removeExcludePath(String path) =>
      _scanSettings.removeExcludePath(path);

  Future<List<app.SongModel>> getBlacklist() async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query('blacklist_songs', orderBy: 'created_at ASC');
      final songs = <app.SongModel>[];
      for (final row in rows) {
        final song = _songFromData(row['data']);
        if (song != null) songs.add(song);
      }
      return songs;
    } catch (e, s) {
      AppLog.warn('读取歌曲黑名单失败', tag: '音乐', error: e, stackTrace: s);
      return [];
    }
  }

  Future<List<String>> getBlacklistPaths() async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query('blacklist_songs', columns: ['path']);
      return [for (final row in rows) row['path'] as String];
    } catch (e, s) {
      AppLog.warn('读取黑名单路径失败', tag: '音乐', error: e, stackTrace: s);
      return [];
    }
  }

  Future<void> addToBlacklist(app.SongModel song) async {
    try {
      final db = await AppDatabase.instance;
      await db.insert(
        'blacklist_songs',
        _blacklistRow(song, DateTime.now().millisecondsSinceEpoch),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      AppLog.debug('移入黑名单：${song.title}', tag: '音乐');
    } catch (e, s) {
      AppLog.warn('移入黑名单失败：${song.title}', tag: '音乐', error: e, stackTrace: s);
    }
  }

  // 批量移入黑名单：一次事务内批量插入，主键/路径冲突的歌曲自动跳过
  Future<void> addManyToBlacklist(List<app.SongModel> songs) async {
    if (songs.isEmpty) return;
    try {
      final db = await AppDatabase.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (var i = 0; i < songs.length; i++) {
          batch.insert(
            'blacklist_songs',
            _blacklistRow(songs[i], now + i),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        await batch.commit(noResult: true);
      });
      AppLog.debug('批量移入黑名单：${songs.length} 首', tag: '音乐');
    } catch (e, s) {
      AppLog.warn('批量移入黑名单失败', tag: '音乐', error: e, stackTrace: s);
    }
  }

  Future<void> removeFromBlacklist(String path) async {
    try {
      final db = await AppDatabase.instance;
      await db.delete(
        'blacklist_songs',
        where: 'path = ?',
        whereArgs: [path],
      );
      AppLog.debug('移出黑名单：$path', tag: '音乐');
    } catch (e, s) {
      AppLog.warn('移出黑名单失败：$path', tag: '音乐', error: e, stackTrace: s);
    }
  }

  Map<String, Object> _blacklistRow(app.SongModel song, int createdAt) {
    return {
      'song_id': song.id,
      'path': song.path,
      'data': jsonEncode(song.toJson()),
      'created_at': createdAt,
    };
  }

  app.SongModel? _songFromData(Object? data) {
    if (data is! String || data.isEmpty) return null;
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return app.SongModel.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  Future<List<app.SongModel>> loadCachedSongs() async {
    final items = await JsonFileStore.readList(_cacheFileName);
    final songs = <app.SongModel>[];
    for (final item in items) {
      try {
        songs.add(app.SongModel.fromJson(item));
      } catch (_) {}
    }
    AppLog.debug('从缓存加载歌曲：${songs.length} 首', tag: '音乐');
    return songs;
  }

  Future<void> saveSongs(List<app.SongModel> songs) {
    AppLog.debug('保存歌曲缓存：${songs.length} 首', tag: '音乐');
    return JsonFileStore.writeList(
      _cacheFileName,
      [for (final song in songs) song.toJson()],
    );
  }

  Future<void> clearCache() => JsonFileStore.delete(_cacheFileName);

  Future<List<app.SongModel>> scanWithOptions(
    List<String> paths, {
    ScanOptions? options,
  }) async {
    final stored = await _scanSettings.load();
    final effective = options == null
        ? stored
        : options.copyWith(excludePaths: stored.excludePaths);

    List<app.SongModel> allSongs = [];
    final blacklisted = await getBlacklistPaths();

    for (final path in paths) {
      final pathSongs = await scanPathWithOptions(path, options: effective);
      allSongs
          .addAll(pathSongs.where((song) => !blacklisted.contains(song.path)));
    }

    return allSongs;
  }

  Future<List<app.SongModel>> scanPathWithOptions(
    String path, {
    ScanOptions? options,
  }) async {
    final effective = options ?? await _scanSettings.load();
    List<app.SongModel> songs = [];
    final dir = Directory(path);

    if (!await dir.exists()) {
      return songs;
    }

    if (_isUnderExcludedPath(path, effective.excludePaths)) {
      return songs;
    }

    try {
      final contents = await dir.list(recursive: true).toList();
      final candidates = <File>[];

      for (final entity in contents) {
        if (entity is! File) continue;

        final filePath = entity.path;
        final lowerPath = filePath.toLowerCase();

        if (_isUnderExcludedPath(filePath, effective.excludePaths)) {
          continue;
        }

        if (effective.excludeHiddenFolders && _isHiddenPath(filePath)) {
          continue;
        }

        if (!_isSupportedAudioFile(lowerPath, effective)) {
          continue;
        }

        candidates.add(entity);
      }

      const batchSize = 8;
      for (var i = 0; i < candidates.length; i += batchSize) {
        final end = i + batchSize > candidates.length
            ? candidates.length
            : i + batchSize;
        final batch = await Future.wait(
          candidates.sublist(i, end).map(
                (file) => _buildSongFromFile(file, effective),
              ),
        );
        for (final song in batch) {
          if (song != null) songs.add(song);
        }
      }
      AppLog.debug('扫描音乐目录 $path：${songs.length} 首', tag: '音乐');
    } catch (e, s) {
      AppLog.warn('扫描音乐目录失败：$path', tag: '音乐', error: e, stackTrace: s);
    }

    return songs;
  }

  Future<app.SongModel?> _buildSongFromFile(
    File file,
    ScanOptions options,
  ) async {
    try {
      final filePath = file.path;
      final fileName = filePath.split(Platform.pathSeparator).last;
      final dotIndex = fileName.lastIndexOf('.');
      final fallbackTitle =
          dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;

      final size = await file.length();
      final stat = await file.stat();
      final metadata = await MediaMetadataService.loadAudio(filePath);

      if (_isTooShort(
        durationMs: metadata.duration,
        sizeBytes: size,
        options: options,
      )) {
        return null;
      }

      return app.SongModel(
        id: filePath.hashCode,
        title: metadata.title.isNotEmpty ? metadata.title : fallbackTitle,
        artist: metadata.artist.isNotEmpty ? metadata.artist : '未知艺术家',
        album: metadata.album.isNotEmpty ? metadata.album : '未知专辑',
        albumArt: null,
        path: filePath,
        duration: metadata.duration,
        size: size,
        createdAt: stat.modified.millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<app.SongModel>> getAllSongs() async {
    final options = await _scanSettings.load();
    final songs = <app.SongModel>[];
    final seenPaths = <String>{};
    final blacklisted = await getBlacklistPaths();

    for (final path in await getCustomPaths()) {
      final pathSongs = await scanPathWithOptions(path, options: options);
      for (final song in pathSongs) {
        if (blacklisted.contains(song.path)) continue;
        if (seenPaths.add(song.path)) {
          songs.add(song);
        }
      }
    }
    AppLog.debug('音乐库扫描完成：共 ${songs.length} 首', tag: '音乐');

    return songs;
  }

  Future<List<app.SongModel>> searchSongs(String query) async {
    final allSongs = await getAllSongs();
    if (query.isEmpty) return allSongs;

    final lowerQuery = query.toLowerCase();
    return allSongs
        .where((song) =>
            song.title.toLowerCase().contains(lowerQuery) ||
            song.artist.toLowerCase().contains(lowerQuery) ||
            song.album.toLowerCase().contains(lowerQuery))
        .toList();
  }

  Future<List<String>> getArtists() async {
    final songs = await getAllSongs();
    final artists = songs.map((s) => s.artist).toSet().toList();
    artists.sort();
    return artists;
  }

  Future<List<String>> getAlbums() async {
    final songs = await getAllSongs();
    final albums = songs.map((s) => s.album).toSet().toList();
    albums.sort();
    return albums;
  }

  Future<List<app.SongModel>> getSongsByArtist(String artist) async {
    final songs = await getAllSongs();
    return songs.where((s) => s.artist == artist).toList();
  }

  Future<List<app.SongModel>> getSongsByAlbum(String album) async {
    final songs = await getAllSongs();
    return songs.where((s) => s.album == album).toList();
  }

  Future<Map<String, List<app.SongModel>>> getSongsByFolder() async {
    final songs = await getAllSongs();
    final Map<String, List<app.SongModel>> folderSongs = {};

    for (final song in songs) {
      final folderPath = File(song.path).parent.path;
      folderSongs.putIfAbsent(folderPath, () => []).add(song);
    }

    return folderSongs;
  }

  Future<List<app.SongModel>> getSongsByFolderPath(String folderPath) async {
    final songs = await getAllSongs();
    return songs.where((s) => File(s.path).parent.path == folderPath).toList();
  }

  bool _isSupportedAudioFile(String lowerPath, ScanOptions options) {
    if (lowerPath.endsWith('.mp3') ||
        lowerPath.endsWith('.flac') ||
        lowerPath.endsWith('.wav') ||
        lowerPath.endsWith('.ogg') ||
        lowerPath.endsWith('.aac') ||
        lowerPath.endsWith('.m4a')) {
      return true;
    }
    if (!options.excludeAmrMid &&
        (lowerPath.endsWith('.amr') ||
            lowerPath.endsWith('.mid') ||
            lowerPath.endsWith('.midi'))) {
      return true;
    }
    return false;
  }

  bool _isTooShort({
    required int durationMs,
    required int sizeBytes,
    required ScanOptions options,
  }) {
    if (!options.excludeShortSongs) return false;
    // 读不到真实时长时按 128kbps 估算（约 16KB/秒）
    final seconds = durationMs > 0 ? durationMs ~/ 1000 : sizeBytes ~/ 16000;
    return seconds < options.minDurationSeconds;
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
