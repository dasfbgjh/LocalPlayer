import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';

class PlaylistService {
  static const String _playlistsKey = 'local_playlists';
  static const String _favoritesKey = 'favorite_songs';

  Future<List<PlaylistModel>> getPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_playlistsKey);
    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      return jsonList.map((json) => _playlistFromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<PlaylistModel?> getPlaylistById(String id) async {
    final playlists = await getPlaylists();
    try {
      return playlists.firstWhere((p) => p.id == id);
    } catch (e) {
      return null;
    }
  }

  Future<bool> savePlaylist(PlaylistModel playlist) async {
    try {
      final playlists = await getPlaylists();
      final index = playlists.indexWhere((p) => p.id == playlist.id);
      if (index >= 0) {
        playlists[index] = playlist;
      } else {
        playlists.add(playlist);
      }
      return await _saveAllPlaylists(playlists);
    } catch (e) {
      return false;
    }
  }

  Future<bool> deletePlaylist(String id) async {
    try {
      final playlists = await getPlaylists();
      playlists.removeWhere((p) => p.id == id);
      return await _saveAllPlaylists(playlists);
    } catch (e) {
      return false;
    }
  }

  Future<bool> addSongToPlaylist(String playlistId, SongModel song) async {
    final playlist = await getPlaylistById(playlistId);
    if (playlist == null) return false;

    if (playlist.songs.any((s) => s.id == song.id)) return true;

    final updatedPlaylist = playlist.copyWith(
      songs: [...playlist.songs, song],
    );
    return savePlaylist(updatedPlaylist);
  }

  // 批量添加：一次性读出歌单、过滤已存在的歌曲、只保存一次，返回实际新增数量
  Future<int> addSongsToPlaylist(
      String playlistId, List<SongModel> songs) async {
    if (songs.isEmpty) return 0;
    final playlist = await getPlaylistById(playlistId);
    if (playlist == null) return 0;

    final existingIds = playlist.songs.map((song) => song.id).toSet();
    final incoming = <SongModel>[];
    for (final song in songs) {
      if (!existingIds.add(song.id)) continue;
      incoming.add(song);
    }
    if (incoming.isEmpty) return 0;

    final updatedPlaylist = playlist.copyWith(
      songs: [...playlist.songs, ...incoming],
    );
    final saved = await savePlaylist(updatedPlaylist);
    return saved ? incoming.length : 0;
  }

  Future<bool> removeSongFromPlaylist(String playlistId, int songId) async {
    final playlist = await getPlaylistById(playlistId);
    if (playlist == null) return false;

    final updatedPlaylist = playlist.copyWith(
      songs: playlist.songs.where((s) => s.id != songId).toList(),
    );
    return savePlaylist(updatedPlaylist);
  }

  // 批量移除：只读出并保存一次歌单
  Future<bool> removeSongsFromPlaylist(
      String playlistId, Set<int> songIds) async {
    if (songIds.isEmpty) return false;
    final playlist = await getPlaylistById(playlistId);
    if (playlist == null) return false;

    final updatedPlaylist = playlist.copyWith(
      songs: playlist.songs.where((s) => !songIds.contains(s.id)).toList(),
    );
    return savePlaylist(updatedPlaylist);
  }

  Future<List<int>> getFavoriteIds() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_favoritesKey);
    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      return jsonList.cast<int>();
    } catch (e) {
      return [];
    }
  }

  Future<bool> isFavorite(int songId) async {
    final ids = await getFavoriteIds();
    return ids.contains(songId);
  }

  Future<bool> toggleFavorite(SongModel song) async {
    final ids = await getFavoriteIds();

    if (ids.contains(song.id)) {
      ids.remove(song.id);
    } else {
      ids.add(song.id);
    }

    return saveFavoriteIds(ids);
  }

  Future<bool> saveFavoriteIds(List<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(_favoritesKey, json.encode(ids));
  }

  Future<List<SongModel>> getFavoriteSongs(List<SongModel> allSongs) async {
    final ids = await getFavoriteIds();
    return allSongs.where((s) => ids.contains(s.id)).toList();
  }

  Future<PlaylistModel> createPlaylist(String name) async {
    final playlist = PlaylistModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      songs: [],
      createdAt: DateTime.now(),
    );
    await savePlaylist(playlist);
    return playlist;
  }

  Future<bool> _saveAllPlaylists(List<PlaylistModel> playlists) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = playlists.map((p) => _playlistToJson(p)).toList();
      return prefs.setString(_playlistsKey, json.encode(jsonList));
    } catch (e) {
      return false;
    }
  }

  Map<String, dynamic> _playlistToJson(PlaylistModel playlist) {
    return {
      'id': playlist.id,
      'name': playlist.name,
      'songs': playlist.songs.map((s) => s.toJson()).toList(),
      'createdAt': playlist.createdAt.toIso8601String(),
    };
  }

  PlaylistModel _playlistFromJson(Map<String, dynamic> json) {
    final rawSongs = json['songs'];
    final songs = <SongModel>[];
    if (rawSongs is List) {
      for (final item in rawSongs) {
        if (item is Map) {
          songs.add(SongModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    return PlaylistModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '未命名歌单',
      songs: songs,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
