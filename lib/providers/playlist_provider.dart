import 'package:flutter/foundation.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../services/playlist_service.dart';

class PlaylistProvider with ChangeNotifier {
  final PlaylistService _service = PlaylistService();

  List<PlaylistModel> _playlists = [];
  List<int> _favoriteIds = [];
  bool _isLoading = false;

  List<PlaylistModel> get playlists => _playlists;
  List<int> get favoriteIds => _favoriteIds;
  bool get isLoading => _isLoading;

  Future<void> loadPlaylists() async {
    _isLoading = true;
    notifyListeners();

    _playlists = await _service.getPlaylists();
    _favoriteIds = await _service.getFavoriteIds();

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> createPlaylist(String name) async {
    await _service.createPlaylist(name);
    _playlists = await _service.getPlaylists();
    notifyListeners();
    return true;
  }

  Future<bool> deletePlaylist(String id) async {
    final result = await _service.deletePlaylist(id);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }

  Future<bool> renamePlaylist(String id, String newName) async {
    final playlist = await _service.getPlaylistById(id);
    if (playlist == null) return false;

    final updated = playlist.copyWith(name: newName);
    final result = await _service.savePlaylist(updated);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }

  Future<bool> addSongToPlaylist(String playlistId, SongModel song) async {
    final result = await _service.addSongToPlaylist(playlistId, song);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }

  Future<int> addSongsToPlaylist(
      String playlistId, List<SongModel> songs) async {
    final added = await _service.addSongsToPlaylist(playlistId, songs);
    if (added > 0) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return added;
  }

  Future<bool> removeSongFromPlaylist(String playlistId, int songId) async {
    final result = await _service.removeSongFromPlaylist(playlistId, songId);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }

  Future<bool> removeSongsFromPlaylist(
      String playlistId, Set<int> songIds) async {
    final result = await _service.removeSongsFromPlaylist(playlistId, songIds);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }

  // 批量取消收藏只写一次存储
  Future<void> removeFavorites(Iterable<int> songIds) async {
    final targets = songIds.toSet();
    if (targets.isEmpty) return;
    _favoriteIds.removeWhere(targets.contains);
    await _service.saveFavoriteIds(_favoriteIds);
    notifyListeners();
  }

  Future<bool> isFavorite(int songId) async {
    return await _service.isFavorite(songId);
  }

  Future<bool> toggleFavorite(SongModel song) async {
    final result = await _service.toggleFavorite(song);
    _favoriteIds = await _service.getFavoriteIds();
    notifyListeners();
    return result;
  }

  Future<bool> removeFavorite(int songId) async {
    _favoriteIds.remove(songId);
    await _service.saveFavoriteIds(_favoriteIds);
    notifyListeners();
    return true;
  }

  Future<List<SongModel>> getFavoriteSongs(List<SongModel> allSongs) async {
    return await _service.getFavoriteSongs(allSongs);
  }

  Future<PlaylistModel?> getPlaylistById(String id) async {
    return await _service.getPlaylistById(id);
  }

  Future<bool> updatePlaylistSongs(
      String playlistId, List<SongModel> songs) async {
    final playlist = await _service.getPlaylistById(playlistId);
    if (playlist == null) return false;

    final updated = playlist.copyWith(songs: songs);
    final result = await _service.savePlaylist(updated);
    if (result) {
      _playlists = await _service.getPlaylists();
      notifyListeners();
    }
    return result;
  }
}
