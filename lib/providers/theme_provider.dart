import 'package:flutter/material.dart';
import '../services/app_logger.dart';
import '../services/theme_service.dart';
import '../widgets/lp_style.dart';

class ThemeProvider with ChangeNotifier {
  final ThemeService _service = ThemeService();

  Color _primaryColor = const Color(0xFF0078D4);
  int _colorIndex = 0;
  String _themeMode = 'system'; // 'light', 'dark', 'system'
  String? _backgroundImage;

  Color get primaryColor => _primaryColor;
  int get colorIndex => _colorIndex;
  String get themeMode => _themeMode;
  String? get backgroundImage => _backgroundImage;
  bool get hasBackgroundImage => _backgroundImage != null;
  ThemeMode get materialThemeMode {
    switch (_themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> loadTheme() async {
    _colorIndex = await _service.getColorIndex();
    _primaryColor = await _service.getCurrentColor();
    _themeMode = await _service.getThemeMode();
    _backgroundImage = await _service.getBackgroundImage();
    AppLog.debug(
      '加载主题：模式 $_themeMode，色索引 $_colorIndex，背景图 ${_backgroundImage != null}',
      tag: '设置',
    );
    notifyListeners();
  }

  Future<void> setBackgroundImage(String sourcePath) async {
    _backgroundImage = await _service.saveBackgroundImage(sourcePath);
    notifyListeners();
  }

  Future<void> clearBackgroundImage() async {
    await _service.clearBackgroundImage();
    _backgroundImage = null;
    notifyListeners();
  }

  Future<void> setColor(int index) async {
    if (index < 0 || index >= ThemeService.colors.length) return;
    await _service.setColorIndex(index);
    _colorIndex = index;
    _primaryColor = Color(ThemeService.colors[index].color);
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    await _service.setThemeMode(mode);
    _themeMode = mode;
    notifyListeners();
  }

  ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _primaryColor,
          brightness: Brightness.light,
        ),
        dialogTheme: DialogTheme(
          backgroundColor: LpPalette.surfaceLight.withOpacity(0.97),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          titleTextStyle: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: LpPalette.sheetDark,
          ),
          contentTextStyle: const TextStyle(
            fontSize: 14,
            color: LpPalette.textMutedLight,
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: LpPalette.surfaceLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: LpPalette.surfaceLight.withOpacity(0.97),
          elevation: 4,
          contentTextStyle: const TextStyle(
            fontSize: 14,
            height: 1.3,
            color: LpPalette.sheetDark,
          ),
          actionTextColor: _primaryColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: LpPalette.dividerLight),
          ),
        ),
      );

  ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _primaryColor,
          brightness: Brightness.dark,
        ),
        dialogTheme: DialogTheme(
          backgroundColor: LpPalette.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          titleTextStyle: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: LpPalette.onMedia,
          ),
          contentTextStyle: TextStyle(
            fontSize: 14,
            color: LpPalette.onMedia.withOpacity(0.72),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: LpPalette.sheetDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: LpPalette.surfaceDark,
          elevation: 8,
          contentTextStyle: const TextStyle(
            fontSize: 14,
            height: 1.3,
            color: LpPalette.onMedia,
          ),
          actionTextColor: _primaryColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: LpPalette.dividerDark),
          ),
        ),
      );
}
