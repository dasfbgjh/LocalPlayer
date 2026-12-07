import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import 'app_logger.dart';
import 'storage/app_database.dart';

class PlaylistService {
  Future<List<PlaylistModel>> getPlaylists() async {
    try {
      final db = await AppDatabase.instance;
      final playlistRows =
          await db.query('playlists', orderBy: 'created_at ASC');
      final songRows = await db.query(
        'playlist_songs',
        orderBy: 'playlist_id ASC, position ASC',
      );

      final songsByPlaylist = <String, List<SongModel>>{};
      for (final row in songRows) {
        final playlistId = row['playlist_id'] as String;
        final song = _songFromData(row['data']);
        if (song == null) continue;
        songsByPlaylist.putIfAbsent(playlistId, () => []).add(song);
      }

      return [
        for (final row in playlistRows)
          PlaylistModel(
            id: row['id'] as String,
            name: row['name'] as String? ?? '未命名歌单',
            songs: songsByPlaylist[row['id'] as String] ?? const [],
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row['created_at'] as int,
            ),
          ),
      ];
    } catch (e, s) {
      AppLog.error('读取歌单列表失败', tag: '歌单', error: e, stackTrace: s);
      return [];
    }
  }

  Future<PlaylistModel?> getPlaylistById(String id) async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query(
        'playlists',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return null;

      final songRows = await db.query(
        'playlist_songs',
        where: 'playlist_id = ?',
        whereArgs: [id],
        orderBy: 'position ASC',
      );
      final songs = <SongModel>[];
      for (final row in songRows) {
        final song = _songFromData(row['data']);
        if (song != null) songs.add(song);
      }

      final row = rows.first;
      return PlaylistModel(
        id: row['id'] as String,
        name: row['name'] as String? ?? '未命名歌单',
        songs: songs,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row['created_at'] as int,
        ),
      );
    } catch (e, s) {
      AppLog.warn('读取歌单详情失败', tag: '歌单', error: e, stackTrace: s);
      return null;
    }
  }

  Future<bool> savePlaylist(PlaylistModel playlist) async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        await txn.insert(
          'playlists',
          {
            'id': playlist.id,
            'name': playlist.name,
            'created_at': playlist.createdAt.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        await txn.delete(
          'playlist_songs',
          where: 'playlist_id = ?',
          whereArgs: [playlist.id],
        );

        if (playlist.songs.isEmpty) return;
        final batch = txn.batch();
        for (var i = 0; i < playlist.songs.length; i++) {
          batch.insert(
            'playlist_songs',
            _songRow(playlist.id, playlist.songs[i], i),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> deletePlaylist(String id) async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        await txn.delete(
          'playlist_songs',
          where: 'playlist_id = ?',
          whereArgs: [id],
        );
        await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
      });
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> addSongToPlaylist(String playlistId, SongModel song) async {
    try {
      final db = await AppDatabase.instance;
      if (!await _playlistExists(db, playlistId)) return false;

      final existing = await db.query(
        'playlist_songs',
        columns: ['song_id'],
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, song.id],
        limit: 1,
      );
      if (existing.isNotEmpty) return true;

      await db.insert(
        'playlist_songs',
        _songRow(playlistId, song, await _nextPosition(db, playlistId)),
      );
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  // 批量添加：一次事务内插入，已存在的歌曲直接跳过，返回实际新增数量
  Future<int> addSongsToPlaylist(
      String playlistId, List<SongModel> songs) async {
    if (songs.isEmpty) return 0;
    try {
      final db = await AppDatabase.instance;
      if (!await _playlistExists(db, playlistId)) return 0;

      final existingRows = await db.query(
        'playlist_songs',
        columns: ['song_id'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
      );
      final existingIds = <int>{
        for (final row in existingRows) row['song_id'] as int,
      };

      var position = await _nextPosition(db, playlistId);
      var added = 0;
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (final song in songs) {
          if (!existingIds.add(song.id)) continue;
          batch.insert(
            'playlist_songs',
            _songRow(playlistId, song, position++),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          added += 1;
        }
        if (added > 0) await batch.commit(noResult: true);
      });
      return added;
    } catch (e, s) {
      AppLog.error('批量添加歌曲到歌单失败', tag: '歌单', error: e, stackTrace: s);
      return 0;
    }
  }

  Future<bool> removeSongFromPlaylist(String playlistId, int songId) async {
    try {
      final db = await AppDatabase.instance;
      await db.delete(
        'playlist_songs',
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, songId],
      );
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  // 批量移除：一条 DELETE 语句处理全部目标歌曲
  Future<bool> removeSongsFromPlaylist(
      String playlistId, Set<int> songIds) async {
    if (songIds.isEmpty) return false;
    try {
      final db = await AppDatabase.instance;
      final placeholders = List.filled(songIds.length, '?').join(', ');
      await db.delete(
        'playlist_songs',
        where: 'playlist_id = ? AND song_id IN ($placeholders)',
        whereArgs: [playlistId, ...songIds],
      );
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  Future<List<int>> getFavoriteIds() async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query(
        'favorites',
        columns: ['song_id'],
        orderBy: 'added_at ASC',
      );
      return [for (final row in rows) row['song_id'] as int];
    } catch (e, s) {
      AppLog.error('读取歌单列表失败', tag: '歌单', error: e, stackTrace: s);
      return [];
    }
  }

  Future<bool> isFavorite(int songId) async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query(
        'favorites',
        columns: ['song_id'],
        where: 'song_id = ?',
        whereArgs: [songId],
        limit: 1,
      );
      return rows.isNotEmpty;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> toggleFavorite(SongModel song) async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        final rows = await txn.query(
          'favorites',
          columns: ['song_id'],
          where: 'song_id = ?',
          whereArgs: [song.id],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          await txn.delete(
            'favorites',
            where: 'song_id = ?',
            whereArgs: [song.id],
          );
        } else {
          await txn.insert(
            'favorites',
            {
              'song_id': song.id,
              'added_at': DateTime.now().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> saveFavoriteIds(List<int> ids) async {
    try {
      final db = await AppDatabase.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete('favorites');
        if (ids.isEmpty) return;
        final batch = txn.batch();
        for (var i = 0; i < ids.length; i++) {
          batch.insert(
            'favorites',
            {'song_id': ids[i], 'added_at': now + i},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
      return true;
    } catch (e, s) {
      AppLog.error('歌单数据库操作失败', tag: '歌单', error: e, stackTrace: s);
      return false;
    }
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

  Map<String, Object> _songRow(
      String playlistId, SongModel song, int position) {
    return {
      'playlist_id': playlistId,
      'song_id': song.id,
      'position': position,
      'data': jsonEncode(song.toJson()),
    };
  }

  SongModel? _songFromData(Object? data) {
    if (data is! String || data.isEmpty) return null;
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return SongModel.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _playlistExists(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      'playlists',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> _nextPosition(DatabaseExecutor db, String playlistId) async {
    final rows = await db.rawQuery(
      'SELECT MAX(position) AS max_position FROM playlist_songs '
      'WHERE playlist_id = ?',
      [playlistId],
    );
    final maxPosition =
        rows.isEmpty ? null : rows.first['max_position'] as int?;
    return (maxPosition ?? -1) + 1;
  }
}
