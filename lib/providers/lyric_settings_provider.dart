import 'package:flutter/material.dart';
import '../services/lyric_settings_service.dart';

class LyricSettingsProvider with ChangeNotifier {
  final LyricSettingsService _service = LyricSettingsService();

  double _fontSize = LyricSettingsService.defaultFontSize;
  int _currentColorIndex = LyricSettingsService.defaultCurrentColorIndex;
  int _otherColorIndex = LyricSettingsService.defaultOtherColorIndex;

  double get fontSize => _fontSize;
  int get currentColorIndex => _currentColorIndex;
  int get otherColorIndex => _otherColorIndex;

  List<LyricColorOption> get colorOptions => LyricColorOption.options;
  LyricColorOption get currentColorOption => colorOptions[_currentColorIndex];
  LyricColorOption get otherColorOption => colorOptions[_otherColorIndex];

  Color? get currentColor => currentColorOption.color;
  Color? get otherColor => otherColorOption.color;

  Future<void> loadSettings() async {
    _fontSize = await _service.getFontSize();
    _currentColorIndex = await _service.getCurrentColorIndex();
    _otherColorIndex = await _service.getOtherColorIndex();
    notifyListeners();
  }

  Future<void> setFontSize(double size) async {
    final value = size.clamp(
        LyricSettingsService.minFontSize, LyricSettingsService.maxFontSize);
    if (value == _fontSize) return;
    await _service.setFontSize(value);
    _fontSize = value;
    notifyListeners();
  }

  Future<void> setCurrentColorIndex(int index) async {
    if (index < 0 || index >= colorOptions.length) return;
    await _service.setCurrentColorIndex(index);
    _currentColorIndex = index;
    notifyListeners();
  }

  Future<void> setOtherColorIndex(int index) async {
    if (index < 0 || index >= colorOptions.length) return;
    await _service.setOtherColorIndex(index);
    _otherColorIndex = index;
    notifyListeners();
  }
}
