import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';
import 'theme_service.dart';

class LyricColorOption {
  final String name;
  final Color? color;

  const LyricColorOption({required this.name, this.color});

  // 与主题可选颜色保持一致，另加一个"跟随主题"用于回退到强调色
  static final List<LyricColorOption> options = [
    const LyricColorOption(name: '跟随主题'),
    for (final option in ThemeService.colors)
      LyricColorOption(name: option.name, color: Color(option.color)),
  ];
}

class LyricSettingsService {
  static const String _fontSizeKey = 'lyric_font_size';
  static const String _currentColorIndexKey = 'lyric_current_color_index';
  static const String _otherColorIndexKey = 'lyric_other_color_index';
  static const String _legacyColorIndexKey = 'lyric_color_index';

  static const double defaultFontSize = 18.0;
  static const double minFontSize = 12.0;
  static const double maxFontSize = 28.0;

  static const int defaultCurrentColorIndex = 0;
  // 其它行默认白色，按主题色列表中的"纯白"定位，避免写死下标
  static final int defaultOtherColorIndex = _indexOfWhite();

  static int _indexOfWhite() {
    final index = LyricColorOption.options.indexWhere(
      (option) => option.color == const Color(0xFFFFFFFF),
    );
    return index < 0 ? 1 : index;
  }

  Future<double> getFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getDouble(_fontSizeKey) ?? defaultFontSize;
    return value.clamp(minFontSize, maxFontSize).toDouble();
  }

  Future<void> setFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      _fontSizeKey,
      size.clamp(minFontSize, maxFontSize).toDouble(),
    );
    AppLog.debug('歌词字号设置为：$size', tag: '歌词');
  }

  Future<int> getCurrentColorIndex() async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getInt(_legacyColorIndexKey);
    final index = prefs.getInt(_currentColorIndexKey) ??
        legacy ??
        defaultCurrentColorIndex;
    return _validIndex(index, defaultCurrentColorIndex);
  }

  Future<int> getOtherColorIndex() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_otherColorIndexKey) ?? defaultOtherColorIndex;
    return _validIndex(index, defaultOtherColorIndex);
  }

  Future<void> setCurrentColorIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_currentColorIndexKey, index);
    AppLog.debug('歌词当前行颜色索引：$index', tag: '歌词');
  }

  Future<void> setOtherColorIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_otherColorIndexKey, index);
    AppLog.debug('歌词其它行颜色索引：$index', tag: '歌词');
  }

  int _validIndex(int index, int fallback) {
    if (index < 0 || index >= LyricColorOption.options.length) return fallback;
    return index;
  }
}
