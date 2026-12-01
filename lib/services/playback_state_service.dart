import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song_model.dart';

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
// 队列变化少、体积大，进度变化频繁、体积小，两者分开存，避免每次写进度都重写整个队列。
class PlaybackStateService {
  static const String _queueKey = 'music_queue_songs';
  static const String _indexKey = 'music_queue_index';
  static const String _songIdKey = 'music_progress_song_id';
  static const String _positionKey = 'music_progress_position_ms';

  static Future<void> saveQueue(List<SongModel> songs, int index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _queueKey,
        json.encode(songs.map((song) => song.toJson()).toList()),
      );
      await prefs.setInt(_indexKey, index);
    } catch (_) {
      // 写入失败不影响当前播放
    }
  }

  static Future<void> saveProgress({
    required int songId,
    required int index,
    required int positionMs,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_songIdKey, songId);
      await prefs.setInt(_indexKey, index);
      await prefs.setInt(_positionKey, positionMs);
    } catch (_) {
      // 写入失败不影响当前播放
    }
  }

  static Future<PlaybackSnapshot?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawQueue = prefs.getString(_queueKey);
      if (rawQueue == null || rawQueue.isEmpty) return null;

      final List<dynamic> jsonList = json.decode(rawQueue);
      final songs = jsonList
          .map((item) => SongModel.fromJson(item as Map<String, dynamic>))
          .toList();
      if (songs.isEmpty) return null;

      return PlaybackSnapshot(
        songs: songs,
        index: prefs.getInt(_indexKey) ?? 0,
        songId: prefs.getInt(_songIdKey) ?? songs.first.id,
        positionMs: prefs.getInt(_positionKey) ?? 0,
      );
    } catch (_) {
      // 数据损坏时按无历史记录处理
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_queueKey);
      await prefs.remove(_indexKey);
      await prefs.remove(_songIdKey);
      await prefs.remove(_positionKey);
    } catch (_) {
      // 清理失败时残留数据会在下次恢复时被覆盖
    }
  }
}
