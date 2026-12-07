import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../models/live_channel.dart';
import '../../services/app_logger.dart';
import '../../services/live_player_service.dart';
import '../../services/player_layout_service.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';

// 频道分类详情：上方 WebView 播放 + Flutter 播放控制层，下方频道列表
class LiveChannelScreen extends StatefulWidget {
  const LiveChannelScreen({super.key, required this.category});

  final LiveCategory category;

  @override
  State<LiveChannelScreen> createState() => _LiveChannelScreenState();
}

class _LiveChannelScreenState extends State<LiveChannelScreen> {
  // 直播站点多为桌面端页面，使用 PC 端 UA 以获得完整可播放的页面
  static const String _pcUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

  // 频道 JSON 中 ua 为 mobile 时改用移动端标识
  static const String _mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static const double _headerHeight = 56;
  static const double _countBarHeight = 34;

  // 频道列表至少保留的高度，避免拖动时把列表压没
  static const double _minListHeight = 120;
  static const Duration _controlsTimeout = Duration(seconds: 4);

  // 音量偏好与手势下发节流
  static const String _volumePrefsKey = 'live_volume';
  static const Duration _volumePushInterval = Duration(milliseconds: 80);

  // 注入脚本不可用时的兜底：直接操作页面 video 元素
  static const String _fallbackStateScript = '(() => {'
      "var v = document.querySelector('video');"
      'if (!v) return {found: false};'
      'return {'
      'found: true,'
      'paused: !!v.paused,'
      'currentTime: v.currentTime || 0,'
      'duration: isFinite(v.duration) ? v.duration : 0'
      '};'
      '})()';

  static const String _fallbackToggleScript = '(() => {'
      "var v = document.querySelector('video');"
      "if (!v) return 'none';"
      'if (v.paused) { v.play(); return "playing"; }'
      'v.pause(); return "paused";'
      '})()';

  late final WebViewController _controller;

  Timer? _hideTimer;
  Timer? _fallbackTimer;
  Timer? _volumeTimer;

  int _currentIndex = -1;
  bool _loading = false;
  String? _error;

  bool _fullscreen = false;
  bool _controlsVisible = true;
  bool _webInteraction = false;

  // 由 inject.js 推送的播放状态
  bool _hasHostState = false;
  bool _playing = false;
  double? _duration;
  double _position = 0;

  // 由 inject.js 推送的选集列表
  List<_EpisodeItem> _episodes = const [];

  // 拖动进度条时使用临时值，松手后才提交跳转
  bool _seeking = false;
  double _seekValue = 0;
  // 水平滑动调节进度：起始位置与累计位移
  double _seekBase = 0;
  double _seekAccumulated = 0;

  // 拖动标题栏调整后的播放器高度，0 表示使用默认 16:9
  double _playerHeight = 0;
  // 上次保存的播放器高度占最大可用高度的比例，0 表示尚未读取或用户未调整
  double _heightRatio = 0;
  bool _resizing = false;

  // 页面音量（0.0 ~ 1.0），由播放区右侧上下滑动调节并记忆
  double _volume = 1.0;
  bool _volumeTouched = false;
  bool _volumeGestureActive = false;
  bool _showVolumeIndicator = false;
  double? _volumePending;

  bool get _seekable => _duration != null && _duration! > 0;

