import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/song_model.dart';
import 'app_logger.dart';
import 'storage/app_database.dart';

// 最近播放记录的持久化，最多保留 maxCount 首，超出时丢弃最早的记录
class RecentlyPlayedService {
  static const int maxCount = 50;

  static Future<List<SongModel>> load() async {
    try {
      final db = await AppDatabase.instance;
      final rows = await db.query(
        'recently_played',
        orderBy: 'played_at DESC',
        limit: maxCount,
      );

      final songs = <SongModel>[];
      for (final row in rows) {
        final song = _songFromData(row['data']);
        if (song != null) songs.add(song);
      }
      return songs;
    } catch (e, s) {
      AppLog.warn('读取最近播放记录失败', tag: '播放', error: e, stackTrace: s);
      return [];
    }
  }

  static Future<void> save(List<SongModel> songs) async {
    try {
      final db = await AppDatabase.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      final items =
          songs.length > maxCount ? songs.sublist(0, maxCount) : songs;

      await db.transaction((txn) async {
        await txn.delete('recently_played');
        if (items.isEmpty) return;

        final batch = txn.batch();
        for (var i = 0; i < items.length; i++) {
          batch.insert(
            'recently_played',
            {
              'song_id': items[i].id,
              'played_at': now - i,
              'data': jsonEncode(items[i].toJson()),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
      AppLog.debug('保存最近播放记录：${items.length} 首', tag: '播放');
    } catch (e, s) {
      AppLog.warn('保存最近播放记录失败', tag: '播放', error: e, stackTrace: s);
    }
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
