import 'package:flutter/foundation.dart';
import '../models/scan_options.dart';
import '../models/song_model.dart';
import '../services/app_logger.dart';
import '../services/music_library_service.dart';
import '../utils/file_existence.dart';
import '../utils/pinyin_utils.dart';

class MusicLibraryProvider with ChangeNotifier {
  final MusicLibraryService _service = MusicLibraryService();

  List<SongModel> _songs = [];
  List<SongModel> _filteredSongs = [];
  List<String> _artists = [];
  List<String> _albums = [];
  List<String> _customPaths = [];
  List<String> _excludePaths = [];
  List<SongModel> _blacklist = [];
  bool _isLoading = false;
  bool _loaded = false;
  bool _hasPermission = false;
  String _searchQuery = '';
  String? _error;
  String _sortBy = 'title';
  final Set<String> _missingPaths = {};

  List<SongModel> get songs =>
      _filteredSongs.isEmpty && _searchQuery.isEmpty ? _songs : _filteredSongs;
  List<String> get artists => _artists;
  List<String> get albums => _albums;
  List<String> get customPaths => _customPaths;
  List<String> get excludePaths => _excludePaths;
  List<SongModel> get blacklist => _blacklist;
  bool get isLoading => _isLoading;
  bool get isLoaded => _loaded;
  bool get hasPermission => _hasPermission;
  String get searchQuery => _searchQuery;
  String? get error => _error;
  Set<String> get missingPaths => _missingPaths;

  bool isMissingPath(String path) => _missingPaths.contains(path);

  Future<void> checkPermission() async {
    _hasPermission = await _service.hasPermission();
    notifyListeners();
  }

