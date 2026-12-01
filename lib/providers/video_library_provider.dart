import 'package:flutter/foundation.dart';

import '../models/video_model.dart';
import '../services/video_library_service.dart';
import '../utils/file_existence.dart';

class VideoLibraryProvider with ChangeNotifier {
  final VideoLibraryService _service = VideoLibraryService();

  List<VideoModel> _videos = [];
  List<VideoModel> _filteredVideos = [];
  List<String> _customPaths = [];
  List<String> _excludePaths = [];
  bool _isLoading = false;
  bool _loaded = false;
  bool _hasPermission = false;
  String _searchQuery = '';
  String? _error;
  final Set<String> _missingPaths = {};

  List<VideoModel> get videos => _filteredVideos.isEmpty && _searchQuery.isEmpty
      ? _videos
      : _filteredVideos;
  List<String> get customPaths => _customPaths;
  List<String> get excludePaths => _excludePaths;
  bool get isLoading => _isLoading;
  bool get isLoaded => _loaded;
  bool get hasPermission => _hasPermission;
  String get searchQuery => _searchQuery;
  String? get error => _error;
  Set<String> get missingPaths => _missingPaths;

  bool isMissingPath(String path) => _missingPaths.contains(path);

  Map<String, List<VideoModel>> get folders {
    final result = <String, List<VideoModel>>{};
    for (final video in _videos) {
      final key = video.folderPath.isNotEmpty ? video.folderPath : video.folder;
      result.putIfAbsent(key, () => []).add(video);
    }
    return result;
  }

  Future<void> checkPermission() async {
    _hasPermission = await _service.hasPermission();
    notifyListeners();
  }

  Future<void> loadCachedVideos() async {
    if (_loaded || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    List<VideoModel> cached = const [];
    try {
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      cached = await _service.loadCachedVideos();
    } catch (e) {
      _error = e.toString();
    }

    if (cached.isEmpty) {
      _isLoading = false;
      notifyListeners();
      if (_hasPermission) {
        await loadVideos();
      }
      return;
    }

    _videos = cached;
    _filteredVideos = [];
    _searchQuery = '';
    _sortVideos();
    _loaded = true;
    _isLoading = false;
    notifyListeners();

    await refreshMissingFiles();
  }

  Future<void> refreshMissingFiles() async {
    final paths = _videos.map((video) => video.path).toList();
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

  Future<void> loadVideos() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _hasPermission = await _service.requestPermission();
      _videos = await _service.getAllVideos();
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      _filteredVideos = [];
      _searchQuery = '';
      _sortVideos();
      _missingPaths.clear();
      _loaded = true;
      await _service.saveVideos(_videos);
    } catch (e) {
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> addCustomPath(String path) async {
    await _service.addCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadVideos();
  }

  Future<void> removeCustomPath(String path) async {
    await _service.removeCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadVideos();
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

  void search(String query) {
    _searchQuery = query;
    if (query.isEmpty) {
      _filteredVideos = [];
    } else {
      final lowerQuery = query.toLowerCase();
      _filteredVideos = _videos
          .where((video) =>
              video.title.toLowerCase().contains(lowerQuery) ||
              video.folderName.toLowerCase().contains(lowerQuery))
          .toList();
    }
    notifyListeners();
  }

  void clearSearch() {
    _searchQuery = '';
    _filteredVideos = [];
    notifyListeners();
  }

  void _sortVideos() {
    _videos.sort((a, b) => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ));
  }
}
