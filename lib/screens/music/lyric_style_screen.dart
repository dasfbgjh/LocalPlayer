import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/lyric_settings_provider.dart';
import '../../services/lyric_settings_service.dart';
import '../../widgets/lp_style.dart';

// 歌词样式设置页面 - 字号与当前行/其它行颜色
class LyricStyleScreen extends StatelessWidget {
  const LyricStyleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Consumer<LyricSettingsProvider>(
          builder: (context, settings, child) {
            return Column(
              children: [
                LpPageHeader(
                  title: '歌词设置',
                  subtitle: '字号 · 当前行颜色 · 其它行颜色',
                  onBack: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _preview(palette, settings),
                        const SizedBox(height: 22),
                        _sectionTitle(palette, '文字大小'),
                        const SizedBox(height: 4),
                        _fontSizeControl(palette, settings),
                        const SizedBox(height: 18),
                        _sectionTitle(palette, '当前行颜色'),
                        const SizedBox(height: 10),
                        _colorOptions(
                          palette,
                          settings,
                          settings.currentColorIndex,
                          settings.setCurrentColorIndex,
                        ),
                        const SizedBox(height: 18),
                        _sectionTitle(palette, '其它行颜色'),
                        const SizedBox(height: 10),
                        _colorOptions(
                          palette,
                          settings,
                          settings.otherColorIndex,
                          settings.setOtherColorIndex,
                        ),
                        const SizedBox(height: 18),
                        _hint(palette),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _preview(LpPalette palette, LyricSettingsProvider settings) {
    final currentColor = settings.currentColor ?? palette.accent;
    final otherColor = settings.otherColor ?? LpPalette.onMedia;
    final fontSize = settings.fontSize;

    Widget line(String text, TextStyle style) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: style,
      );
    }

    return Container(
      height: 180,
      width: double.infinity,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.divider, width: 0.8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: LpPalette.artworkPreviewGradient,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          line(
            '上一句歌词',
            TextStyle(
              fontSize: fontSize,
              color: otherColor.withOpacity(0.4),
            ),
          ),
          const SizedBox(height: 12),
          line(
            '当前播放的歌词',
            TextStyle(
              fontSize: fontSize + 4,
              fontWeight: FontWeight.bold,
              color: currentColor,
            ),
          ),
          const SizedBox(height: 12),
          line(
            '下一句歌词',
            TextStyle(
              fontSize: fontSize,
              color: otherColor.withOpacity(0.82),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fontSizeControl(LpPalette palette, LyricSettingsProvider settings) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: palette.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.divider, width: 0.8),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '字号',
                  style: TextStyle(fontSize: 13, color: palette.textSecondary),
                ),
                Text(
                  '${settings.fontSize.round()}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.accent,
                  ),
                ),
              ],
            ),
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 2,
              activeTrackColor: palette.accent,
              inactiveTrackColor: palette.divider,
              thumbColor: palette.accent,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              overlayColor: palette.accent.withOpacity(0.25),
            ),
            child: Slider(
              value: settings.fontSize,
              min: LyricSettingsService.minFontSize,
              max: LyricSettingsService.maxFontSize,
              divisions: (LyricSettingsService.maxFontSize -
                      LyricSettingsService.minFontSize)
                  .toInt(),
              onChanged: (value) => settings.setFontSize(value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colorOptions(
    LpPalette palette,
    LyricSettingsProvider settings,
    int selectedIndex,
    ValueChanged<int> onSelected,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(settings.colorOptions.length, (index) {
        final option = settings.colorOptions[index];
        final selected = selectedIndex == index;

        return GestureDetector(
          onTap: () => onSelected(index),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? palette.accentFill : palette.glass,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? palette.accentFill : palette.divider,
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: option.color ?? palette.accent,
                    border: Border.all(
                      color: selected
                          ? LpPalette.onAccent.withOpacity(0.7)
                          : palette.divider,
                      width: 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  option.name,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected ? LpPalette.onAccent : palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _sectionTitle(LpPalette palette, String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: palette.accent,
      ),
    );
  }

  Widget _hint(LpPalette palette) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.glass,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.divider, width: 0.8),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: palette.accent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '点击歌词任意一行可跳转到该句播放',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