  double get _displayPosition {
    if (!_seekable) return 0;
    final value = _seeking ? _seekValue : _position;
    return value.clamp(0.0, _duration!);
  }

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(LpPalette.mediaBackground)
      ..setUserAgent(_pcUserAgent)
      ..addJavaScriptChannel(
        LivePlayerService.hostChannel,
        onMessageReceived: _onHostMessage,
      )
      ..setOnConsoleMessage(_onConsoleMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigationRequest,
          onPageStarted: (_) => _setLoading(true),
          onPageFinished: (_) {
            _setLoading(false);
            _injectHostBridge();
            _showControls();
          },
          onWebResourceError: _onWebResourceError,
        ),
      );

    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }

    // 注入脚本未生效时用轮询兜底，生效后自动停止
    _fallbackTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pollFallbackState(),
    );

    _loadVolume();
    _loadPlayerHeight();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _fallbackTimer?.cancel();
    _volumeTimer?.cancel();
    _restoreSystemUi();
    super.dispose();
  }

  void _restoreSystemUi() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
  }

  String _jsString(Object? value) {
    if (value == null) return '';
    final text = value.toString();
    if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
      return text.substring(1, text.length - 1);
    }
    return text;
  }

  void _setLoading(bool value) {
    if (!mounted) return;
    setState(() {
      _loading = value;
      if (value) _error = null;
    });
  }

  // 只放行 http/https，避免页面唤起 App 的协议（intent:// 等）触发 -10 错误
  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    final scheme = uri?.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https' || scheme == 'about') {
      return NavigationDecision.navigate;
    }
    return NavigationDecision.prevent;
  }

  // 页面内 console 输出（含未捕获异常）经 WebView 回调转发到宿主日志，
  // 按 console 级别映射到对应的 AppLog 方法，便于在悬浮窗中区分严重程度
  void _onConsoleMessage(JavaScriptConsoleMessage message) {
    switch (message.level) {
      case JavaScriptLogLevel.error:
        AppLog.error(message.message, tag: '直播');
      case JavaScriptLogLevel.warning:
        AppLog.warn(message.message, tag: '直播');
      case JavaScriptLogLevel.debug:
        AppLog.debug(message.message, tag: '直播');
      case JavaScriptLogLevel.info:
      case JavaScriptLogLevel.log:
        AppLog.info(message.message, tag: '直播');
    }
  }

  void _onWebResourceError(WebResourceError error) {
    if (!mounted) return;
    if (error.isForMainFrame == false) return;
    // -10 ERROR_UNSUPPORTED_SCHEME：页面试图跳转 App 协议，不影响已加载的内容
    if (error.errorCode == -10) return;

    setState(() {
      _loading = false;
      _error = '页面加载失败（${error.errorCode} ${error.description}）';
    });
  }

  // 页面就绪后注入原项目脚本，之后播放状态与命令都经由该脚本
  Future<void> _injectHostBridge() async {
    if (_currentIndex < 0) return;

    try {
      final bridge = await LivePlayerService.buildHostBridge();
      if (!mounted) return;
      await _controller.runJavaScript(bridge);
      // 新页面音量回到默认值，用户调过音量时在注入后重新下发
      if (_volumeTouched) await _applyVolume(_volume);
    } catch (_) {
      // 注入失败时保留轮询兜底
    }
  }

  // 优先走 tvCommand 以保证取消静音，脚本不可用时直接写 video.volume
  Future<void> _applyVolume(double value) async {
    try {
      await _controller.runJavaScript(
        '(() => {'
        "var v = document.querySelector('video');"
        'if (v) v.volume = $value;'
        "if (typeof window.tvCommand === 'function')"
        "window.tvCommand('volume', $value);"
        '})()',
      );
    } catch (_) {
      // 页面暂不可控时忽略，下次调节会重新下发
    }
  }

  // 拖动过程按固定间隔下发，避免每帧都跨进程调用 JS
  void _pushVolume(double value) {
    _volumePending = value;
    _volumeTimer ??= Timer(_volumePushInterval, () {
      _volumeTimer = null;
      final pending = _volumePending;
      _volumePending = null;
      if (pending != null) _applyVolume(pending);
    });
  }

  Future<void> _loadVolume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_volumePrefsKey);
      if (saved == null || !mounted) return;
      setState(() {
        _volume = saved.clamp(0.0, 1.0).toDouble();
        _volumeTouched = true;
      });
      // 读取晚于页面就绪时补一次下发
      if (_currentIndex >= 0) await _applyVolume(_volume);
    } catch (_) {
      // 读取失败时沿用默认音量
    }
  }

  Future<void> _saveVolume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_volumePrefsKey, _volume);
    } catch (_) {
      // 写入失败不影响当前播放
    }
  }

  void _onHostMessage(JavaScriptMessage message) {
    if (!mounted || _currentIndex < 0) return;

    try {
      final payload = json.decode(message.message);
      if (payload is! Map<String, dynamic>) return;

      if (payload['type'] == 'episodes') {
        _updateEpisodes(payload['data']);
        return;
      }
      if (payload['type'] != 'videoInfo') return;

      final info = payload['data'];
      if (info is! Map<String, dynamic>) return;

      final paused = info['paused'] == true;
      final duration = info['duration'];
      final currentTime = info['currentTime'];

      final nextDuration =
          duration is num && duration.isFinite ? duration.toDouble() : null;
      final nextPosition = currentTime is num && currentTime.isFinite
          ? currentTime.toDouble()
          : 0.0;

      if (_hasHostState &&
          _playing == !paused &&
          _duration == nextDuration &&
          _position == nextPosition) {
        return;
      }

      setState(() {
        _hasHostState = true;
        _playing = !paused;
        _duration = nextDuration;
        _position = nextPosition;
      });
    } catch (_) {
      // 忽略格式异常的状态推送
    }
  }

  void _updateEpisodes(Object? data) {
    if (data is! List) return;

    final items = <_EpisodeItem>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final id = raw['id'];
      final title = raw['title'];
      if (id is! String || id.isEmpty) continue;
      items.add(
        _EpisodeItem(
          id: id,
          title: title is String && title.isNotEmpty ? title : id,
          active: raw['active'] == true,
        ),
      );
    }

    final same = items.length == _episodes.length &&
        List.generate(
          items.length,
          (i) =>
              items[i].id == _episodes[i].id &&
              items[i].title == _episodes[i].title &&
              items[i].active == _episodes[i].active,
        ).every((e) => e);
    if (same) return;

    setState(() => _episodes = items);
  }

  Future<void> _pollFallbackState() async {
    if (!mounted || _currentIndex < 0 || _hasHostState || _loading) return;

    try {
      final raw = await _controller.runJavaScriptReturningResult(
        _fallbackStateScript,
      );
      if (!mounted) return;

      final info = json.decode(_jsString(raw));
      if (info is! Map || info['found'] != true) return;

      final paused = info['paused'] == true;
      final duration = info['duration'];
      final currentTime = info['currentTime'];

      final nextDuration =
          duration is num && duration > 0 ? duration.toDouble() : null;
      final nextPosition = currentTime is num ? currentTime.toDouble() : 0.0;

      if (_playing == !paused &&
          _duration == nextDuration &&
          _position == nextPosition) {
        return;
      }

      setState(() {
        _playing = !paused;
        _duration = nextDuration;
        _position = nextPosition;
      });
    } catch (_) {
      // 页面尚未就绪或已切走，忽略本轮同步
    }
  }

  void _showControls() {
    _hideTimer?.cancel();
    if (!mounted) return;
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    if (_webInteraction || _currentIndex < 0) return;
    _hideTimer = Timer(_controlsTimeout, () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    if (_webInteraction) return;
    _hideTimer?.cancel();
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _showControls();
  }

  Future<void> _openChannel(int index, {bool fullscreen = false}) async {
    final channel = widget.category.channels[index];

    _hideTimer?.cancel();
    setState(() {
      _currentIndex = index;
      _loading = true;
      _error = null;
      _hasHostState = false;
      _playing = false;
      _duration = null;
      _position = 0;
      _episodes = const [];
      _seeking = false;
      _seekValue = 0;
      _webInteraction = false;
      _controlsVisible = true;
      if (fullscreen) _fullscreen = true;
    });

    if (fullscreen) await _applyFullscreenSystemUi();

    await _controller.setUserAgent(
      channel.useMobileUserAgent ? _mobileUserAgent : _pcUserAgent,
    );

    try {
      if (channel.isHls) {
        final page = await LivePlayerService.buildHlsPage(channel.url);
        if (!mounted) return;
        await _controller.loadHtmlString(
          page,
          baseUrl: LivePlayerService.originOf(channel.url),
        );
      } else if (channel.isMp4) {
        final page = await LivePlayerService.buildVideoPage(channel.url);
        if (!mounted) return;
        await _controller.loadHtmlString(
          page,
          baseUrl: LivePlayerService.originOf(channel.url),
        );
      } else {
        await _controller.loadRequest(Uri.parse(channel.url));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '频道打开失败';
      });
    }
  }

  Future<void> _togglePlay() async {
    final next = !_playing;

    try {
      final raw = await _controller.runJavaScriptReturningResult(
        "(typeof window.tvCommand === 'function') ? 'yes' : 'no'",
      );
      if (!mounted) return;

      if (_jsString(raw) == 'yes') {
        await _controller.runJavaScript(
          "window.tvCommand('${next ? 'play' : 'pause'}')",
        );
        if (!mounted) return;
        setState(() => _playing = next);
      } else {
        final result = await _controller.runJavaScriptReturningResult(
          _fallbackToggleScript,
        );
        if (!mounted) return;

        final state = _jsString(result);
        if (state == 'none') {
          LpToast.show(context, '该频道需在网页内操作，可开启网页交互');
          return;
        }
        setState(() => _playing = state == 'playing');
      }

      _showControls();
    } catch (_) {
      if (!mounted) return;
      LpToast.show(context, '播放控制暂时不可用');
    }
  }

  void _onSeekStart(double value) {
    _hideTimer?.cancel();
    setState(() {
      _seeking = true;
      _seekValue = value;
    });
  }

  // 水平滑动调节进度：按下时记录基准位置，位移换算成秒
  void _onSeekDragStart() {
    if (!_seekable) return;
    _hideTimer?.cancel();
    setState(() {
      _seeking = true;
      _seekBase = _position;
      _seekAccumulated = 0;
      _seekValue = _position;
      // 让进度条可见，拖动过程有实时反馈
      _controlsVisible = true;
    });
  }

  void _onSeekDragUpdate(double deltaX, double width) {
    if (!_seeking || width <= 0) return;
    final total = _duration;
    if (total == null || total <= 0) return;

    _seekAccumulated += deltaX;
    final target =
        (_seekBase + _seekAccumulated / width * total).clamp(0.0, total);
    setState(() => _seekValue = target);
  }

  void _onSeekDragEnd() {
    if (!_seeking) return;
    _onSeekEnd(_seekValue);
  }

  void _cancelSeekDrag() {
    if (!_seeking) return;
    setState(() => _seeking = false);
    _showControls();
  }

  // 右侧上下滑动调节音量：向上增大、向下减小，左侧不响应
  void _onVolumeDragStart(double dx, double width) {
    _volumeGestureActive = dx >= width / 2;
    if (!_volumeGestureActive) return;
    _hideTimer?.cancel();
    setState(() => _showVolumeIndicator = true);
  }

  void _onVolumeDragUpdate(double deltaY, double height) {
    if (!_volumeGestureActive || height <= 0) return;

    final next = (_volume - deltaY / height).clamp(0.0, 1.0);
    if ((next - _volume).abs() < 0.001) return;

    setState(() {
      _volume = next;
      _volumeTouched = true;
    });
    _pushVolume(next);
  }

  void _onVolumeDragEnd() {
    if (!_volumeGestureActive) return;

    _volumeGestureActive = false;
    _volumeTimer?.cancel();
    _volumeTimer = null;
    _volumePending = null;
    _applyVolume(_volume);
    _saveVolume();
    setState(() => _showVolumeIndicator = false);
    _showControls();
  }

  void _onSeekChanged(double value) {
    setState(() => _seekValue = value);
  }

  Future<void> _onSeekEnd(double value) async {
    setState(() {
      _seeking = false;
      _position = value;
    });

    try {
      final raw = await _controller.runJavaScriptReturningResult(
        "(typeof window.tvCommand === 'function') ? 'yes' : 'no'",
      );
      if (!mounted) return;

      if (_jsString(raw) == 'yes') {
        await _controller.runJavaScript('window.tvCommand(\'seek\', $value)');
      } else {
        await _controller.runJavaScript(
          "(() => { var v = document.querySelector('video');"
          'if (v) v.currentTime = $value; })()',
        );
      }
    } catch (_) {
      if (!mounted) return;
      LpToast.show(context, '进度跳转失败');
    }

    _showControls();
  }

  Future<void> _selectEpisode(String id) async {
    try {
      final raw = await _controller.runJavaScriptReturningResult(
        "(typeof window.tvCommand === 'function') ? 'yes' : 'no'",
      );
      if (!mounted) return;

      if (_jsString(raw) != 'yes') {
        LpToast.show(context, '该频道暂不支持选集切换');
        return;
      }

      await _controller.runJavaScript(
        'window.tvCommand(\'clickElement\', ${jsonEncode(id)})',
      );
    } catch (_) {
      if (!mounted) return;
      LpToast.show(context, '选集切换失败');
    }
  }

  Future<void> _openEpisodeSheet() async {
    if (_episodes.isEmpty) {
      LpToast.show(context, '当前频道没有可切换的选集');
      return;
    }

    _hideTimer?.cancel();
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _buildEpisodeSheet(context),
    );
    if (!mounted) return;

    if (selected != null) {
      await _selectEpisode(selected);
    }
    _showControls();
  }

  Widget _buildEpisodeSheet(BuildContext context) {
    final palette = LpPalette.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.55;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '选集',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '共 ${_episodes.length} 集',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    iconSize: 18,
                    color: palette.textSecondary,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _episodes.map((episode) {
                    final active = episode.active;
                    return InkWell(
                      onTap: () => Navigator.of(context).pop(episode.id),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 64),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? palette.accent.withOpacity(0.18)
                              : palette.glass,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: active ? palette.accent : palette.divider,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          episode.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                active ? palette.accent : palette.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyFullscreenSystemUi() async {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    _hideTimer?.cancel();
    setState(() {
      _fullscreen = next;
      _controlsVisible = true;
    });

    if (next) {
      await _applyFullscreenSystemUi();
    } else {
      _restoreSystemUi();
    }

    _showControls();
  }

  void _toggleWebInteraction() {
    _hideTimer?.cancel();
    setState(() {
      _webInteraction = !_webInteraction;
      _controlsVisible = true;
    });
    if (!_webInteraction) _showControls();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final channels = widget.category.channels;

    return LpScaffold(
      child: SafeArea(
        top: !_fullscreen,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 预留标题栏、播放信息栏与频道列表的最小高度，且不超过页面高度的一半
            final maxHeight = math.min(
              constraints.maxHeight / 2,
              constraints.maxHeight -
                  _headerHeight -
                  _countBarHeight -
                  _minListHeight,
            );
            // 默认按 16:9 显示，页面过矮时同样受最大高度限制
            final defaultHeight = math.min(
              constraints.maxWidth * 9 / 16,
              maxHeight,
            );
            final playerHeight = _resolvePlayerHeight(defaultHeight, maxHeight);

            return Stack(
              children: [
                Positioned.fill(
                  child: Offstage(
                    offstage: _fullscreen,
                    child: Column(
                      children: [
                        LpPageHeader(
                          title: widget.category.name,
                          subtitle: '共 ${channels.length} 个频道',
                          onBack: () => Navigator.of(context).pop(),
                        ),
                        SizedBox(height: playerHeight),
                        _buildCountBar(palette, defaultHeight, maxHeight),
                        Expanded(
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            itemCount: channels.length,
                            itemBuilder: (context, index) => _buildChannelRow(
                              palette,
                              channels[index],
                              index,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedPositioned(
                  key: const ValueKey('live-player'),
                  duration: _resizing
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  top: _fullscreen ? 0 : _headerHeight,
                  height: _fullscreen ? constraints.maxHeight : playerHeight,
                  child: _buildPlayerArea(palette),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _resolvePlayerHeight(double defaultHeight, double maxHeight) {
    if (maxHeight <= defaultHeight) return defaultHeight;
    if (_playerHeight > 0) return _playerHeight.clamp(defaultHeight, maxHeight);
    // 用户没拖过时按上次保存的比例还原
    if (_heightRatio > 0) {
      return (_heightRatio * maxHeight).clamp(defaultHeight, maxHeight);
    }
    return defaultHeight;
  }

  Future<void> _loadPlayerHeight() async {
    final ratio = await PlayerLayoutService.loadLiveHeightRatio();
    if (!mounted || ratio == null) return;
    setState(() => _heightRatio = ratio);
  }

  // 拖动结束时把当前高度换算成比例存下来，下次进入页面按同一比例还原
  void _savePlayerHeight(double defaultHeight, double maxHeight) {
    if (_playerHeight <= 0 || maxHeight <= defaultHeight) return;
    final ratio = (_playerHeight / maxHeight).clamp(0.0, 1.0);
    _heightRatio = ratio;
    PlayerLayoutService.saveLiveHeightRatio(ratio);
  }

  void _onResizeDrag(double deltaY, double defaultHeight, double maxHeight) {
    if (maxHeight <= defaultHeight) return;

    final current = _resolvePlayerHeight(defaultHeight, maxHeight);
    final next = (current + deltaY).clamp(defaultHeight, maxHeight);
    if ((next - current).abs() < 0.5) return;

    setState(() => _playerHeight = next);
  }

  // 播放信息栏兼作拖动把手：上下拖动调整上方播放器高度
  Widget _buildCountBar(
    LpPalette palette,
    double defaultHeight,
    double maxHeight,
  ) {
    final canResize = maxHeight > defaultHeight + 0.5;
    final text = _currentIndex < 0
        ? '点击下方频道开始播放'
        : '正在播放：${widget.category.channels[_currentIndex].name}';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart:
          canResize ? (_) => setState(() => _resizing = true) : null,
      onVerticalDragUpdate: canResize
          ? (details) =>
              _onResizeDrag(details.delta.dy, defaultHeight, maxHeight)
          : null,
      onVerticalDragEnd:
          canResize ? (_) => _endResize(defaultHeight, maxHeight) : null,
      onVerticalDragCancel:
          canResize ? () => _endResize(defaultHeight, maxHeight) : null,
      child: Container(
        height: _countBarHeight,
        decoration: BoxDecoration(
          color: palette.barFill,
          border: Border(
            top: BorderSide(color: palette.divider, width: 0.6),
            bottom: BorderSide(color: palette.divider, width: 0.6),
          ),
        ),
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Center(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.textSecondary),
                ),
              ),
            ),
            if (canResize)
              Icon(Icons.unfold_more, size: 15, color: palette.accent),
            SizedBox(width: canResize ? 8 : 16),
          ],
        ),
      ),
    );
  }

  void _endResize(double defaultHeight, double maxHeight) {
    if (!_resizing) return;
    setState(() => _resizing = false);
    _savePlayerHeight(defaultHeight, maxHeight);
  }

  Widget _buildPlayerArea(LpPalette palette) {
    return ColoredBox(
      color: LpPalette.mediaBackground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_currentIndex < 0)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.live_tv_outlined,
                    size: 34,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '选择频道开始播放',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            WebViewWidget(controller: _controller),
          if (_currentIndex >= 0 && !_webInteraction)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  onDoubleTap: _togglePlay,
                  onHorizontalDragStart: (_) => _onSeekDragStart(),
                  onHorizontalDragUpdate: (details) =>
                      _onSeekDragUpdate(details.delta.dx, constraints.maxWidth),
                  onHorizontalDragEnd: (_) => _onSeekDragEnd(),
                  onHorizontalDragCancel: _cancelSeekDrag,
                  onVerticalDragStart: (details) => _onVolumeDragStart(
                    details.localPosition.dx,
                    constraints.maxWidth,
                  ),
                  onVerticalDragUpdate: (details) => _onVolumeDragUpdate(
                    details.delta.dy,
                    constraints.maxHeight,
                  ),
                  onVerticalDragEnd: (_) => _onVolumeDragEnd(),
                  onVerticalDragCancel: _onVolumeDragEnd,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          if (_loading && _currentIndex >= 0)
            const IgnorePointer(
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (_error != null && _currentIndex >= 0) _buildErrorView(),
          if (_currentIndex >= 0) _buildControlLayer(palette),
          if (_showVolumeIndicator)
            Positioned.fill(
              child: IgnorePointer(child: _buildVolumeIndicator(palette)),
            ),
        ],
      ),
    );
  }

  Widget _buildVolumeIndicator(LpPalette palette) {
    return Center(
      child: Container(
        width: 96,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: LpPalette.mediaScrim,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _volume <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              size: 20,
              color: LpPalette.onMedia,
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: _volume,
                minHeight: 4,
                backgroundColor: LpPalette.onMedia.withOpacity(0.24),
                valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(_volume * 100).round()}%',
              style: const TextStyle(fontSize: 11, color: LpPalette.onMedia),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    final palette = LpPalette.of(context);
    return ColoredBox(
      color: LpPalette.mediaBackground,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: palette.danger),
            ),
            const SizedBox(height: 12),
            LpAccentButton(
              label: '重新加载',
              expand: false,
              height: 30,
              onPressed: () => _openChannel(_currentIndex),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlLayer(LpPalette palette) {
    final channel = widget.category.channels[_currentIndex];

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !_controlsVisible,
        child: AnimatedOpacity(
          opacity: _controlsVisible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Column(
            children: [
              if (_fullscreen)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [LpPalette.mediaScrimSoft, Colors.transparent],
                    ),
                  ),
                  child: Row(
                    children: [
                      _buildControlButton(
                        icon: Icons.chevron_left,
                        iconSize: 24,
                        onTap: _toggleFullscreen,
                      ),
                      Expanded(
                        child: Text(
                          widget.category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: LpPalette.onMedia,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              if (_webInteraction)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: LpPalette.mediaScrim.withOpacity(0.62),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '网页交互模式：直接点击网页即可操作',
                      style: TextStyle(
                        fontSize: 10,
                        color: LpPalette.onMedia,
                      ),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.only(right: 2, bottom: 2),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, LpPalette.mediaScrim],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_seekable) _buildProgressBar(palette),
                    Row(
                      children: [
                        _buildControlButton(
                          icon: _playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          iconSize: 24,
                          onTap: _togglePlay,
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                channel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: LpPalette.onMedia,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                _buildTimeLabel(),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: LpPalette.onMediaSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _buildControlButton(
                          icon: Icons.playlist_play,
                          onTap: _openEpisodeSheet,
                          badgeCount: _episodes.length,
                        ),
                        _buildControlButton(
                          icon: Icons.refresh,
                          onTap: () => _openChannel(_currentIndex),
                        ),
                        _buildControlButton(
                          icon: Icons.touch_app_outlined,
                          active: _webInteraction,
                          onTap: _toggleWebInteraction,
                        ),
                        _buildControlButton(
                          icon: _fullscreen
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                          onTap: _toggleFullscreen,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar(LpPalette palette) {
    final duration = _duration!;
    final value = _displayPosition;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 12, 0),
      child: Row(
        children: [
          Text(
            _formatTime(value),
            style: const TextStyle(
              fontSize: 10,
              color: LpPalette.onMediaSecondary,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                activeTrackColor: palette.accent,
                inactiveTrackColor: LpPalette.onMedia.withOpacity(0.28),
                thumbColor: palette.accent,
                overlayColor: palette.accent.withOpacity(0.16),
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 5,
                ),
                overlayShape: const RoundSliderOverlayShape(
                  overlayRadius: 12,
                ),
              ),
              child: Slider(
                value: value,
                max: duration,
                onChangeStart: _onSeekStart,
                onChanged: _onSeekChanged,
                onChangeEnd: _onSeekEnd,
              ),
            ),
          ),
          Text(
            _formatTime(duration),
            style: const TextStyle(
              fontSize: 10,
              color: LpPalette.onMediaSecondary,
            ),
          ),
        ],
      ),
    );
  }

  String _buildTimeLabel() {
    final duration = _duration;
    if (duration == null || duration <= 0) return '直播中';

    return '${_formatTime(_displayPosition)} / ${_formatTime(duration)}';
  }

  String _formatTime(double seconds) {
    final total = seconds.floor();
    final hour = total ~/ 3600;
    final minute = (total % 3600) ~/ 60;
    final second = total % 60;

    String two(int value) => value.toString().padLeft(2, '0');

    return hour > 0
        ? '$hour:${two(minute)}:${two(second)}'
        : '${two(minute)}:${two(second)}';
  }

  Widget _buildControlButton({
    required IconData icon,
    required VoidCallback onTap,
    double iconSize = 20,
    bool active = false,
    int badgeCount = 0,
  }) {
    final palette = LpPalette.of(context);

    return IconButton(
      onPressed: onTap,
      iconSize: iconSize,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 34),
      splashRadius: 20,
      color: active ? palette.accent : LpPalette.onMedia,
      icon: badgeCount > 0
          ? Badge(
              label: Text('$badgeCount'),
              backgroundColor: palette.accent,
              textColor: LpPalette.onAccentInverse,
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Icon(icon),
            )
          : Icon(icon),
    );
  }

  Widget _buildChannelRow(LpPalette palette, LiveChannel channel, int index) {
    final active = index == _currentIndex;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openChannel(index),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: active ? palette.accent : palette.textPrimary,
                  ),
                ),
              ),
              Icon(
                active ? Icons.graphic_eq : Icons.play_arrow_outlined,
                size: 16,
                color: active ? palette.accent : palette.textSecondary,
              ),
              const SizedBox(width: 4),
              InkResponse(
                onTap: () => _openChannel(index, fullscreen: true),
                radius: 18,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.fullscreen,
                    size: 18,
                    color: active ? palette.accent : palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// inject.js 推送的选集条目，id 为页面内元素 id，点击即切换
class _EpisodeItem {
  const _EpisodeItem({
    required this.id,
    required this.title,
    required this.active,
  });

  final String id;
  final String title;
  final bool active;
}
