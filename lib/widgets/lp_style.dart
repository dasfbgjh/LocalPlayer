import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart' as app;
import '../models/video_model.dart';
import '../providers/theme_provider.dart';
import '../services/app_logger.dart';
import '../services/audio_spectrum_service.dart';
import '../services/media_metadata_service.dart';
import '../services/video_library_service.dart';

class LpPalette {
  final bool isDark;
  final Color accent;
  final Color accentFill;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color glass;
  final Color glassStrong;
  final Color surface;
  final Color barFill;
  final Color favorite;
  final Color danger;
  final Color sheet;
  final Color shadow;
  final List<Color> gradient;

  // 以下颜色与主题无关（始终用于强调色填充、媒体画面之上、纯黑播放器背景），
  // 统一放在色板里，避免各页面各写一份字面量
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color onMedia = Color(0xFFFFFFFF);
  static const Color onMediaSecondary = Color(0xCCFFFFFF);
  static const Color onMediaDivider = Color(0x33FFFFFF);
  static const Color mediaBackground = Color(0xFF000000);
  static const Color mediaScrim = Color(0xCC000000);
  static const Color mediaScrimSoft = Color(0xB3000000);
  static const Color onAccentInverse = Color(0xFF000000);
  static const List<Color> artworkPreviewGradient = [
    Color(0xFF1B3C63),
    Color(0xFF08131F),
  ];

  // 明暗固定值：ThemeData 组件主题与色板共用同一份定义
  static const Color sheetDark = Color(0xFF12283D);
  static const Color surfaceDark = Color(0xFF16304F);
  static const Color surfaceLight = Color(0xFFF7FBFF);
  static const Color textMutedLight = Color(0xFF5C7386);
  static const Color dividerLight = Color(0x17000000);
  static const Color dividerDark = Color(0x24FFFFFF);

  // 封面之上叠加的压暗遮罩（明暗两套）
  static const List<Color> artworkOverlayDark = [
    Color(0x7D000000),
    Color(0x7D000000),
  ];
  static const List<Color> artworkOverlayLight = [
    Color(0x54000000),
    Color(0x1B000000),
  ];
  // 无封面时背景星点
  static const Color starDark = Color(0xFF214B64);
  static const Color starLight = Color(0xFF98B8FB);
  // 强调色渐变背景之上的压暗遮罩
  static const List<Color> backdropScrim = [
    Color(0x80000000),
    Color(0x80000000),
    Color(0xB3000000),
  ];

  const LpPalette({
    required this.isDark,
    required this.accent,
    required this.accentFill,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.glass,
    required this.glassStrong,
    required this.surface,
    required this.barFill,
    required this.favorite,
    required this.danger,
    required this.sheet,
    required this.shadow,
    required this.gradient,
  });

  factory LpPalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final accent = isDark ? _accentColor(primary) : primary;
    final accentFill = isDark ? _fillColor(primary) : primary;

    if (isDark) {
      return LpPalette(
        isDark: true,
        accent: accent,
        accentFill: accentFill,
        textPrimary: Colors.white,
        textSecondary: const Color(0xFFCCCCCC),
        divider: dividerDark,
        glass: Colors.white.withOpacity(0.07),
        glassStrong: Colors.white.withOpacity(0.14),
        surface: surfaceDark,
        barFill: Colors.white.withOpacity(0.05),
        favorite: const Color(0xFFFF6B6B),
        danger: const Color(0xFFFF6B6B),
        sheet: sheetDark,
        shadow: const Color(0x66000000),
        gradient: const [
          Color(0xFF1B3C63),
          Color(0xFF122A45),
          Color(0xFF08131F),
        ],
      );
    }

    return LpPalette(
      isDark: false,
      accent: accent,
      accentFill: accentFill,
      textPrimary: const Color(0xFF000000),
      textSecondary: const Color(0xFF404040),
      divider: dividerLight,
      glass: Colors.white.withOpacity(0.4),
      glassStrong: Colors.white.withOpacity(0.78),
      surface: surfaceLight,
      barFill: Colors.white.withOpacity(0.24),
      favorite: const Color(0xFFE53935),
      danger: const Color(0xFFE53935),
      sheet: Colors.white,
      shadow: const Color(0x24000000),
      gradient: const [
        Color(0xFFA9CEE8),
        Color(0xFFC4DCF0),
        Color(0xFFD9E8F5),
      ],
    );
  }

  static Color _fillColor(Color base) {
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withLightness(math.min(hsl.lightness, 0.44))
        .withSaturation(math.max(hsl.saturation, 0.65))
        .toColor();
  }

  static Color _accentColor(Color base) {
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withSaturation(math.max(hsl.saturation, 0.55))
        .withLightness(hsl.lightness.clamp(0.55, 0.68))
        .toColor();
  }
}