  Future<void> loadCachedSongs() async {
    if (_loaded || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    List<SongModel> cached = const [];
    try {
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      _blacklist = await _service.getBlacklist();
      cached = await _service.loadCachedSongs();
    } catch (e, s) {
      _error = e.toString();
      AppLog.error('加载音乐缓存失败', tag: '音乐', error: e, stackTrace: s);
    }

    if (cached.isEmpty) {
      AppLog.debug('音乐缓存为空，准备重新扫描', tag: '音乐');
      _isLoading = false;
      notifyListeners();
      if (_hasPermission) {
        await loadSongs();
      }
      return;
    }

    AppLog.info('从缓存恢复音乐库：${cached.length} 首', tag: '音乐');
    _songs = cached;
    _refreshGroups();
    _filteredSongs = [];
    _searchQuery = '';
    _applySortInternal();
    _loaded = true;
    _isLoading = false;
    notifyListeners();

    await refreshMissingFiles();
  }

  Future<void> refreshMissingFiles() async {
    final paths = _songs.map((song) => song.path).toList();
    final missing = await findMissingPaths(paths);
    if (missing.length == _missingPaths.length &&
        missing.containsAll(_missingPaths)) {
      return;
    }
    _missingPaths
      ..clear()
      ..addAll(missing);
    notifyListeners();
  }

  Future<void> loadSongs() async {
    _isLoading = true;
    _error = null;
    AppLog.info('开始扫描音乐库', tag: '音乐');
    notifyListeners();

    try {
      _hasPermission = await _service.requestPermission();
      AppLog.debug('音乐库存储权限：$_hasPermission', tag: '音乐');
      _songs = await _service.getAllSongs();
      _refreshGroups();
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      _blacklist = await _service.getBlacklist();
      _filteredSongs = [];
      _searchQuery = '';
      _applySortInternal();
      _missingPaths.clear();
      _loaded = true;
      await _service.saveSongs(_songs);
      AppLog.info('音乐库加载完成：${_songs.length} 首', tag: '音乐');
    } catch (e, s) {
      _error = e.toString();
      AppLog.error('音乐库加载失败', tag: '音乐', error: e, stackTrace: s);
    }

    _isLoading = false;
    notifyListeners();
  }

  void _refreshGroups() {
    _artists = _songs.map((s) => s.artist).toSet().toList()
      ..sort((a, b) => PinyinUtils.compare(a, b));
    _albums = _songs.map((s) => s.album).toSet().toList()
      ..sort((a, b) => PinyinUtils.compare(a, b));
  }

  Future<void> loadBlacklist() async {
    _blacklist = await _service.getBlacklist();
    notifyListeners();
  }

  Future<void> addToBlacklist(SongModel song) async {
    await _service.addToBlacklist(song);
    _blacklist = await _service.getBlacklist();
    _songs.removeWhere((s) => s.path == song.path);
    _filteredSongs.removeWhere((s) => s.path == song.path);
    _refreshGroups();
    notifyListeners();
  }

  Future<void> addManyToBlacklist(List<SongModel> songs) async {
    if (songs.isEmpty) return;
    await _service.addManyToBlacklist(songs);
    _blacklist = await _service.getBlacklist();

    final paths = songs.map((song) => song.path).toSet();
    _songs.removeWhere((s) => paths.contains(s.path));
    _filteredSongs.removeWhere((s) => paths.contains(s.path));
    _refreshGroups();
    notifyListeners();
  }

  Future<void> removeFromBlacklist(SongModel song) async {
    await _service.removeFromBlacklist(song.path);
    await loadSongs();
  }

  Future<void> addCustomPath(String path) async {
    await _service.addCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadSongs();
  }

  Future<void> removeCustomPath(String path) async {
    await _service.removeCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadSongs();
  }

  Future<void> loadExcludePaths() async {
    _excludePaths = await _service.getExcludePaths();
    notifyListeners();
  }

  Future<void> addExcludePath(String path) async {
    await _service.addExcludePath(path);
    await loadExcludePaths();
  }

  Future<void> removeExcludePath(String path) async {
    await _service.removeExcludePath(path);
    await loadExcludePaths();
  }

  Future<void> search(String query) async {
    _searchQuery = query;
    if (query.isEmpty) {
      _filteredSongs = [];
    } else {
      final lowerQuery = query.toLowerCase();
      _filteredSongs = _songs
          .where((song) =>
              PinyinUtils.matches(song.title, lowerQuery) ||
              PinyinUtils.matches(song.artist, lowerQuery) ||
              PinyinUtils.matches(song.album, lowerQuery))
          .toList();
    }
    notifyListeners();
  }

  Future<List<SongModel>> getSongsByArtist(String artist) async {
    return await _service.getSongsByArtist(artist);
  }

  Future<List<SongModel>> getSongsByAlbum(String album) async {
    return await _service.getSongsByAlbum(album);
  }

  Future<Map<String, List<SongModel>>> getSongsByFolder() async {
    return await _service.getSongsByFolder();
  }

  Future<List<SongModel>> getSongsByFolderPath(String folderPath) async {
    return await _service.getSongsByFolderPath(folderPath);
  }

  void clearSearch() {
    _searchQuery = '';
    _filteredSongs = [];
    notifyListeners();
  }

  void applySort(String sortBy) {
    _sortBy = sortBy;
    _applySortInternal();
    notifyListeners();
  }

  void _applySortInternal() {
    switch (_sortBy) {
      case 'title':
        _songs.sort((a, b) => PinyinUtils.compare(a.title, b.title));
        break;
      case 'artist':
        _songs.sort((a, b) => PinyinUtils.compare(a.artist, b.artist));
        break;
      case 'album':
        _songs.sort((a, b) => PinyinUtils.compare(a.album, b.album));
        break;
      case 'duration':
        _songs.sort((a, b) => a.duration.compareTo(b.duration));
        break;
    }
  }

  Future<List<SongModel>> scanWithOptions(
    List<String> paths, {
    ScanOptions? options,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _hasPermission = await _service.requestPermission();

      if (_hasPermission) {
        for (final path in paths) {
          await _service.addCustomPath(path);
        }
        _customPaths = await _service.getCustomPaths();

        _songs = await _service.scanWithOptions(paths, options: options);

        _refreshGroups();
        _excludePaths = await _service.getExcludePaths();
        _blacklist = await _service.getBlacklist();
        _filteredSongs = [];
        _searchQuery = '';
        _applySortInternal();
        _missingPaths.clear();
        _loaded = true;
        await _service.saveSongs(_songs);
        AppLog.info('按选项扫描音乐完成：${_songs.length} 首', tag: '音乐');
      }
    } catch (e, s) {
      _error = e.toString();
      AppLog.error('按选项扫描音乐失败', tag: '音乐', error: e, stackTrace: s);
    }

    _isLoading = false;
    notifyListeners();

    return _songs;
  }
}
