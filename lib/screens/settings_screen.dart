import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';
import '../services/app_log_service.dart';
import '../services/theme_service.dart';
import '../widgets/lp_style.dart';
import '../widgets/lp_toast.dart';

// 主题设置页面
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '设置',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  LpGlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      children: [
                        LpMenuRow(
                          icon: Icons.brightness_6,
                          title: '主题模式',
                          subtitle: _themeModeName(context),
                          onTap: () => _showThemeModeDialog(context),
                        ),
                        LpMenuRow(
                          icon: Icons.palette,
                          title: '主题颜色',
                          subtitle: ThemeService
                              .colors[context.watch<ThemeProvider>().colorIndex]
                              .name,
                          onTap: () => _showColorDialog(context),
                        ),
                        LpMenuRow(
                          icon: Icons.wallpaper,
                          title: '背景图片',
                          subtitle:
                              context.watch<ThemeProvider>().hasBackgroundImage
                                  ? '已设置自定义背景'
                                  : '未设置，使用默认渐变',
                          onTap: () => _showBackgroundDialog(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  LpGlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ListenableBuilder(
                      listenable: AppLogService.instance,
                      builder: (context, _) {
                        final logService = AppLogService.instance;
                        return _switchRow(
                          palette,
                          title: '悬浮日志窗',
                          subtitle: logService.visible
                              ? '已显示，可拖动、缩放与复制'
                              : '在应用内悬浮显示运行日志，便于排查问题',
                          value: logService.visible,
                          onChanged: logService.setVisible,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      '本地播放器 · 本地音乐',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _switchRow(
    LpPalette palette, {
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.developer_mode, size: 18, color: palette.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: palette.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  String _themeModeName(BuildContext context) {
    switch (context.watch<ThemeProvider>().themeMode) {
      case 'light':
        return '浅色模式';
      case 'dark':
        return '深色模式';
      default:
        return '跟随系统';
    }
  }

  void _showThemeModeDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return AlertDialog(
            title: const Text('主题模式'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<String>(
                  dense: true,
                  title: const Text('跟随系统'),
                  value: 'system',
                  groupValue: themeProvider.themeMode,
                  onChanged: (v) {
                    if (v != null) {
                      themeProvider.setThemeMode(v);
                      Navigator.pop(ctx);
                    }
                  },
                ),
                RadioListTile<String>(
                  dense: true,
                  title: const Text('浅色模式'),
                  value: 'light',
                  groupValue: themeProvider.themeMode,
                  onChanged: (v) {
                    if (v != null) {
                      themeProvider.setThemeMode(v);
                      Navigator.pop(ctx);
                    }
                  },
                ),
                RadioListTile<String>(
                  dense: true,
                  title: const Text('深色模式'),
                  value: 'dark',
                  groupValue: themeProvider.themeMode,
                  onChanged: (v) {
                    if (v != null) {
                      themeProvider.setThemeMode(v);
                      Navigator.pop(ctx);
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showBackgroundDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          final palette = LpPalette.of(context);
          final path = themeProvider.backgroundImage;

          return AlertDialog(
            title: const Text('背景图片'),
            contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 160,
                    width: double.maxFinite,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: palette.glassStrong,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.divider),
                    ),
                    child: path == null
                        ? Center(
                            child: Text(
                              '当前使用主题渐变背景',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          )
                        : Image.file(
                            File(path),
                            key: ValueKey(path),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Center(
                              child: Text(
                                '图片已失效',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '图片铺满整个页面，并叠加轻微遮罩，保证文字清晰可读',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              if (path != null)
                TextButton(
                  onPressed: () {
                    themeProvider.clearBackgroundImage();
                    LpToast.show(context, '已恢复默认背景');
                  },
                  child: const Text('移除'),
                ),
              TextButton(
                onPressed: () => _pickBackgroundImage(context),
                child: const Text('选择图片'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _pickBackgroundImage(BuildContext context) async {
    final themeProvider = context.read<ThemeProvider>();
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    final files = result?.files ?? const <PlatformFile>[];
    final sourcePath = files.isEmpty ? null : files.first.path;
    if (sourcePath == null) return;

    try {
      await themeProvider.setBackgroundImage(sourcePath);
    } catch (_) {
      if (!context.mounted) return;
      LpToast.show(context, '设置背景图片失败');
      return;
    }
    if (!context.mounted) return;
    LpToast.show(context, '背景图片已更新');
  }

  void _showColorDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          final palette = LpPalette.of(context);
          return AlertDialog(
            title: const Text('主题颜色'),
            contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: List.generate(
                    ThemeService.colors.length,
                    (index) {
                      final color = Color(ThemeService.colors[index].color);
                      final isSelected = themeProvider.colorIndex == index;
                      final onColor = color.computeLuminance() > 0.6
                          ? LpPalette.onAccentInverse
                          : LpPalette.onAccent;
                      return GestureDetector(
                        onTap: () {
                          themeProvider.setColor(index);
                          Navigator.pop(ctx);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected
                                  ? palette.textPrimary
                                  : palette.divider,
                              width: isSelected ? 3 : 1,
                            ),
                          ),
                          child: isSelected
                              ? Icon(Icons.check, color: onColor, size: 20)
                              : null,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
