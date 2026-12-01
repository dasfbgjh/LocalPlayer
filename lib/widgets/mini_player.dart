import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../providers/video_player_provider.dart';
import '../screens/music/player_screen.dart';
import '../screens/video/video_player_screen.dart';
import '../services/playback_coordinator.dart';
import 'lp_style.dart';
import 'play_queue_sheet.dart';

// 底部 mini 播放器：音乐与视频共用一条，展示当前活跃的媒体来源
class LpMiniPlayerBar extends StatelessWidget {
  const LpMiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final active = context.select<PlaybackCoordinator, PlaybackSource?>(
      (coordinator) => coordinator.active,
    );
    final hasSong = context.select<PlayerProvider, bool>(
      (player) => player.currentSong != null,
    );
    final hasVideo = context.select<VideoPlayerProvider, bool>(
      // 控制器为空说明视频已关闭，避免残留显示播放状态
      (video) => video.currentVideo != null && video.controller != null,
    );

    // 未标记活跃来源时按现有播放项兜底，音乐优先
    final source = active ??
        (hasSong
            ? PlaybackSource.music
            : (hasVideo ? PlaybackSource.video : null));

    if (source == PlaybackSource.music) {
      if (!hasSong) return const SizedBox.shrink();
      return MiniPlayer(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PlayerScreen()),
        ),
      );
    }

    if (source == PlaybackSource.video) {
      if (!hasVideo) return const SizedBox.shrink();
      return const VideoMiniPlayer();
    }

    return const SizedBox.shrink();
  }
}

class MiniPlayer extends StatelessWidget {
  final VoidCallback onTap;

  const MiniPlayer({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Selector<PlayerProvider, SongModel?>(
      selector: (_, player) => player.currentSong,
      builder: (context, song, child) {
        if (song == null) return const SizedBox.shrink();

        return LpMiniPlayerShell(
          palette: palette,
          progress: _buildProgressBar(palette),
          artwork: RepaintBoundary(
            child: LpArtworkBox(
              key: ValueKey(song.path),
              path: song.path,
              size: 38,
              radius: 19,
            ),
          ),
          title: song.title,
          subtitle: song.artist,
          actions: [
            LpIconButton(
              icon: Icons.skip_previous,
              size: 24,
              onPressed: () => context.read<PlayerProvider>().playPrevious(),
            ),
            RepaintBoundary(child: _buildPlayButton()),
            LpIconButton(
              icon: Icons.skip_next,
              size: 24,
              onPressed: () => context.read<PlayerProvider>().playNext(),
            ),
            LpIconButton(
              icon: Icons.playlist_play_rounded,
              size: 24,
              onPressed: () => showPlayQueueSheet(context),
            ),
            const SizedBox(width: 6),
          ],
          onTap: onTap,
        );
      },
    );
  }

  Widget _buildProgressBar(LpPalette palette) {
    return Selector<PlayerProvider, double>(
      selector: (_, player) {
        final duration = player.duration?.inMilliseconds ?? 0;
        if (duration <= 0) return 0.0;
        return (player.position.inMilliseconds / duration).clamp(0.0, 1.0);
      },
      builder: (context, progress, child) {
        return LpMiniProgressBar(palette: palette, progress: progress);
      },
    );
  }

  Widget _buildPlayButton() {
    return Selector<PlayerProvider, bool>(
      selector: (_, player) => player.isPlaying,
      builder: (context, isPlaying, child) {
        return LpIconButton(
          icon: isPlaying
              ? Icons.pause_circle_outline
              : Icons.play_circle_outline,
          size: 30,
          onPressed: () => context.read<PlayerProvider>().togglePlayPause(),
        );
      },
    );
  }
}

// 视频版 mini 播放器：点击回到视频播放页，关闭按钮释放视频播放
class VideoMiniPlayer extends StatelessWidget {
  const VideoMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Selector<VideoPlayerProvider, VideoPlayerController?>(
      selector: (_, video) => video.controller,
      builder: (context, controller, child) {
        if (controller == null) return const SizedBox.shrink();
        final video = context.read<VideoPlayerProvider>().currentVideo;
        if (video == null) return const SizedBox.shrink();

        return ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final totalMs = value.duration.inMilliseconds;
            final progress = totalMs <= 0
                ? 0.0
                : (value.position.inMilliseconds / totalMs).clamp(0.0, 1.0);

            return LpMiniPlayerShell(
              palette: palette,
              progress: LpMiniProgressBar(palette: palette, progress: progress),
              artwork: RepaintBoundary(
                child: LpVideoThumbnail(
                  key: ValueKey(video.path),
                  path: video.path,
                  width: 44,
                  height: 38,
                  radius: 8,
                ),
              ),
              title: video.title,
              subtitle: '视频  ·  ${video.folderName}',
              actions: [
                LpIconButton(
                  icon: Icons.skip_previous,
                  size: 24,
                  onPressed: () =>
                      context.read<VideoPlayerProvider>().playPrevious(),
                ),
                LpIconButton(
                  icon: value.isPlaying
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                  size: 30,
                  onPressed: () =>
                      context.read<VideoPlayerProvider>().togglePlayPause(),
                ),
                LpIconButton(
                  icon: Icons.skip_next,
                  size: 24,
                  onPressed: () =>
                      context.read<VideoPlayerProvider>().playNext(),
                ),
                LpIconButton(
                  icon: Icons.close,
                  size: 24,
                  onPressed: () => context.read<VideoPlayerProvider>().close(),
                ),
                const SizedBox(width: 6),
              ],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VideoPlayerScreen(
                    video: video,
                    playlist: context.read<VideoPlayerProvider>().playlist,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// 音乐与视频共用的 mini 播放器外观
class LpMiniPlayerShell extends StatelessWidget {
  const LpMiniPlayerShell({
    super.key,
    required this.palette,
    required this.progress,
    required this.artwork,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.onTap,
  });

  final LpPalette palette;
  final Widget progress;
  final Widget artwork;
  final String title;
  final String subtitle;
  final List<Widget> actions;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: palette.glassStrong,
        border: Border(
          top: BorderSide(color: palette.divider, width: 0.8),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(child: progress),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              height: 58,
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  artwork,
                  const SizedBox(width: 12),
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
                            fontSize: 14,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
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
            ),
          ),
        ],
      ),
    );
  }
}

class LpMiniProgressBar extends StatelessWidget {
  const LpMiniProgressBar({
    super.key,
    required this.palette,
    required this.progress,
  });

  final LpPalette palette;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(height: 2, color: palette.divider),
        FractionallySizedBox(
          widthFactor: progress,
          child: Container(height: 2, color: palette.accent),
        ),
      ],
    );
  }
}
