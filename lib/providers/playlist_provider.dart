import 'package:flutter/foundation.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../services/app_logger.dart';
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
    AppLog.debug(
      '歌单加载完成：${_playlists.length} 个，收藏 ${_favoriteIds.length} 首',
      tag: '歌单',
    );

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> createPlaylist(String name) async {
    await _service.createPlaylist(name);
    _playlists = await _service.getPlaylists();
    AppLog.info('创建歌单：$name', tag: '歌单');
    notifyListeners();
    return true;
  }

  Future<bool> deletePlaylist(String id) async {
    final result = await _service.deletePlaylist(id);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.info('删除歌单：$id', tag: '歌单');
      notifyListeners();
    } else {
      AppLog.warn('删除歌单失败：$id', tag: '歌单');
    }
    return result;
  }

  Future<bool> renamePlaylist(String id, String newName) async {
    final playlist = await _service.getPlaylistById(id);
    if (playlist == null) {
      AppLog.warn('重命名失败，歌单不存在：$id', tag: '歌单');
      return false;
    }

    final updated = playlist.copyWith(name: newName);
    final result = await _service.savePlaylist(updated);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.info('重命名歌单：$id -> $newName', tag: '歌单');
      notifyListeners();
    }
    return result;
  }

  Future<bool> addSongToPlaylist(String playlistId, SongModel song) async {
    final result = await _service.addSongToPlaylist(playlistId, song);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.debug('添加歌曲到歌单：${song.title}', tag: '歌单');
      notifyListeners();
    }
    return result;
  }

  Future<int> addSongsToPlaylist(
      String playlistId, List<SongModel> songs) async {
    final added = await _service.addSongsToPlaylist(playlistId, songs);
    if (added > 0) {
      _playlists = await _service.getPlaylists();
      AppLog.info('批量添加到歌单：新增 $added 首', tag: '歌单');
      notifyListeners();
    }
    return added;
  }

  Future<bool> removeSongFromPlaylist(String playlistId, int songId) async {
    final result = await _service.removeSongFromPlaylist(playlistId, songId);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.debug('从歌单移除歌曲：$songId', tag: '歌单');
      notifyListeners();
    }
    return result;
  }

  Future<bool> removeSongsFromPlaylist(
      String playlistId, Set<int> songIds) async {
    final result = await _service.removeSongsFromPlaylist(playlistId, songIds);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.debug('批量从歌单移除：${songIds.length} 首', tag: '歌单');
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
    AppLog.debug('收藏状态切换：${song.title} -> $result', tag: '歌单');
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
    if (playlist == null) {
      AppLog.warn('更新歌单失败，歌单不存在：$playlistId', tag: '歌单');
      return false;
    }

    final updated = playlist.copyWith(songs: songs);
    final result = await _service.savePlaylist(updated);
    if (result) {
      _playlists = await _service.getPlaylists();
      AppLog.debug('更新歌单歌曲：$playlistId，共 ${songs.length} 首', tag: '歌单');
      notifyListeners();
    }
    return result;
  }
}
