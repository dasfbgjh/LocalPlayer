import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/song_model.dart';
import 'app_logger.dart';
import 'storage/app_database.dart';

// 恢复用的播放现场：队列、当前曲目下标、该曲目的播放进度
class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.songs,
    required this.index,
    required this.songId,
    required this.positionMs,
  });

  final List<SongModel> songs;
  final int index;
  final int songId;
  final int positionMs;
}

// 音乐播放队列与当前歌曲进度的持久化。
// 队列变化少、体积大，进度变化频繁、体积小，两者分开存，
// 进度只更新状态表里的几行，不再重写整个队列。
class PlaybackStateService {
  static const String _queueIndexKey = 'queue_index';
  static const String _progressSongIdKey = 'progress_song_id';
  static const String _progressIndexKey = 'progress_index';
  static const String _progressPositionKey = 'progress_position_ms';

  static Future<void> saveQueue(List<SongModel> songs, int index) async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        await txn.delete('playback_queue');

        if (songs.isNotEmpty) {
          final batch = txn.batch();
          for (var i = 0; i < songs.length; i++) {
            batch.insert('playback_queue', {
              'position': i,
              'song_id': songs[i].id,
              'data': jsonEncode(songs[i].toJson()),
            });
          }
          await batch.commit(noResult: true);
        }

        await _writeState(txn, _queueIndexKey, index);
      });
      AppLog.debug('保存播放队列：${songs.length} 首，当前索引 $index', tag: '播放');
    } catch (e, s) {
      AppLog.warn('保存播放队列失败', tag: '播放', error: e, stackTrace: s);
    }
  }

  static Future<void> saveProgress({
    required int songId,
    required int index,
    required int positionMs,
  }) async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        await _writeState(txn, _progressSongIdKey, songId);
        await _writeState(txn, _progressIndexKey, index);
        await _writeState(txn, _progressPositionKey, positionMs);
      });
    } catch (e, s) {
      AppLog.warn('保存播放进度失败', tag: '播放', error: e, stackTrace: s);
    }
  }

  static Future<PlaybackSnapshot?> load() async {
    try {
      final db = await AppDatabase.instance;
      final queueRows =
          await db.query('playback_queue', orderBy: 'position ASC');
      if (queueRows.isEmpty) return null;

      final songs = <SongModel>[];
      for (final row in queueRows) {
        final song = _songFromData(row['data']);
        if (song != null) songs.add(song);
      }
      if (songs.isEmpty) return null;

      final stateRows = await db.query('playback_state');
      final state = <String, int>{};
      for (final row in stateRows) {
        final value = int.tryParse(row['value'] as String? ?? '');
        if (value != null) state[row['key'] as String] = value;
      }

      return PlaybackSnapshot(
        songs: songs,
        index: state[_progressIndexKey] ?? state[_queueIndexKey] ?? 0,
        songId: state[_progressSongIdKey] ?? songs.first.id,
        positionMs: state[_progressPositionKey] ?? 0,
      );
    } catch (e, s) {
      AppLog.warn('恢复播放现场失败，按无历史记录处理', tag: '播放', error: e, stackTrace: s);
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final db = await AppDatabase.instance;
      await db.transaction((txn) async {
        await txn.delete('playback_queue');
        await txn.delete('playback_state');
      });
      AppLog.debug('清除播放现场', tag: '播放');
    } catch (e, s) {
      AppLog.warn('清除播放现场失败', tag: '播放', error: e, stackTrace: s);
    }
  }

  static Future<void> _writeState(
    DatabaseExecutor db,
    String key,
    int value,
  ) async {
    await db.insert(
      'playback_state',
      {'key': key, 'value': value.toString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static SongModel? _songFromData(Object? data) {
    if (data is! String || data.isEmpty) return null;
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return SongModel.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }
}
