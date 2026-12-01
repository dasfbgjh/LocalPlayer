import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/lyric_model.dart';
import '../providers/lyric_settings_provider.dart';
import 'lp_style.dart';

class LyricView extends StatefulWidget {
  final LyricModel lyric;
  final Duration position;
  final bool isPlaying;
  final bool onArtwork;
  final ValueChanged<LyricLine>? onLineTap;

  const LyricView({
    super.key,
    required this.lyric,
    required this.position,
    required this.isPlaying,
    this.onArtwork = false,
    this.onLineTap,
  });

  @override
  State<LyricView> createState() => _LyricViewState();
}

class _LyricViewState extends State<LyricView> {
  final ScrollController _scrollController = ScrollController();
  int _lastIndex = -1;

  @override
  void didUpdateWidget(LyricView oldWidget) {
    super.didUpdateWidget(oldWidget);

    final newIndex = widget.lyric.getCurrentLineIndex(widget.position);
    if (newIndex != _lastIndex && newIndex >= 0) {
      _lastIndex = newIndex;
      _scrollToCurrentLine(newIndex);
    }
  }

  double get _itemHeight {
    final fontSize = context.read<LyricSettingsProvider>().fontSize;
    return fontSize * 1.4 + 24;
  }

  void _scrollToCurrentLine(int index) {
    if (!_scrollController.hasClients) return;

    final targetOffset = index * _itemHeight - 100;
    _scrollController.animateTo(
      targetOffset.clamp(0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final settings = context.watch<LyricSettingsProvider>();
    final fontSize = settings.fontSize;
    final currentColor = settings.currentColor ?? palette.accent;
    final baseColor = settings.otherColor ??
        (widget.onArtwork ? LpPalette.onMedia : palette.textPrimary);
    final currentIndex = widget.lyric.getCurrentLineIndex(widget.position);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 100),
      itemCount: widget.lyric.lines.length,
      itemBuilder: (context, index) {
        final line = widget.lyric.lines[index];
        final isCurrent = index == currentIndex;
        final isPast = index < currentIndex;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap:
              widget.onLineTap == null ? null : () => widget.onLineTap!(line),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
            child: Text(
              line.text.isEmpty ? '♪♪♪' : line.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isCurrent ? fontSize + 4 : fontSize,
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                color: isCurrent
                    ? currentColor
                    : baseColor.withOpacity(widget.onArtwork
                        ? (isPast ? 0.4 : 0.82)
                        : (isPast ? 0.55 : 0.88)),
              ),
            ),
          ),
        );
      },
    );
  }
}
