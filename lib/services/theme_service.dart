import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';

class ThemeService {
  static const String _themeIndexKey = 'app_theme_index';
  static const String _themeModeKey =
      'app_theme_mode'; // 'light', 'dark', 'system'
  static const String _backgroundImageKey = 'app_background_image';
  static const String _backgroundImagePrefix = 'lp_background_';

  static const List<ColorOption> colors = [
    ColorOption(name: '蓝色', color: 0xFF0078D4),
    ColorOption(name: '浅蓝', color: 0xFF93E0FF),
    ColorOption(name: '赭橙', color: 0xFFDC5712),
    ColorOption(name: '天蓝', color: 0xFF24A9E1),
    ColorOption(name: '深红', color: 0xFFA11715),
    ColorOption(name: '森绿', color: 0xFF068043),
    ColorOption(name: '珊瑚红', color: 0xFFFF425D),
    ColorOption(name: '金黄', color: 0xFFFFB902),
    ColorOption(name: '紫罗兰', color: 0xFF9A72EF),
    ColorOption(name: '橄榄绿', color: 0xFF638B0C),
    ColorOption(name: '品红', color: 0xFFF100B5),
    ColorOption(name: '樱花粉', color: 0xFFFF8EB6),
    ColorOption(name: '纯白', color: 0xFFFFFFFF),
    ColorOption(name: '荧光绿', color: 0xFF1EFF00),
    ColorOption(name: '纯黑', color: 0xFF000000),
  ];

  Future<int> getColorIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_themeIndexKey) ?? 0;
  }

  Future<void> setColorIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeIndexKey, index);
    AppLog.debug('主题色切换为索引：$index', tag: '设置');
  }

  Future<String> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeModeKey) ?? 'system';
  }

  Future<void> setThemeMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, mode);
    AppLog.debug('主题模式切换为：$mode', tag: '设置');
  }

  Future<Color> getCurrentColor() async {
    final index = await getColorIndex();
    if (index < colors.length) {
      return Color(colors[index].color);
    }
    return Color(colors[0].color);
  }

  Future<String?> getBackgroundImage() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_backgroundImageKey);
    if (path == null || path.isEmpty) return null;
    if (!await File(path).exists()) {
      await prefs.remove(_backgroundImageKey);
      return null;
    }
    return path;
  }

  Future<String> saveBackgroundImage(String sourcePath) async {
    final directory = await getApplicationDocumentsDirectory();
    final extension = p.extension(sourcePath);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = File(
      p.join(directory.path, '$_backgroundImagePrefix$stamp$extension'),
    );
    await File(sourcePath).copy(target.path);
    await _deleteOtherBackgroundImages(target.path);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backgroundImageKey, target.path);
    AppLog.debug('保存背景图：${target.path}', tag: '设置');
    return target.path;
  }

  Future<void> clearBackgroundImage() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_backgroundImageKey);
    await prefs.remove(_backgroundImageKey);
    if (path != null && path.isNotEmpty) {
      await _deleteFile(path);
    }
    AppLog.debug('清除背景图', tag: '设置');
  }

  Future<void> _deleteOtherBackgroundImages(String keepPath) async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith(_backgroundImagePrefix)) continue;
        if (entity.path == keepPath) continue;
        await _deleteFile(entity.path);
      }
    } catch (_) {}
  }

  Future<void> _deleteFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

class ColorOption {
  final String name;
  final int color;

  const ColorOption({
    required this.name,
    required this.color,
  });
}