class LpBackground extends StatelessWidget {
  final Widget child;
  final bool showStars;
  final bool showImage;

  const LpBackground({
    super.key,
    required this.child,
    this.showStars = true,
    this.showImage = true,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final imagePath =
        showImage ? context.watch<ThemeProvider>().backgroundImage : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: palette.gradient,
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        children: [
          if (imagePath != null)
            Positioned.fill(
              child: Image.file(
                File(imagePath),
                key: ValueKey(imagePath),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          if (imagePath != null)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: palette.isDark
                          ? LpPalette.artworkOverlayDark
                          : LpPalette.artworkOverlayLight,
                      stops: const [0.0, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          if (showStars && imagePath == null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                    painter: _StarPainter(
                  color:
                      palette.isDark ? LpPalette.starDark : LpPalette.starLight,
                )),
              ),
            ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class LpScaffold extends StatelessWidget {
  final Widget child;
  final bool showStars;
  final bool resizeToAvoidBottomInset;

  const LpScaffold({
    super.key,
    required this.child,
    this.showStars = true,
    this.resizeToAvoidBottomInset = true,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Scaffold(
      backgroundColor: palette.gradient.first,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: LpBackground(showStars: showStars, child: child),
    );
  }
}

class _StarPainter extends CustomPainter {
  final Color color;
  _StarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(4);
    final paint = Paint()..color = color;
    for (int i = 0; i < 24; i++) {
      final dx = random.nextDouble() * size.width;
      final dy = random.nextDouble() * size.height * 0.85;
      final radius = random.nextDouble() * 6 + 2;
      paint.color = color.withOpacity(random.nextDouble() * 0.3 + 0.01);
      canvas.drawCircle(Offset(dx, dy), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LpArtworkBackdrop extends StatelessWidget {
  final String path;

  const LpArtworkBackdrop({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        const LpBackground(
          showStars: false,
          showImage: false,
          child: SizedBox.expand(),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                child: Transform.scale(
                  scale: 1.6,
                  child: LpArtwork(
                    path: path,
                    placeholder: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: palette.gradient,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: LpPalette.backdropScrim,
                stops: [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class LpGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final Border? border;

  const LpGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = 6,
    this.onTap,
    this.color,
    this.borderColor,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? palette.glass,
        borderRadius: BorderRadius.circular(radius),
        border: border ??
            Border.all(
              color: borderColor ?? palette.divider,
              width: 0.8,
            ),
      ),
      child: child,
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class LpPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;

  const LpPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              icon: const Icon(Icons.chevron_left, size: 28),
              color: palette.textPrimary,
              onPressed: onBack,
            )
          else
            const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class LpIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  const LpIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.size = 20,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return InkResponse(
      onTap: onPressed,
      radius: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Icon(
          icon,
          size: size,
          color: color ?? palette.textPrimary,
        ),
      ),
    );
  }
}

class LpUnderlineTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  const LpUnderlineTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Row(
      children: List.generate(labels.length, (i) {
        final selected = i == index;
        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(i),
            child: SizedBox(
              height: 40,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 15,
                      color: selected
                          ? palette.textPrimary
                          : palette.textSecondary,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2,
                    width: selected ? 46 : 0,
                    color: palette.accent,
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

class LpSectionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final double iconSize;
  final double? height;

  const LpSectionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.iconSize = 26,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final double verticalPadding =
        (height != null && subtitle != null) ? 9 : 16;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          padding:
              EdgeInsets.fromLTRB(18, verticalPadding, 14, verticalPadding),
          child: Row(
            children: [
              Icon(icon, size: iconSize, color: palette.accent),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LpMenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const LpMenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: palette.accent),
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
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LpSongRow extends StatelessWidget {
  final app.SongModel song;
  final int? index;
  final bool isPlaying;
  final bool isFavorite;
  final bool isMissing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onFavoriteTap;
  final VoidCallback? onMoreTap;
  final bool showChevron;

  // 非空表示列表处于多选状态：左侧收藏位换成勾选标记，右侧「更多」按钮隐藏
  final bool? selected;

  const LpSongRow({
    super.key,
    required this.song,
    required this.onTap,
    this.index,
    this.isPlaying = false,
    this.isFavorite = false,
    this.isMissing = false,
    this.onLongPress,
    this.onFavoriteTap,
    this.onMoreTap,
    this.showChevron = true,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: isPlaying ? palette.glass : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: isPlaying ? palette.accent : Colors.transparent,
                width: 3,
              ),
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Icon(
                    selected!
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected! ? palette.accent : palette.textSecondary,
                  ),
                )
              else if (onFavoriteTap != null)
                InkResponse(
                  onTap: onFavoriteTap,
                  radius: 22,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    child: Icon(
                      isFavorite ? Icons.favorite : Icons.favorite_border,
                      size: 22,
                      color:
                          isFavorite ? palette.favorite : palette.textSecondary,
                    ),
                  ),
                )
              else
                const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          if (index != null)
                            TextSpan(
                              text: '${index!}.',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          TextSpan(
                            text: song.title,
                            style: TextStyle(
                              fontSize: 15,
                              color: isPlaying
                                  ? palette.accent
                                  : (isMissing
                                      ? palette.textSecondary
                                      : palette.textPrimary),
                              fontWeight: isPlaying
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    if (isMissing)
                      Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 11,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '文件不存在',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (onMoreTap != null && selected == null)
                InkResponse(
                  onTap: onMoreTap,
                  radius: 20,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                    child: Icon(
                      Icons.more_horiz,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              else if (showChevron)
                Padding(
                  padding: const EdgeInsets.only(right: 14, left: 6),
                  child: Icon(
                    Icons.expand_more,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class LpCountBar extends StatelessWidget {
  final String text;

  const LpCountBar({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.barFill,
        border: Border(
          top: BorderSide(color: palette.divider, width: 0.6),
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: palette.textSecondary),
      ),
    );
  }
}

class LpAccentButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool expand;
  final double height;

  const LpAccentButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.height = 42,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: palette.accentFill,
          foregroundColor: LpPalette.onAccent,
          padding: expand ? null : const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: LpPalette.onAccent),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: expand ? 15 : 13,
                color: LpPalette.onAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LpEmptyState extends StatelessWidget {
  final String message;
  final String hint;
  final IconData icon;

  const LpEmptyState({
    super.key,
    required this.message,
    required this.hint,
    this.icon = Icons.favorite_border,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: palette.glassStrong,
                borderRadius: BorderRadius.circular(48),
                border: Border.all(color: palette.divider, width: 0.8),
              ),
              child: Icon(icon, size: 40, color: palette.textPrimary),
            ),
            const SizedBox(height: 20),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LpArtwork extends StatefulWidget {
  final String path;
  final double? size;
  final BoxFit fit;
  final Widget? placeholder;

  const LpArtwork({
    super.key,
    required this.path,
    this.size,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  @override
  State<LpArtwork> createState() => _LpArtworkState();
}

class _LpArtworkState extends State<LpArtwork> {
  Uint8List? _bytes;
  String? _pendingPath;

  @override
  void initState() {
    super.initState();
    _load(widget.path);
  }

  @override
  void didUpdateWidget(covariant LpArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _load(widget.path);
    }
  }

  Future<void> _load(String path) async {
    _pendingPath = path;
    final bytes = await MediaMetadataService.loadArtwork(
      path,
      size: (widget.size ?? 320).round(),
    );
    if (!mounted || _pendingPath != path) return;
    setState(() {
      _bytes = (bytes == null || bytes.isEmpty) ? null : bytes;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return widget.placeholder ?? const SizedBox.shrink();
    }

    return Image.memory(
      bytes,
      width: widget.size,
      height: widget.size,
      fit: widget.fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
  }
}

class LpArtworkBox extends StatelessWidget {
  final String path;
  final double size;
  final double radius;
  final IconData fallbackIcon;

  const LpArtworkBox({
    super.key,
    required this.path,
    this.size = 44,
    this.radius = 4,
    this.fallbackIcon = Icons.music_note,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: palette.glassStrong,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: LpArtwork(
        path: path,
        size: size,
        placeholder: Icon(
          fallbackIcon,
          size: size * 0.5,
          color: palette.textSecondary,
        ),
      ),
    );
  }
}

class LpSpectrumBars extends StatefulWidget {
  final bool isPlaying;
  final Color color;
  final int barCount;
  final double height;
  final double? width;

  const LpSpectrumBars({
    super.key,
    required this.isPlaying,
    required this.color,
    this.barCount = 36,
    this.height = 46,
    this.width,
  });

  @override
  State<LpSpectrumBars> createState() => _LpSpectrumBarsState();
}

class _LpSpectrumBarsState extends State<LpSpectrumBars>
    with TickerProviderStateMixin {
  // 超过该时长没有收到频谱数据，认为采集已经失效，回退到占位动画
  static const Duration _staleTimeout = Duration(seconds: 2);

  late final AnimationController _wave;
  late final AnimationController _activity;
  StreamSubscription<List<double>>? _levelSubscription;
  Timer? _staleTimer;
  List<double>? _levels;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _activity = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: widget.isPlaying ? 1 : 0,
    );
    _syncWaveAnimation();
    _activity.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        _wave.stop();
      }
    });

    final spectrum = AudioSpectrumService.instance;
    spectrum.activate();
    _levelSubscription = spectrum.levels.listen(_handleLevels);
  }

  // 有真实数据时柱子由数据驱动，停掉占位动画可以省掉每秒 60 次的重绘；
  // 数据中断（缺少麦克风权限、原生启动失败）时恢复占位动画，界面不会静止
  void _syncWaveAnimation() {
    final usePlaceholder = _levels == null;
    if (widget.isPlaying && usePlaceholder) {
      if (!_wave.isAnimating) _wave.repeat();
    } else if (_wave.isAnimating) {
      _wave.stop();
    }
  }

  void _handleLevels(List<double> levels) {
    if (!mounted) return;
    _staleTimer?.cancel();
    _staleTimer = Timer(_staleTimeout, _handleLevelsStale);
    setState(() => _levels = levels);
    _syncWaveAnimation();
  }

  void _handleLevelsStale() {
    _staleTimer = null;
    if (!mounted || _levels == null) return;
    AppLog.warn('频谱数据中断，回退到占位动画', tag: '频谱');
    setState(() => _levels = null);
    _syncWaveAnimation();
  }

  @override
  void didUpdateWidget(covariant LpSpectrumBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying == widget.isPlaying) return;
    if (widget.isPlaying) {
      _activity.forward();
    } else {
      _activity.reverse();
    }
    _syncWaveAnimation();
  }

  @override
  void dispose() {
    _staleTimer?.cancel();
    _levelSubscription?.cancel();
    AudioSpectrumService.instance.deactivate();
    _wave.dispose();
    _activity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width ?? double.infinity,
      height: widget.height,
      child: AnimatedBuilder(
        animation: Listenable.merge([_wave, _activity]),
        builder: (context, child) => CustomPaint(
          painter: _SpectrumPainter(
            progress: _wave.value,
            activity: _activity.value,
            barCount: widget.barCount,
            color: widget.color,
            levels: _levels,
          ),
        ),
      ),
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  final double progress;
  final double activity;
  final int barCount;
  final Color color;
  final List<double>? levels;

  const _SpectrumPainter({
    required this.progress,
    required this.activity,
    required this.barCount,
    required this.color,
    this.levels,
  });

  double _levelAt(int index) {
    final source = levels;
    if (source == null || source.isEmpty) return 0;
    if (source.length == barCount) return source[index];
    if (source.length == 1) return source.first;
    final position =
        barCount <= 1 ? 0.0 : index / (barCount - 1) * (source.length - 1);
    final lower = position.floor();
    final upper = math.min(lower + 1, source.length - 1);
    final fraction = position - lower;
    return source[lower] * (1 - fraction) + source[upper] * fraction;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) return;

    final gap = size.width / (barCount * 3.2);
    final barWidth = (size.width - gap * (barCount - 1)) / barCount;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(LpPalette.onAccent, color, 0.42)!,
          color,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final hasRealData = levels != null && levels!.isNotEmpty;
    final minBarHeight = math.min(barWidth, 2.0);

    for (int i = 0; i < barCount; i++) {
      final double value;
      if (hasRealData) {
        value = (0.02 + 0.98 * _levelAt(i).clamp(0.0, 1.0)) * activity;
      } else {
        final t = barCount == 1 ? 0.5 : i / (barCount - 1);
        final centerFactor = 1 - (2 * t - 1).abs();
        final phase = i * 1.35;
        final wave = math.sin(progress * math.pi * 2 + phase) * 0.5 +
            math.sin(progress * math.pi * 4.6 + phase * 1.7) * 0.3 +
            math.sin(progress * math.pi * 7.2 + phase * 0.6) * 0.2;
        final level = 0.5 + 0.5 * wave;
        final amp = 0.22 + 0.78 * centerFactor;
        value = (0.02 + 0.98 * amp * level) * activity;
      }

      final barHeight = math.max(minBarHeight, size.height * value);
      final dx = i * (barWidth + gap);
      canvas.drawRect(
        Rect.fromLTWH(dx, size.height - barHeight, barWidth, barHeight),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activity != activity ||
        oldDelegate.barCount != barCount ||
        oldDelegate.color != color ||
        oldDelegate.levels != levels;
  }
}

class LpVideoThumbnail extends StatefulWidget {
  final String path;
  final double width;
  final double height;
  final double radius;
  final bool active;

  const LpVideoThumbnail({
    super.key,
    required this.path,
    this.width = 62,
    this.height = 42,
    this.radius = 6,
    this.active = false,
  });

  @override
  State<LpVideoThumbnail> createState() => _LpVideoThumbnailState();
}

class _LpVideoThumbnailState extends State<LpVideoThumbnail> {
  Uint8List? _bytes;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _bytes = VideoThumbnailService.cached(widget.path);
    _done = _bytes != null;
    if (!_done) _load();
  }

  @override
  void didUpdateWidget(covariant LpVideoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _bytes = VideoThumbnailService.cached(widget.path);
      _done = _bytes != null;
      if (!_done) _load();
    }
  }

  Future<void> _load() async {
    final path = widget.path;
    final bytes = await VideoThumbnailService.load(path);
    if (!mounted || path != widget.path) return;
    setState(() {
      _bytes = bytes;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final borderWidth = widget.active ? 1.2 : 0.8;
    final innerRadius = (widget.radius - borderWidth).clamp(0.0, widget.radius);

    final content = _bytes == null
        ? Icon(
            Icons.movie_outlined,
            size: widget.height * 0.5,
            color: palette.accent,
          )
        : Image.memory(
            _bytes!,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) => Icon(
              Icons.movie_outlined,
              size: widget.height * 0.5,
              color: palette.accent,
            ),
          );

    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.active
            ? Theme.of(context).colorScheme.primaryContainer
            : palette.glassStrong,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: widget.active ? palette.accent : palette.divider,
          width: borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

class LpVideoRow extends StatelessWidget {
  final VideoModel video;
  final int? index;
  final VoidCallback onTap;
  final VoidCallback? onMoreTap;
  final bool showChevron;
  final bool isActive;
  final bool isMissing;

  const LpVideoRow({
    super.key,
    required this.video,
    required this.onTap,
    this.index,
    this.onMoreTap,
    this.showChevron = true,
    this.isActive = false,
    this.isMissing = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final meta = [
      if (isMissing) '文件不存在',
      if (video.duration > 0) video.durationFormatted,
      video.sizeFormatted,
      if (video.resolutionFormatted.isNotEmpty) video.resolutionFormatted,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 88,
          decoration: BoxDecoration(
            color: isActive ? palette.glass : Colors.transparent,
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          padding: const EdgeInsets.only(left: 14, right: 4),
          child: Row(
            children: [
              LpVideoThumbnail(
                path: video.path,
                width: 104,
                height: 66,
                active: isActive,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          if (index != null)
                            TextSpan(
                              text: '$index. ',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          TextSpan(
                            text: video.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isActive
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isActive
                                  ? palette.accent
                                  : (isMissing
                                      ? palette.textSecondary
                                      : palette.textPrimary),
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onMoreTap != null)
                InkResponse(
                  onTap: onMoreTap,
                  radius: 20,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                    child: Icon(
                      Icons.more_horiz,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              else if (showChevron)
                Padding(
                  padding: const EdgeInsets.only(right: 14, left: 6),
                  child: Icon(
                    Icons.expand_more,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class LpPathTile extends StatelessWidget {
  final String path;
  final bool exclude;
  final VoidCallback onDelete;

  const LpPathTile({
    super.key,
    required this.path,
    required this.exclude,
    required this.onDelete,
  });

  String get _folderName {
    final parts = path.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: palette.glassStrong,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.divider, width: 0.8),
            ),
            child: Icon(
              exclude ? Icons.folder_off : Icons.folder,
              size: 22,
              color: palette.accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _folderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline,
              size: 20,
              color: palette.textSecondary,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class LpScanProgressDialog extends StatelessWidget {
  final String title;
  final String message;

  const LpScanProgressDialog({
    super.key,
    this.title = '正在扫描',
    this.message = '正在查找本地文件，扫描完成前请勿退出',
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.divider, width: 0.8),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: palette.accent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LpScanResultDialog extends StatelessWidget {
  final String title;
  final String message;
  final String buttonLabel;

  const LpScanResultDialog({
    super.key,
    required this.message,
    this.title = '扫描完成',
    this.buttonLabel = '完成',
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Dialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.divider, width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: palette.accent.withOpacity(0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.accent.withOpacity(0.45),
                  width: 0.8,
                ),
              ),
              child: Icon(Icons.check, size: 24, color: palette.accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: buttonLabel,
              expand: false,
              height: 36,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
