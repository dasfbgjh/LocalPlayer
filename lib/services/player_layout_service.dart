import 'package:shared_preferences/shared_preferences.dart';

// 播放窗口高度持久化：保存的是相对最大可用高度的比例，
// 换设备或旋转屏幕后按新的可用高度换算，避免固定像素值越界。
class PlayerLayoutService {
  static const String _videoHeightKey = 'video_player_height_ratio';
  static const String _liveHeightKey = 'live_player_height_ratio';

  static Future<double?> loadVideoHeightRatio() => _load(_videoHeightKey);

  static Future<void> saveVideoHeightRatio(double ratio) =>
      _save(_videoHeightKey, ratio);

  static Future<double?> loadLiveHeightRatio() => _load(_liveHeightKey);

  static Future<void> saveLiveHeightRatio(double ratio) =>
      _save(_liveHeightKey, ratio);

  static Future<double?> _load(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getDouble(key);
      if (value == null) return null;
      return value.clamp(0.0, 1.0).toDouble();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _save(String key, double ratio) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(key, ratio.clamp(0.0, 1.0));
    } catch (_) {
      // 写入失败不影响当前布局
    }
  }
}
