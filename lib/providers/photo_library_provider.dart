import 'package:flutter/foundation.dart';

import '../models/photo_model.dart';
import '../services/photo_library_service.dart';
import '../utils/file_existence.dart';

class PhotoLibraryProvider with ChangeNotifier {
  final PhotoLibraryService _service = PhotoLibraryService();

  List<PhotoModel> _photos = [];
  List<PhotoModel> _filteredPhotos = [];
  List<String> _customPaths = [];
  List<String> _excludePaths = [];
  bool _isLoading = false;
  bool _loaded = false;
  bool _hasPermission = false;
  String _searchQuery = '';
  String? _error;
  final Set<String> _missingPaths = {};

  List<PhotoModel> get photos => _filteredPhotos.isEmpty && _searchQuery.isEmpty
      ? _photos
      : _filteredPhotos;
  List<String> get customPaths => _customPaths;
  List<String> get excludePaths => _excludePaths;
  bool get isLoading => _isLoading;
  bool get isLoaded => _loaded;
  bool get hasPermission => _hasPermission;
  String get searchQuery => _searchQuery;
  String? get error => _error;
  Set<String> get missingPaths => _missingPaths;

  bool isMissingPath(String path) => _missingPaths.contains(path);

  Map<String, List<PhotoModel>> get folders {
    final result = <String, List<PhotoModel>>{};
    for (final photo in _photos) {
      final key = photo.folderPath.isNotEmpty ? photo.folderPath : photo.folder;
      result.putIfAbsent(key, () => []).add(photo);
    }
    return result;
  }

  Future<void> checkPermission() async {
    _hasPermission = await _service.hasPermission();
    notifyListeners();
  }

  Future<void> loadCachedPhotos() async {
    if (_loaded || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    List<PhotoModel> cached = const [];
    try {
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      cached = await _service.loadCachedPhotos();
    } catch (e) {
      _error = e.toString();
    }

    if (cached.isEmpty) {
      _isLoading = false;
      notifyListeners();
      if (_hasPermission) {
        await loadPhotos();
      }
      return;
    }

    _photos = cached;
    _filteredPhotos = [];
    _searchQuery = '';
    _sortPhotos();
    _loaded = true;
    _isLoading = false;
    notifyListeners();

    await refreshMissingFiles();
  }

  Future<void> refreshMissingFiles() async {
    final paths = _photos.map((photo) => photo.path).toList();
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

  Future<void> loadPhotos() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _hasPermission = await _service.requestPermission();
      _photos = await _service.getAllPhotos();
      _customPaths = await _service.getCustomPaths();
      _excludePaths = await _service.getExcludePaths();
      _filteredPhotos = [];
      _searchQuery = '';
      _sortPhotos();
      _missingPaths.clear();
      _loaded = true;
      await _service.savePhotos(_photos);
    } catch (e) {
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> addCustomPath(String path) async {
    await _service.addCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadPhotos();
  }

  Future<void> removeCustomPath(String path) async {
    await _service.removeCustomPath(path);
    _customPaths = await _service.getCustomPaths();
    await loadPhotos();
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
      _filteredPhotos = [];
    } else {
      final lowerQuery = query.toLowerCase();
      _filteredPhotos = _photos
          .where((photo) =>
              photo.title.toLowerCase().contains(lowerQuery) ||
              photo.folderName.toLowerCase().contains(lowerQuery))
          .toList();
    }
    notifyListeners();
  }

  void clearSearch() {
    _searchQuery = '';
    _filteredPhotos = [];
    notifyListeners();
  }

  void _sortPhotos() {
    _photos.sort((a, b) => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ));
  }
}
