import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/music_library_provider.dart';
import '../providers/photo_library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/video_library_provider.dart';
import '../providers/video_player_provider.dart';
import '../services/player_system_service.dart';
import '../widgets/lp_style.dart';
import '../widgets/lp_toast.dart';
import '../widgets/mini_player.dart';
import 'music/home_music_tab.dart';
import 'photo/home_photo_tab.dart';
import 'settings_screen.dart';
import 'video/home_video_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  static const Duration _exitConfirmWindow = Duration(seconds: 2);

  bool _exitConfirming = false;
  Timer? _exitConfirmTimer;

  @override
  void dispose() {
    _exitConfirmTimer?.cancel();
    super.dispose();
  }

  void _handleBackPressed() {
    // 正在播放音乐或视频时，返回键只回到桌面，不退出应用，
    // 这样后台播放可以继续，再次进入时仍停留在当前页面
    final playing = context.read<PlayerProvider>().isPlaying ||
        context.read<VideoPlayerProvider>().isPlaying;
    if (playing && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _exitConfirmTimer?.cancel();
      _exitConfirming = false;
      PlayerSystemService.moveToBackground();
      return;
    }

    if (_exitConfirming) {
      _exitConfirmTimer?.cancel();
      _exitConfirming = false;
      SystemNavigator.pop();
      return;
    }

    _exitConfirming = true;
    LpToast.show(context, '再按一次退出应用');
    _exitConfirmTimer?.cancel();
    _exitConfirmTimer = Timer(_exitConfirmWindow, () {
      _exitConfirming = false;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final library = context.read<MusicLibraryProvider>();
      await library.checkPermission();
      if (!mounted) return;
      library.loadCachedSongs();
      if (!mounted) return;
      await context.read<VideoLibraryProvider>().checkPermission();
      if (!mounted) return;
      await context.read<PhotoLibraryProvider>().checkPermission();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: LpScaffold(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildTopBar(palette),
              LpUnderlineTabs(
                labels: const ['音乐', '视频', '图片'],
                index: _tabIndex,
                onChanged: _onTabChanged,
              ),
              Expanded(child: _buildContent()),
              _buildBottomPlayerBar(),
            ],
          ),
        ),
      ),
    );
  }

  void _onTabChanged(int index) {
    setState(() => _tabIndex = index);
    if (index == 1) {
      _ensureVideoLoaded();
    } else if (index == 2) {
      _ensurePhotoLoaded();
    }
  }

  Future<void> _ensureVideoLoaded() async {
    final videoLibrary = context.read<VideoLibraryProvider>();
    if (videoLibrary.isLoading || videoLibrary.isLoaded) return;
    if (!videoLibrary.hasPermission) {
      await videoLibrary.checkPermission();
      if (videoLibrary.isLoading || videoLibrary.isLoaded) return;
    }
    videoLibrary.loadCachedVideos();
  }

  Future<void> _ensurePhotoLoaded() async {
    final photoLibrary = context.read<PhotoLibraryProvider>();
    if (photoLibrary.isLoading || photoLibrary.isLoaded) return;
    if (!photoLibrary.hasPermission) {
      await photoLibrary.checkPermission();
      if (photoLibrary.isLoading || photoLibrary.isLoaded) return;
    }
    photoLibrary.loadCachedPhotos();
  }

  Widget _buildTopBar(LpPalette palette) {
    return SizedBox(
      height: 58,
      child: Row(
        children: [
          const SizedBox(width: 16),
          // 图标本身是方形素材，用圆角矩形裁切才能完整展示，圆形裁切会切掉四角
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'assets/images/logo.png',
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _titleText(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  _subtitleText(),
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          LpIconButton(
            icon: Icons.palette_outlined,
            size: 21,
            onPressed: () => _showSettings(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  String _titleText() {
    if (_tabIndex == 1) return '视频播放';
    if (_tabIndex == 2) return '图片浏览';
    return '音乐播放';
  }

  String _subtitleText() {
    if (_tabIndex == 1) {
      final videoLibrary = context.watch<VideoLibraryProvider>();
      return '${videoLibrary.videos.length} 个本地视频';
    }
    if (_tabIndex == 2) {
      final photoLibrary = context.watch<PhotoLibraryProvider>();
      return '${photoLibrary.photos.length} 张本地图片';
    }
    final library = context.watch<MusicLibraryProvider>();
    return '${library.songs.length} 首本地歌曲';
  }

  Widget _buildContent() {
    switch (_tabIndex) {
      case 1:
        return const HomeVideoTab();
      case 2:
        return const HomePhotoTab();
      default:
        return const HomeMusicTab();
    }
  }

  Widget _buildBottomPlayerBar() {
    // 音乐与视频共用底部 mini 播放器，按当前活跃的媒体来源展示
    return const LpMiniPlayerBar();
  }

  void _showSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }
}
