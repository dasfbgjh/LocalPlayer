import 'package:shared_preferences/shared_preferences.dart';

// 图片浏览方式（列表 / 瀑布流）的持久化
class PhotoViewModeService {
  static const String _waterfallKey = 'photo_waterfall';

  static Future<bool?> loadWaterfall() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_waterfallKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveWaterfall(bool waterfall) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_waterfallKey, waterfall);
    } catch (_) {
      // 写入失败不影响当前浏览方式
    }
  }
}
