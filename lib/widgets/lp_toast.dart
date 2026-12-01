import 'dart:async';

import 'package:flutter/material.dart';

import 'lp_style.dart';

class LpToast {
  LpToast._();

  static OverlayEntry? _current;
  static int _token = 0;

  static void show(BuildContext context, String message) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final palette = LpPalette.of(context);
    _removeCurrent();

    final token = ++_token;
    final entry = OverlayEntry(
      builder: (context) => _LpToastView(
        message: message,
        background: palette.sheet.withOpacity(palette.isDark ? 0.94 : 0.96),
        foreground: palette.textPrimary,
        border: palette.divider,
        shadow: palette.shadow,
        onDone: () {
          if (token == _token) _removeCurrent();
        },
      ),
    );

    _current = entry;
    overlay.insert(entry);
  }

  static void _removeCurrent() {
    final entry = _current;
    _current = null;
    entry?.remove();
  }
}

class _LpToastView extends StatefulWidget {
  const _LpToastView({
    required this.message,
    required this.background,
    required this.foreground,
    required this.border,
    required this.shadow,
    required this.onDone,
  });

  final String message;
  final Color background;
  final Color foreground;
  final Color border;
  final Color shadow;
  final VoidCallback onDone;

  @override
  State<_LpToastView> createState() => _LpToastViewState();
}

class _LpToastViewState extends State<_LpToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.92,
    end: 1,
  ).animate(_fade);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(const Duration(milliseconds: 1500), () async {
      if (!mounted) return;
      await _controller.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 96),
              child: FadeTransition(
                opacity: _fade,
                child: ScaleTransition(
                  scale: _scale,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 280),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: widget.background,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: widget.border),
                        boxShadow: [
                          BoxShadow(
                            color: widget.shadow,
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Text(
                        widget.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: widget.foreground,
                          fontSize: 14,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
