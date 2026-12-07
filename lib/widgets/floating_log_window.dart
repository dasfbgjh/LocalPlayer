import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_log_service.dart';
import 'lp_style.dart';

/// 悬浮日志窗的固定配色：无论明暗主题，始终是「黑色半透明底 + 浅色文字」。
/// 日志属于调试工具，固定配色可以保证在任何页面背景上都清晰可读；
/// 只有强调色保留当前主题色相，并按亮度提亮以保证在深色底上的对比度
class _LogStyle {
  const _LogStyle._();

  /// 背景：85% 不透明度的纯黑，既保证文字可读，又能透出下方页面
  static const Color fill = Color(0xA0000000);
  static const Color border = Color(0x33FFFFFF);
  static const Color divider = Color(0x1FFFFFFF);
  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textSecondary = Color(0xB3FFFFFF);
  static const Color textDisabled = Color(0x40FFFFFF);
  static const Color danger = Color(0xFFFF6B6B);
  static const Color warning = Color(0xFFFFB86B);

  /// 主题强调色在浅色主题下偏暗，直接用于黑底会看不清，
  /// 这里把亮度抬到 0.68 以上，色相与饱和度保持不变
  static Color accent(LpPalette palette) {
    final hsl = HSLColor.fromColor(palette.accent);
    return hsl
        .withLightness(math.max(hsl.lightness, 0.68))
        .withSaturation(math.max(hsl.saturation, 0.5))
        .toColor();
  }
}

/// 全局悬浮日志窗：挂在 MaterialApp.builder 之上，覆盖所有页面，
/// 支持拖动、缩放、收起为小胶囊、暂停记录与复制，用于真机排查问题。
/// 注意：该组件位于 Navigator/Overlay 之上，因此不能使用 Tooltip、
/// TextField、SelectableText 等依赖 Overlay 的组件
class FloatingLogWindow extends StatefulWidget {
  const FloatingLogWindow({super.key});

  @override
  State<FloatingLogWindow> createState() => _FloatingLogWindowState();
}

class _FloatingLogWindowState extends State<FloatingLogWindow> {
  static const double _maxPanelWidth = 420;
  static const double _minPanelWidth = 220;
  static const double _minPanelHeight = 150;
  static const double _edgeGap = 8;
  static const Size _pillSize = Size(104, 34);

  final ScrollController _scroll = ScrollController();

