import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/song_model.dart';

// 最近播放记录的持久化，最多保留 maxCount 首，超出时丢弃最早的记录
class RecentlyPlayedService {
  static const String _key = 'music_recently_played';
  static const int maxCount = 50;

  static Future<List<SongModel>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return [];

      final List<dynamic> jsonList = json.decode(raw);
      final songs = jsonList
          .map((item) => SongModel.fromJson(item as Map<String, dynamic>))
          .toList();
      return songs.length > maxCount ? songs.sublist(0, maxCount) : songs;
    } catch (_) {
      // 数据损坏时按无记录处理
      return [];
    }
  }

  static Future<void> save(List<SongModel> songs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        json.encode(songs.map((song) => song.toJson()).toList()),
      );
    } catch (_) {
      // 写入失败不影响当前播放
    }
  }
}
