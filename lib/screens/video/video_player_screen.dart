import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../models/video_model.dart';
import '../../providers/video_library_provider.dart';
import '../../providers/video_player_provider.dart';
import '../../services/player_layout_service.dart';
import '../../services/player_system_service.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';

enum _FullscreenMode { none, portrait, landscape }

enum _VerticalGesture { brightness, volume }

// 视频播放页面：上方播放器 + 下方同目录视频列表。
// 播放状态由全局 VideoPlayerProvider 持有，退出页面后继续播放并显示在 mini 播放器。
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({super.key, required this.video, this.playlist});

  final VideoModel video;
  final List<VideoModel>? playlist;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  static const List<double> _speedOptions = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];
  static const double _boostSpeed = 3.0;

  bool _showControls = true;
  Timer? _hideTimer;
  double _playerHeight = 0;
  // 上次保存的播放区高度占最大可用高度的比例，0 表示尚未读取或用户未调整
  double _heightRatio = 0;

  _FullscreenMode _fullscreen = _FullscreenMode.none;
  bool _boosting = false;

  double _brightness = 0.5;
  double _volume = 0.5;
  _VerticalGesture _verticalGesture = _VerticalGesture.brightness;
  double _verticalValue = 0;
  bool _showVerticalIndicator = false;

  Duration _seekBase = Duration.zero;
  double _seekAccumulated = 0;
  Duration? _seekPreview;

  late final VideoPlayerProvider _videoProvider;
  // 标记用户是否主动选择后台播放：返回时据此决定是否保留视频播放
  bool _keepPlayingInBackground = false;
  // 标记视频是否已被主动关闭，避免退出动画期间重复关闭或重绘出加载圈
  bool _closed = false;
  // 记录当前是否已开启屏幕常亮，避免重复下发原生调用
  bool _keepScreenOn = false;

  VideoPlayerProvider get _video => _videoProvider;
  VideoPlayerController? get _controller => _video.controller;
  bool get _initialized => _video.isInitialized;
  String? get _error => _video.error;

  // 页面内固定使用本地目录列表，避免全局播放器切换到其他目录时首帧错乱
  late final List<VideoModel> _playlist;
  late String _activePath;

  VideoModel get _current {
    for (final item in _playlist) {
      if (item.path == _activePath) return item;
    }
    return widget.video;
  }

  double get _speed => _video.speed;

  @override
  void initState() {
    super.initState();
    _videoProvider = context.read<VideoPlayerProvider>();
    _videoProvider.addListener(_syncKeepScreenOn);
    _videoProvider.addListener(_syncActiveVideo);
    _activePath = widget.video.path;
    _playlist = _resolvePlaylist();
    _loadSystemLevels();
    _loadPlayerHeight();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final video = _video;
      // 已在全局播放同一视频时直接复用，避免重新加载打断播放
      if (video.currentVideo?.path == widget.video.path &&
          video.isInitialized) {
        _syncKeepScreenOn();
        return;
      }
      video.open(widget.video, playlist: _playlist);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _videoProvider.removeListener(_syncKeepScreenOn);
    _videoProvider.removeListener(_syncActiveVideo);
    // 离开页面必须恢复系统息屏策略，后台继续播放时不占用常亮
    if (_keepScreenOn) {
      _keepScreenOn = false;
      unawaited(PlayerSystemService.setKeepScreenOn(false));
    }
    // 兜底：未走返回按钮（如系统返回）时同样停止视频
    if (!_closed && !_keepPlayingInBackground) {
      unawaited(_videoProvider.close());
    }
    if (_fullscreen == _FullscreenMode.landscape) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  List<VideoModel> _resolvePlaylist() {
    final provided = widget.playlist;
    if (provided != null && provided.isNotEmpty) return provided;

    final folders = context.read<VideoLibraryProvider>().folders;
    final key = widget.video.folderPath.isNotEmpty
        ? widget.video.folderPath
        : widget.video.folder;
    final list = folders[key];
    return (list == null || list.isEmpty) ? [widget.video] : list;
  }

  Future<void> _loadSystemLevels() async {
    final brightness = await PlayerSystemService.getBrightness();
    final volume = await PlayerSystemService.getVolume();
    if (!mounted) return;
    setState(() {
      if (brightness != null) _brightness = brightness;
      if (volume != null) _volume = volume;
    });
  }

  Future<void> _loadPlayerHeight() async {
    final ratio = await PlayerLayoutService.loadVideoHeightRatio();
    if (!mounted || ratio == null) return;
    setState(() => _heightRatio = ratio);
  }

  // 拖动结束时把当前高度换算成比例存下来，下次进入页面按同一比例还原
  void _savePlayerHeight(double defaultHeight, double maxHeight) {
    if (_playerHeight <= 0 || maxHeight <= defaultHeight) return;
    final ratio = (_playerHeight / maxHeight).clamp(0.0, 1.0);
    _heightRatio = ratio;
    PlayerLayoutService.saveVideoHeightRatio(ratio);
  }

  void _togglePlay() {
    if (!_initialized) return;
    _video.togglePlayPause();
    _scheduleHideControls();
  }

  // 屏幕常亮只在「页面仍在显示且视频正在播放」时开启，
  // 暂停、播完或退出页面都会立刻关闭，避免白白耗电
  void _syncKeepScreenOn() {
    final enabled = !_closed && _video.isPlaying;
    if (enabled == _keepScreenOn) return;
    _keepScreenOn = enabled;
    unawaited(PlayerSystemService.setKeepScreenOn(enabled));
  }

  // 播放器自己切到下一个视频（如播完自动续播）时，同步页面内的高亮与标题
  void _syncActiveVideo() {
    final playing = _video.currentVideo;
    if (playing == null || playing.path == _activePath) return;
    if (!mounted) return;
    // 通知可能发生在构建过程中，推迟到帧末再更新，避免 setState 冲突
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyActiveVideo(playing);
      });
      return;
    }
    _applyActiveVideo(playing);
  }

  void _applyActiveVideo(VideoModel video) {
    if (video.path == _activePath) return;
    setState(() {
      _activePath = video.path;
      _seekPreview = null;
      _showVerticalIndicator = false;
    });
  }

  void _applySpeed(double speed) {
    _video.setSpeed(speed);
    // 长按加速期间保持加速倍速，仅记录用户选择的速度
    if (_boosting) _controller?.setPlaybackSpeed(_boostSpeed);
    _scheduleHideControls();
  }

  // 后台播放：保留视频播放并退出页面，由底部 mini 播放器接管
  Future<void> _playInBackground() async {
    _keepPlayingInBackground = true;
    if (_fullscreen != _FullscreenMode.none) {
      await _exitFullscreen();
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  // 普通返回：先停止并释放视频，再退出页面，保证 mini 播放器立刻回到空闲状态
  Future<void> _handleBack() async {
    if (_fullscreen != _FullscreenMode.none) {
      await _exitFullscreen();
      return;
    }
    // 关闭过程可被多次返回触发，用标记避免重复 pop 掉下层页面
    if (_closed) return;
    await _closeVideo();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _closeVideo() async {
    if (_closed || _keepPlayingInBackground) return;
    _closed = true;
    _hideTimer?.cancel();
    await _videoProvider.close();
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _scheduleHideControls();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _startBoost() {
    final controller = _controller;
    if (controller == null) return;
    _hideTimer?.cancel();
    setState(() => _boosting = true);
    controller.setPlaybackSpeed(_boostSpeed);
  }

  void _stopBoost() {
    if (!_boosting) return;
    setState(() => _boosting = false);
    _controller?.setPlaybackSpeed(_speed);
    _scheduleHideControls();
  }

  Future<void> _enterFullscreen(_FullscreenMode mode) async {
    setState(() {
      _fullscreen = mode;
      _playerHeight = 0;
      _showControls = true;
    });

    // 竖版全屏只是隐藏下方列表，保持系统栏与竖屏方向，不做系统级全屏
    if (mode == _FullscreenMode.landscape) {
      await SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
      );
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    _scheduleHideControls();
  }

  Future<void> _exitFullscreen() async {
    final wasLandscape = _fullscreen == _FullscreenMode.landscape;
    setState(() {
      _fullscreen = _FullscreenMode.none;
      _playerHeight = 0;
      _showControls = true;
    });

    // 仅横版全屏改动过系统方向与系统栏，退出时需恢复
    if (wasLandscape) {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _scheduleHideControls();
  }

  void _onSeekStart() {
    final controller = _controller;
    if (controller == null) return;
    _hideTimer?.cancel();
    _seekBase = controller.value.position;
    _seekAccumulated = 0;
    setState(() => _seekPreview = _seekBase);
  }

  void _onSeekUpdate(double deltaX, double width) {
    final controller = _controller;
    if (controller == null || width <= 0) return;

    final totalMs = controller.value.duration.inMilliseconds;
    if (totalMs <= 0) return;

    _seekAccumulated += deltaX;
    final target =
        (_seekBase.inMilliseconds + _seekAccumulated / width * totalMs)
            .clamp(0, totalMs)
            .toDouble();
    setState(() => _seekPreview = Duration(milliseconds: target.toInt()));
  }

  void _onSeekEnd() {
    final controller = _controller;
    final target = _seekPreview;
    if (controller != null && target != null) {
      controller.seekTo(target);
    }
    setState(() => _seekPreview = null);
    _scheduleHideControls();
  }

  void _cancelSeek() {
    setState(() => _seekPreview = null);
    _scheduleHideControls();
  }

  void _onVerticalStart(bool isBrightness) {
    _hideTimer?.cancel();
    _verticalGesture =
        isBrightness ? _VerticalGesture.brightness : _VerticalGesture.volume;
    _verticalValue = isBrightness ? _brightness : _volume;
    setState(() => _showVerticalIndicator = true);
  }

  void _onVerticalUpdate(double deltaY, double height) {
    if (height <= 0) return;

    final value = (_verticalValue - deltaY / height).clamp(0.0, 1.0);
    _verticalValue = value;
    if (_verticalGesture == _VerticalGesture.brightness) {
      _brightness = value;
      PlayerSystemService.setBrightness(value);
    } else {
      _volume = value;
      PlayerSystemService.setVolume(value);
    }
    setState(() {});
  }

  void _onVerticalEnd() {
    setState(() => _showVerticalIndicator = false);
    _scheduleHideControls();
  }

  String _formatDuration(Duration duration) {
    final total = duration.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  String _formatSpeed(double speed) {
    final text = speed.toStringAsFixed(2);
    final trimmed =
        text.endsWith('0') ? text.substring(0, text.length - 1) : text;
    return '${trimmed}x';
  }

  double get _videoAspectRatio {
    final controller = _controller;
    if (controller == null || !_initialized) return 16 / 9;
    final ratio = controller.value.aspectRatio;
    return ratio > 0 ? ratio : 16 / 9;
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

  void _onResizeDrag(double deltaY, double defaultHeight, double maxHeight) {
    if (maxHeight <= defaultHeight) return;

    final current = _resolvePlayerHeight(defaultHeight, maxHeight);
    final next = (current + deltaY).clamp(defaultHeight, maxHeight);
    if ((next - current).abs() < 0.5) return;

    setState(() => _playerHeight = next);
  }

  @override
  Widget build(BuildContext context) {
    // 监听全局视频状态：初始化完成、错误、切换视频与倍速变化都在这里刷新界面
    return Consumer<VideoPlayerProvider>(
      builder: (context, video, child) => PopScope(
        // 拦截系统返回与手势返回，统一走停止视频再退出的流程
        canPop: false,
        onPopInvoked: (didPop) {
          if (didPop) return;
          _handleBack();
        },
        child: _buildContent(context),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final palette = LpPalette.of(context);

    if (_fullscreen != _FullscreenMode.none) {
      final player = _buildPlayerArea(palette, null);
      return Scaffold(
        backgroundColor: LpPalette.mediaBackground,
        // 竖版全屏保留状态栏区域，横版全屏才贴满整屏
        body: _fullscreen == _FullscreenMode.landscape
            ? player
            : SafeArea(bottom: false, child: player),
      );
    }

    final screenSize = MediaQuery.sizeOf(context);
    final defaultHeight = screenSize.height * 0.3;
    final maxHeight = screenSize.height * 0.5;
    final playerHeight = _resolvePlayerHeight(defaultHeight, maxHeight);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildPlayerArea(palette, playerHeight),
            _buildPlaylistHeader(
              palette,
              defaultHeight: defaultHeight,
              maxHeight: maxHeight,
            ),
            Expanded(child: _buildPlaylist()),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerArea(LpPalette palette, double? height) {
    final content = ColoredBox(
      color: LpPalette.mediaBackground,
      child: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => _buildGestureLayer(
                constraints.maxWidth,
                constraints.maxHeight,
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(child: _buildGestureOverlay(palette)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: _buildTopBar(),
              ),
            ),
          ),
          if (_fullscreen == _FullscreenMode.portrait)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(child: _buildPortraitCaption()),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: _fullscreen == _FullscreenMode.portrait
                ? _portraitCaptionHeight(context)
                : 0,
            child: AnimatedOpacity(
              opacity: _showControls && _initialized ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_showControls || !_initialized,
                child: _buildBottomControls(palette),
              ),
            ),
          ),
        ],
      ),
    );

    if (height == null) return SizedBox.expand(child: content);
    return SizedBox(height: height, width: double.infinity, child: content);
  }

  Widget _buildGestureLayer(double width, double height) {
    if (!_initialized) {
      return _buildVideoArea();
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      onDoubleTap: _togglePlay,
      onLongPressStart: (_) => _startBoost(),
      onLongPressEnd: (_) => _stopBoost(),
      onHorizontalDragStart: (_) => _onSeekStart(),
      onHorizontalDragUpdate: (details) =>
          _onSeekUpdate(details.delta.dx, width),
      onHorizontalDragEnd: (_) => _onSeekEnd(),
      onHorizontalDragCancel: _cancelSeek,
      onVerticalDragStart: (details) =>
          _onVerticalStart(details.localPosition.dx < width / 2),
      onVerticalDragUpdate: (details) =>
          _onVerticalUpdate(details.delta.dy, height),
      onVerticalDragEnd: (_) => _onVerticalEnd(),
      onVerticalDragCancel: _onVerticalEnd,
      child: _buildVideoArea(),
    );
  }

  Widget _buildVideoArea() {
    // 视频已关闭时保持黑底，避免退出动画期间闪现加载圈
    if (_closed) return const ColoredBox(color: LpPalette.mediaBackground);

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 40,
              color: LpPalette.onMediaSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                fontSize: 12,
                color: LpPalette.onMediaSecondary,
              ),
            ),
          ],
        ),
      );
    }

    final controller = _controller;
    if (controller == null || !_initialized) {
      return const Center(
        child: SizedBox(
          width: 30,
          height: 30,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: LpPalette.onMediaSecondary,
          ),
        ),
      );
    }

    // BoxFit.contain 等比缩放并完整显示画面，比例不匹配时留黑边
    return FittedBox(
      fit: BoxFit.contain,
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      child: SizedBox(
        width: _videoAspectRatio,
        height: 1,
        child: VideoPlayer(controller),
      ),
    );
  }

  Widget _buildGestureOverlay(LpPalette palette) {
    if (_seekPreview != null) {
      final controller = _controller;
      final total = controller?.value.duration ?? Duration.zero;
      return Center(
        child: _buildIndicatorCard(
          icon: Icons.fast_forward_rounded,
          text: '${_formatDuration(_seekPreview!)} / ${_formatDuration(total)}',
        ),
      );
    }

    if (_showVerticalIndicator) {
      final isBrightness = _verticalGesture == _VerticalGesture.brightness;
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
                isBrightness
                    ? Icons.brightness_6_rounded
                    : (_verticalValue <= 0
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded),
                size: 20,
                color: LpPalette.onMedia,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: _verticalValue,
                  minHeight: 4,
                  backgroundColor: LpPalette.onMedia.withOpacity(0.24),
                  valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${(_verticalValue * 100).round()}%',
                style: const TextStyle(
                  fontSize: 11,
                  color: LpPalette.onMedia,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_boosting) {
      return Center(
        child: _buildIndicatorCard(
          icon: Icons.play_arrow_rounded,
          text: '${_formatSpeed(_boostSpeed)} 快进中',
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildIndicatorCard({required IconData icon, required String text}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: LpPalette.mediaScrim,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: LpPalette.onMedia),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: LpPalette.onMedia,
            ),
          ),
        ],
      ),
    );
  }

  static const double _captionTitleSize = 15;
  static const double _captionMetaSize = 11;
  static const double _captionTop = 12;
  static const double _captionGap = 5;
  static const double _captionBottom = 16;

  double _portraitCaptionHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return _captionTop +
        scaler.scale(_captionTitleSize) * 1.3 +
        _captionGap +
        scaler.scale(_captionMetaSize) * 1.35 +
        _captionBottom +
        bottomInset;
  }

  // 竖版全屏底部常驻的主副标题，控制栏隐藏时依然可见
  Widget _buildPortraitCaption() {
    final meta = <String>[
      _current.folderName,
      if (_current.resolutionFormatted.isNotEmpty) _current.resolutionFormatted,
      if (_current.duration > 0) _current.durationFormatted,
    ].join('  ·  ');
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          16, _captionTop, 16, _captionBottom + bottomInset),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [LpPalette.mediaScrim, Colors.transparent],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _current.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: _captionTitleSize,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: LpPalette.onMedia,
            ),
          ),
          const SizedBox(height: _captionGap),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: _captionMetaSize,
              height: 1.35,
              color: LpPalette.onMediaSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [LpPalette.mediaScrimSoft, Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          LpIconButton(
            icon: Icons.arrow_back_ios_new,
            size: 18,
            color: LpPalette.onMedia,
            onPressed: _handleBack,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              _current.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                color: LpPalette.onMedia,
              ),
            ),
          ),
          // 后台播放：保留播放并退出页面，与左侧返回（停止播放）区分
          Tooltip(
            message: '后台播放',
            child: LpIconButton(
              icon: Icons.picture_in_picture_alt_rounded,
              size: 19,
              color: LpPalette.onMedia,
              onPressed: _playInBackground,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(LpPalette palette) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final duration = value.duration;
        final position = value.position;
        final maxSeconds =
            duration.inMilliseconds > 0 ? duration.inMilliseconds : 1;
        final currentSeconds =
            position.inMilliseconds.clamp(0, maxSeconds).toDouble();

        return Container(
          padding: const EdgeInsets.fromLTRB(8, 16, 4, 4),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [LpPalette.mediaScrimSoft, Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              IconButton(
                iconSize: 28,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(
                  value.isPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_filled,
                  color: LpPalette.onMedia,
                ),
                onPressed: _togglePlay,
              ),
              const SizedBox(width: 4),
              Text(
                _formatDuration(position),
                style: const TextStyle(
                  fontSize: 11,
                  color: LpPalette.onMediaSecondary,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 10,
                    ),
                    activeTrackColor: palette.accent,
                    inactiveTrackColor: LpPalette.onMedia.withOpacity(0.24),
                    thumbColor: palette.accent,
                  ),
                  child: Slider(
                    min: 0,
                    max: maxSeconds.toDouble(),
                    value: currentSeconds,
                    onChanged: (value) {
                      controller.seekTo(
                        Duration(milliseconds: value.toInt()),
                      );
                      _scheduleHideControls();
                    },
                  ),
                ),
              ),
              Text(
                _formatDuration(duration),
                style: const TextStyle(
                  fontSize: 11,
                  color: LpPalette.onMediaSecondary,
                ),
              ),
              _buildSpeedButton(palette),
              _buildFullscreenButton(
                palette,
                _FullscreenMode.portrait,
                Icons.crop_portrait,
              ),
              _buildFullscreenButton(
                palette,
                _FullscreenMode.landscape,
                Icons.crop_landscape,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSpeedButton(LpPalette palette) {
    return PopupMenuButton<double>(
      tooltip: '播放速度',
      initialValue: _speed,
      color: palette.sheet,
      onSelected: _applySpeed,
      itemBuilder: (context) => [
        for (final speed in _speedOptions)
          PopupMenuItem<double>(
            value: speed,
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _formatSpeed(speed),
                    style: TextStyle(
                      fontSize: 13,
                      color: speed == _speed
                          ? palette.accent
                          : palette.textPrimary,
                    ),
                  ),
                ),
                if (speed == _speed)
                  Icon(Icons.check, size: 15, color: palette.accent),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Text(
          _formatSpeed(_speed),
          style: TextStyle(
            fontSize: 11,
            color: _speed == 1.0 ? LpPalette.onMediaSecondary : palette.accent,
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenButton(
    LpPalette palette,
    _FullscreenMode mode,
    IconData icon,
  ) {
    final active = _fullscreen == mode;
    return IconButton(
      iconSize: 24,
      style: IconButton.styleFrom(
        padding: const EdgeInsets.all(2),
        minimumSize: const Size(36, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      tooltip: mode == _FullscreenMode.portrait ? '竖版全屏' : '横版全屏',
      icon: Icon(
        icon,
        color: active ? palette.accent : LpPalette.onMediaSecondary,
      ),
      onPressed: () {
        if (active) {
          _exitFullscreen();
        } else {
          _enterFullscreen(mode);
        }
      },
    );
  }

  Widget _buildPlaylistHeader(
    LpPalette palette, {
    required double defaultHeight,
    required double maxHeight,
  }) {
    final folderName =
        _current.folderPath.isNotEmpty ? _current.folderName : _current.folder;
    final canResize = maxHeight > defaultHeight + 0.5;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: canResize
          ? (details) =>
              _onResizeDrag(details.delta.dy, defaultHeight, maxHeight)
          : null,
      onVerticalDragEnd:
          canResize ? (_) => _savePlayerHeight(defaultHeight, maxHeight) : null,
      onVerticalDragCancel:
          canResize ? () => _savePlayerHeight(defaultHeight, maxHeight) : null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: palette.divider, width: 0.6),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.folder_open, size: 16, color: palette.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                folderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: palette.textPrimary),
              ),
            ),
            if (canResize) ...[
              Icon(
                Icons.unfold_more,
                size: 15,
                color: palette.accent,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              '${_playlist.length} 个视频',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaylist() {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _playlist.length,
      itemBuilder: (context, index) {
        final video = _playlist[index];
        final isActive = video.path == _current.path;

        return LpVideoRow(
          video: video,
          index: index + 1,
          isActive: isActive,
          isMissing: context.read<VideoLibraryProvider>().isMissingPath(
                video.path,
              ),
          showChevron: false,
          onTap: () {
            if (isActive) return;
            if (context
                .read<VideoLibraryProvider>()
                .isMissingPath(video.path)) {
              LpToast.show(context, '文件不存在，无法播放');
              return;
            }
            setState(() {
              _activePath = video.path;
              _showControls = true;
              _playerHeight = 0;
              _boosting = false;
              _seekPreview = null;
              _showVerticalIndicator = false;
            });
            _video.open(video, playlist: _playlist);
          },
        );
      },
    );
  }
}
