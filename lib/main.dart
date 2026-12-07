import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'providers/music_library_provider.dart';
import 'providers/photo_library_provider.dart';
import 'providers/player_provider.dart';
import 'providers/playlist_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/video_library_provider.dart';
import 'providers/video_player_provider.dart';
import 'providers/equalizer_provider.dart';
import 'providers/lyric_settings_provider.dart';
import 'screens/home_screen.dart';
import 'services/app_logger.dart';
import 'services/audio_handler.dart';
import 'services/audio_player_service.dart';
import 'services/playback_coordinator.dart';
import 'services/player_system_service.dart';
import 'widgets/floating_log_window.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLog.info('应用启动（${defaultTargetPlatform.name}），开始初始化播放服务', tag: '启动');

  // 部分 ROM 会拒绝绑定 audio_service 的 MediaBrowserService，
  // 此时初始化系统媒体控制会让播放卡死，需要提前探测并跳过
  final canBind = !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      await PlayerSystemService.canBindAudioService();
  AppLog.debug('系统媒体控制可绑定：$canBind', tag: '启动');

  if (canBind) {
    try {
      await AudioService.init(
        builder: () => LpAudioHandler(AudioPlayerService()),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.example.lp.channel.audio',
          androidNotificationChannelName: '音乐播放',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
        ),
      );
      AppLog.info('系统媒体控制已启用', tag: '启动');
    } catch (e, s) {
      AppLog.warn('系统媒体控制绑定失败，回退到纯本地播放', tag: '启动', error: e, stackTrace: s);
    }
  }

  runApp(const LpApp());
  AppLog.info('初始化完成，进入主界面', tag: '启动');
}

class LpApp extends StatelessWidget {
  const LpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => MusicLibraryProvider()),
        ChangeNotifierProvider(create: (_) => VideoLibraryProvider()),
        ChangeNotifierProvider(create: (_) => PhotoLibraryProvider()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()..init()),
        ChangeNotifierProvider<PlaybackCoordinator>.value(
          value: PlaybackCoordinator.instance,
        ),
        // 视频播放器创建时装配与音乐的互斥暂停回调（update 只执行一次）
        ChangeNotifierProxyProvider0<VideoPlayerProvider>(
          create: (_) => VideoPlayerProvider(),
          update: (context, video) {
            final player = context.read<PlayerProvider>();
            final videoPlayer = video ?? VideoPlayerProvider();
            PlaybackCoordinator.instance
              ..pauseMusic = player.pause
              ..pauseVideo = videoPlayer.pause;
            return videoPlayer;
          },
        ),
        ChangeNotifierProvider(
            create: (_) => PlaylistProvider()..loadPlaylists()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()..loadTheme()),
        // 均衡器需在启动时就恢复已保存的开关/增益，不能等进入均衡器页才生效
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => EqualizerProvider()..loadSettings(),
        ),
        ChangeNotifierProvider(
            create: (_) => LyricSettingsProvider()..loadSettings()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return MaterialApp(
            title: '本地播放器',
            debugShowCheckedModeBanner: false,
            // 不配置本地化 delegate 时，Flutter 内置组件（文本选择菜单、日期/时间选择器、
            // 下拉刷新、对话框默认按钮、无障碍提示等）只有英文文案。这里接入全局 delegate
            // 并固定为简体中文，与界面其余部分保持一致
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('zh', 'TW'),
              Locale('en', 'US'),
            ],
            locale: const Locale('zh', 'CN'),
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.materialThemeMode,
            // 悬浮日志窗通过 builder 注入，无需改动各页面即可全局覆盖
            builder: (context, child) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  child ?? const SizedBox.shrink(),
                  const FloatingLogWindow(),
                ],
              );
            },
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