  // 位置与尺寸为空时使用「右下角默认值」，用户拖动后记住自定义值
  Offset? _position;
  Size? _size;
  bool _expanded = true;
  bool _stickToBottom = true;
  String? _notice;
  Timer? _noticeTimer;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = AppLogService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.visible) return const SizedBox.shrink();
        final palette = LpPalette.of(context);
        return _expanded
            ? _buildPanel(palette, service)
            : _buildPill(palette, service);
      },
    );
  }

  Widget _buildPanel(LpPalette palette, AppLogService service) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final size = _size ?? _defaultSize(screen);
    final position = _clampPosition(
      _position ?? _defaultPosition(screen, media.padding, size),
      size,
      screen,
      media.padding,
    );

    final entries = service.entries;
    _followTail(entries.length);

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _LogStyle.fill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _LogStyle.border, width: 0.8),
                  ),
                  child: Column(
                    children: [
                      _buildHeader(palette, service, entries, position, size,
                          screen, media.padding),
                      Expanded(child: _buildList(entries)),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child:
                    _buildResizeHandle(position, size, screen, media.padding),
              ),
              if (!_stickToBottom && entries.isNotEmpty)
                Positioned(
                  right: 8,
                  bottom: 26,
                  child: _LogAction(
                    icon: Icons.south,
                    label: '回到最新',
                    color: _LogStyle.accent(palette),
                    onTap: _scrollToBottom,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    LpPalette palette,
    AppLogService service,
    List<AppLogEntry> entries,
    Offset position,
    Size size,
    Size screen,
    EdgeInsets padding,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // 从按下那一刻起就跟随手指，避免丢掉手势识别前的滑动距离
      dragStartBehavior: DragStartBehavior.down,
      onPanUpdate: (details) {
        // 必须基于「当前实际位置」累加：一帧内可能收到多个指针事件，
        // 若用 build 时的 position 快照累加，后面的 delta 会覆盖前面的，
        // 表现为拖了很远却只挪动一点点
        final base = _position ?? position;
        setState(() {
          _position =
              _clampPosition(base + details.delta, size, screen, padding);
        });
      },
      child: Container(
        height: 36,
        padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _LogStyle.divider, width: 0.6),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.terminal, size: 15, color: _LogStyle.accent(palette)),
            const SizedBox(width: 6),
            const Text(
              '日志',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _LogStyle.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _notice ?? '${entries.length} 条',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: _LogStyle.textSecondary,
                ),
              ),
            ),
            _LogAction(
              icon: service.paused ? Icons.play_arrow : Icons.pause,
              label: service.paused ? '继续记录' : '暂停记录',
              color: service.paused
                  ? _LogStyle.accent(palette)
                  : _LogStyle.textPrimary,
              onTap: () => service.setPaused(!service.paused),
            ),
            _LogAction(
              icon: Icons.delete_outline,
              label: '清空日志',
              onTap: entries.isEmpty ? null : service.clear,
            ),
            _LogAction(
              icon: Icons.copy_all,
              label: '复制日志',
              onTap: entries.isEmpty ? null : () => _copy(entries),
            ),
            _LogAction(
              icon: Icons.unfold_less,
              label: '收起',
              onTap: () => setState(() => _expanded = false),
            ),
            _LogAction(
              icon: Icons.close,
              label: '关闭',
              onTap: () => service.setVisible(false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<AppLogEntry> entries) {
    if (entries.isEmpty) {
      return const Center(
        child: Text(
          '暂无日志',
          style: TextStyle(fontSize: 11, color: _LogStyle.textSecondary),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
      itemCount: entries.length,
      itemBuilder: (context, index) => _buildEntry(entries[index]),
    );
  }

  Widget _buildEntry(AppLogEntry entry) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatTime(entry.time),
            style: const TextStyle(
              fontSize: 9.5,
              fontFamily: 'monospace',
              color: _LogStyle.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              entry.message,
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.35,
                fontFamily: 'monospace',
                color: _levelColor(entry.level),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPill(LpPalette palette, AppLogService service) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final position = _clampPosition(
      _position ??
          _defaultPosition(screen, media.padding, const Size(360, 320)),
      _pillSize,
      screen,
      media.padding,
    );

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onTap: () => setState(() => _expanded = true),
          dragStartBehavior: DragStartBehavior.down,
          onPanUpdate: (details) {
            final base = _position ?? position;
            setState(() {
              _position = _clampPosition(
                base + details.delta,
                _pillSize,
                screen,
                media.padding,
              );
            });
          },
          child: Container(
            width: _pillSize.width,
            height: _pillSize.height,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _LogStyle.fill,
              borderRadius: BorderRadius.circular(_pillSize.height / 2),
              border: Border.all(color: _LogStyle.border, width: 0.8),
            ),
            child: Row(
              children: [
                Icon(Icons.terminal,
                    size: 14, color: _LogStyle.accent(palette)),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    '日志',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 11.5, color: _LogStyle.textPrimary),
                  ),
                ),
                Text(
                  '${service.entries.length}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: _LogStyle.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResizeHandle(
    Offset position,
    Size size,
    Size screen,
    EdgeInsets padding,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onPanUpdate: (details) {
        // 与拖动同理：尺寸也要基于当前值累加，不能用 build 时的快照
        final base = _size ?? size;
        setState(() {
          final maxWidth =
              math.max(_minPanelWidth, screen.width - position.dx - _edgeGap);
          final maxHeight = math.max(
            _minPanelHeight,
            screen.height - position.dy - padding.bottom - _edgeGap,
          );
          _size = Size(
            (base.width + details.delta.dx).clamp(_minPanelWidth, maxWidth),
            (base.height + details.delta.dy).clamp(_minPanelHeight, maxHeight),
          );
        });
      },
      child: const SizedBox(
        width: 24,
        height: 24,
        child: Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: EdgeInsets.all(5),
            child: Icon(Icons.open_in_full,
                size: 11, color: _LogStyle.textSecondary),
          ),
        ),
      ),
    );
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final atBottom = position.pixels >= position.maxScrollExtent - 8;
    if (atBottom != _stickToBottom) {
      setState(() => _stickToBottom = atBottom);
    }
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    setState(() => _stickToBottom = true);
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  /// 停留在底部时新日志自动跟随滚动；用户往上翻看时不打扰
  void _followTail(int count) {
    final changed = count != _lastCount;
    _lastCount = count;
    if (!changed || !_stickToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _copy(List<AppLogEntry> entries) async {
    final text = entries
        .map((entry) => '${_formatTime(entry.time)} ${entry.message}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    _showNotice('已复制 ${entries.length} 条');
  }

  void _showNotice(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _notice = null);
    });
  }

  Size _defaultSize(Size screen) {
    return Size(
      math.min(screen.width - 24, _maxPanelWidth),
      math.min(320, screen.height * 0.45),
    );
  }

  Offset _defaultPosition(Size screen, EdgeInsets padding, Size size) {
    return Offset(
      screen.width - size.width - 12,
      screen.height - size.height - padding.bottom - 20,
    );
  }

  /// 始终把窗口限制在可视区域内，避免拖动/旋转屏幕后跑到屏幕外
  Offset _clampPosition(
      Offset value, Size size, Size screen, EdgeInsets padding) {
    final maxX = math.max(0.0, screen.width - size.width);
    final minY = padding.top + 4;
    final maxY =
        math.max(minY, screen.height - size.height - padding.bottom - 4);
    return Offset(
      value.dx.clamp(0.0, maxX),
      value.dy.clamp(minY, maxY),
    );
  }

  Color _levelColor(AppLogLevel level) {
    switch (level) {
      case AppLogLevel.error:
        return _LogStyle.danger;
      case AppLogLevel.warn:
        return _LogStyle.warning;
      case AppLogLevel.info:
        return _LogStyle.textPrimary;
      case AppLogLevel.debug:
        return _LogStyle.textSecondary;
    }
  }

  String _formatTime(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    String three(int value) => value.toString().padLeft(3, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.${three(time.millisecond)}';
  }
}

class _LogAction extends StatelessWidget {
  const _LogAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final effectiveColor =
        color ?? (enabled ? _LogStyle.textPrimary : _LogStyle.textDisabled);

    return Semantics(
      label: label,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 16, color: effectiveColor),
        ),
      ),
    );
  }
}
