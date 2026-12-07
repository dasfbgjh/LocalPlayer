import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';

// 音乐列表排序设置的持久化
class MusicSortService {
  static const String _fieldKey = 'music_sort_field';
  static const String _ascendingKey = 'music_sort_ascending';

  Future<String?> loadField() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_fieldKey);
  }

  Future<bool> loadAscending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_ascendingKey) ?? true;
  }

  Future<void> saveField(String field) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_fieldKey, field);
    AppLog.debug('保存音乐排序字段：$field', tag: '音乐');
  }

  Future<void> saveAscending(bool ascending) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_ascendingKey, ascending);
    AppLog.debug('保存音乐排序方向：${ascending ? '升序' : '降序'}', tag: '音乐');
  }
}
