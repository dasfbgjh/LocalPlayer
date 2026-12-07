import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/lyric_model.dart';
import '../../models/play_mode.dart';
import '../../models/song_model.dart';
import '../../providers/lyric_settings_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lyric_view.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import '../../widgets/play_queue_sheet.dart';
import '../../widgets/song_detail_sheet.dart';
import 'equalizer_screen.dart';
import 'lyric_style_screen.dart';

enum _PlayerMenuAction { queue, sleepTimer, equalizer, lyricStyle }

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with SingleTickerProviderStateMixin {
  static const Color _textOnArtwork = LpPalette.onMedia;
  static const Color _textOnArtworkSecondary = LpPalette.onMediaSecondary;
  static const Color _dividerOnArtwork = LpPalette.onMediaDivider;
  bool _showLyric = false;
  int _lastSleepTimerFiredCount = 0;

  late final AnimationController _discController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  PlayerProvider? _discPlayer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final player = context.read<PlayerProvider>();
    if (identical(player, _discPlayer)) return;

    _discPlayer?.removeListener(_handlePlayerChange);
    _discPlayer = player;
    _lastSleepTimerFiredCount = player.sleepTimerFiredCount;
    _discPlayer!.addListener(_handlePlayerChange);
    _syncDiscRotation();
  }

  void _handlePlayerChange() {
    _syncDiscRotation();

    final fired = _discPlayer?.sleepTimerFiredCount ?? 0;
    if (fired == _lastSleepTimerFiredCount) return;
    _lastSleepTimerFiredCount = fired;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('定时关闭，播放已停止')),
      );
    });
  }

  // 封面点击与右上角按钮共用同一个切换逻辑，保证两处行为一致
  void _toggleLyric() => setState(() => _showLyric = !_showLyric);

  void _syncDiscRotation() {
    final isPlaying = _discPlayer?.isPlaying ?? false;
    if (isPlaying) {
      if (!_discController.isAnimating) {
        _discController.repeat();
      }
    } else if (_discController.isAnimating) {
      _discController.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final sleepTimerMinutes = context
        .select<PlayerProvider, int?>((player) => player.sleepTimerMinutes);

    return LpScaffold(
      showStars: false,
      child: Selector<PlayerProvider, SongModel?>(
        selector: (_, player) => player.currentSong,
        builder: (context, song, child) {
          if (song == null) {
            return SafeArea(
              child: Column(
                children: [
                  LpPageHeader(
                    title: '正在播放',
                    onBack: () => Navigator.pop(context),
                  ),
                  const Expanded(
                    child: LpEmptyState(
                      icon: Icons.music_note,
                      hint: '返回',
                      message: '没有正在播放的音乐',
                    ),
                  ),
                ],
              ),
            );
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: LpArtworkBackdrop(path: song.path),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _buildHeader(
                      song.title,
                      song.artist,
                      sleepTimerMinutes,
                    ),
                    Expanded(child: _buildCenter(song)),
                    _buildCompactLyric(palette),
                    _buildProgress(palette),
                    _buildControls(palette),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCenter(SongModel song) {
    return Selector<PlayerProvider, LyricModel?>(
      selector: (_, player) => player.lyric,
      builder: (context, lyric, child) {
        final showLyric = _showLyric && lyric != null;

        return Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: IgnorePointer(
                ignoring: showLyric,
                child: AnimatedOpacity(
                  opacity: showLyric ? 0 : 1,
                  duration: const Duration(milliseconds: 220),
                  child: _buildAlbumArt(song),
                ),
              ),
            ),
            if (lyric != null)
              IgnorePointer(
                ignoring: !showLyric,
                child: AnimatedOpacity(
                  opacity: showLyric ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Consumer<PlayerProvider>(
                    builder: (context, player, child) => LyricView(
                      lyric: lyric,
                      position: player.position,
                      isPlaying: player.isPlaying,
                      onArtwork: true,
                      onLineTap: (line) => player.seek(line.time),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(
    String title,
    String artist,
    int? sleepTimerMinutes,
  ) {
    final palette = LpPalette.of(context);

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          LpIconButton(
            icon: Icons.keyboard_arrow_down,
            size: 26,
            color: _textOnArtwork,
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: _textOnArtwork,
                    shadows: [
                      Shadow(
                        color: LpPalette.mediaScrim.withOpacity(0.4),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (sleepTimerMinutes != null) ...[
                      const Icon(
                        Icons.timer,
                        size: 12,
                        color: _textOnArtworkSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '$sleepTimerMinutes 分钟后停止',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _textOnArtworkSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _textOnArtworkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          LpIconButton(
            icon: _showLyric ? Icons.album_outlined : Icons.lyrics_outlined,
            size: 22,
            color: _textOnArtwork,
            onPressed: _toggleLyric,
          ),
          _buildMoreMenu(palette, sleepTimerMinutes),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _buildMoreMenu(
    LpPalette palette,
    int? sleepTimerMinutes,
  ) {
    return PopupMenuButton<_PlayerMenuAction>(
      padding: EdgeInsets.zero,
      tooltip: '更多',
      color: palette.sheet,
      onSelected: (action) {
        switch (action) {
          case _PlayerMenuAction.queue:
            showPlayQueueSheet(context);
            break;
          case _PlayerMenuAction.sleepTimer:
            _showSleepTimerDialog(context);
            break;
          case _PlayerMenuAction.equalizer:
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const EqualizerScreen(),
              ),
            );
            break;
          case _PlayerMenuAction.lyricStyle:
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const LyricStyleScreen(),
              ),
            );
            break;
        }
      },
      itemBuilder: (context) => [
        _menuItem(
          palette,
          _PlayerMenuAction.queue,
          Icons.playlist_play_rounded,
          '播放队列',
        ),
        _menuItem(
          palette,
          _PlayerMenuAction.sleepTimer,
          Icons.timer_outlined,
          sleepTimerMinutes == null ? '定时关闭' : '定时关闭 · $sleepTimerMinutes 分钟',
        ),
        _menuItem(
          palette,
          _PlayerMenuAction.equalizer,
          Icons.graphic_eq,
          '均衡器',
        ),
        _menuItem(
          palette,
          _PlayerMenuAction.lyricStyle,
          Icons.lyrics_rounded,
          '歌词设置',
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Icon(
          Icons.more_vert,
          size: 22,
          color: _textOnArtwork,
        ),
      ),
    );
  }

  PopupMenuItem<_PlayerMenuAction> _menuItem(
    LpPalette palette,
    _PlayerMenuAction action,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<_PlayerMenuAction>(
      value: action,
      child: Row(
        children: [
          Icon(icon, size: 18, color: palette.textSecondary),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontSize: 14, color: palette.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactLyric(LpPalette palette) {
    return Consumer2<PlayerProvider, LyricSettingsProvider>(
      builder: (context, player, settings, child) {
        final lyric = player.lyric;
        if (lyric == null || lyric.lines.isEmpty) {
          return const SizedBox.shrink();
        }

        if (_showLyric) return const SizedBox.shrink();

        final lines = lyric.lines;
        final currentIndex = lyric.getCurrentLineIndex(player.position);
        final pairStart = currentIndex <= 0 ? 0 : (currentIndex ~/ 2) * 2;
        if (pairStart >= lines.length) {
          return const SizedBox.shrink();
        }

        final currentColor = settings.currentColor ?? palette.accent;
        final otherColor = settings.otherColor ?? _textOnArtwork;
        const fontSize = 18.0;
        final secondIndex = pairStart + 1;

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: _karaokeLine(
                  key: ValueKey('lyric-$pairStart'),
                  text: lines[pairStart].text.isEmpty
                      ? '♪'
                      : lines[pairStart].text,
                  progress: _lineProgress(player, lines, pairStart),
                  fontSize: fontSize,
                  highlight: currentColor,
                  base: otherColor.withOpacity(0.7),
                ),
              ),
              if (secondIndex < lines.length) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: _karaokeLine(
                    key: ValueKey('lyric-$secondIndex'),
                    text: lines[secondIndex].text,
                    progress: _lineProgress(player, lines, secondIndex),
                    fontSize: fontSize,
                    highlight: currentColor,
                    base: otherColor.withOpacity(0.5),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  double _lineProgress(
    PlayerProvider player,
    List<LyricLine> lines,
    int index,
  ) {
    final start = lines[index].time;
    final Duration end;
    if (index + 1 < lines.length) {
      end = lines[index + 1].time;
    } else {
      final duration = player.duration;
      end = duration != null && duration > start
          ? duration
          : start + const Duration(seconds: 4);
    }

    final span = (end - start).inMilliseconds;
    if (span <= 0) return 1.0;
    final elapsed = (player.position - start).inMilliseconds;
    return (elapsed / span).clamp(0.0, 1.0);
  }

  Widget _karaokeLine({
    required Key key,
    required String text,
    required double progress,
    required double fontSize,
    required Color highlight,
    required Color base,
  }) {
    final style = TextStyle(
      fontSize: fontSize,
      height: 1.2,
      color: LpPalette.onMedia,
    );

    return TweenAnimationBuilder<double>(
      key: key,
      tween: Tween<double>(begin: 0, end: progress),
      duration: const Duration(milliseconds: 240),
      curve: Curves.linear,
      builder: (context, value, child) {
        final filled = value.clamp(0.0, 1.0);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [highlight, highlight, base, base],
            stops: [0.0, filled, filled, 1.0],
          ).createShader(rect),
          child: child,
        );
      },
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: style,
      ),
    );
  }

  Widget _buildAlbumArt(SongModel song) {
    final palette = LpPalette.of(context);

    const double discSize = 240;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 点击封面切到歌词，长按查看当前歌曲详情
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleLyric,
            onLongPress: () => showSongDetailSheet(context, song),
            child: SizedBox(
              width: discSize,
              height: discSize,
              child: RotationTransition(
                turns: _discController,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _dividerOnArtwork,
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: LpPalette.mediaScrim.withOpacity(0.3),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: LpArtworkBox(
                          path: song.path,
                          size: discSize,
                          radius: discSize / 2,
                          fallbackIcon: Icons.music_note_rounded,
                        ),
                      ),
                    ),
                    Container(
                      width: discSize * 0.26,
                      height: discSize * 0.26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LpPalette.mediaScrim.withOpacity(0.28),
                        border: Border.all(
                          color: LpPalette.onMedia.withOpacity(0.18),
                          width: 1,
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: discSize * 0.07,
                          height: discSize * 0.07,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.accent,
                            boxShadow: [
                              BoxShadow(
                                color: palette.accent.withOpacity(0.5),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 64),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Selector<PlayerProvider, bool>(
              selector: (_, player) => player.isPlaying,
              builder: (context, isPlaying, child) => LpSpectrumBars(
                isPlaying: isPlaying,
                color: palette.accent,
                height: 72,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(LpPalette palette) {
    return Consumer<PlayerProvider>(
      builder: (context, player, child) {
        final duration = player.duration ?? Duration.zero;
        final max = duration.inMilliseconds.toDouble();

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Column(
            children: [
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 2,
                  activeTrackColor: palette.accent,
                  inactiveTrackColor: _dividerOnArtwork,
                  thumbColor: palette.accent,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 5),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 12),
                  overlayColor: palette.accent.withOpacity(0.25),
                ),
                child: Slider(
                  value: max > 0
                      ? player.position.inMilliseconds
                          .clamp(0, max.toInt())
                          .toDouble()
                      : 0,
                  max: max > 0 ? max : 1,
                  onChanged: (value) {
                    player.seek(Duration(milliseconds: value.toInt()));
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatDuration(player.position),
                      style: const TextStyle(
                        fontSize: 11,
                        color: _textOnArtworkSecondary,
                      ),
                    ),
                    Text(
                      _formatDuration(duration),
                      style: const TextStyle(
                        fontSize: 11,
                        color: _textOnArtworkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildControls(LpPalette palette) {
    return Consumer<PlayerProvider>(
      builder: (context, player, child) {
        final song = player.currentSong;
        if (song == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              LpIconButton(
                icon: _playModeIcon(player.playMode),
                size: 22,
                color: _textOnArtworkSecondary,
                onPressed: () => player.togglePlayMode(),
              ),
              LpIconButton(
                icon: Icons.skip_previous,
                size: 32,
                color: _textOnArtwork,
                onPressed: () => _playPreviousWithHint(player),
              ),
              InkResponse(
                onTap: () => player.togglePlayPause(),
                radius: 44,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    player.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 46,
                    color: _textOnArtwork,
                  ),
                ),
              ),
              LpIconButton(
                icon: Icons.skip_next,
                size: 32,
                color: _textOnArtwork,
                onPressed: () => _playNextWithHint(player),
              ),
              Consumer<PlaylistProvider>(
                builder: (context, playlistProvider, child) {
                  final isFavorite =
                      playlistProvider.favoriteIds.contains(song.id);
                  return LpIconButton(
                    icon: isFavorite ? Icons.favorite : Icons.favorite_border,
                    size: 22,
                    color:
                        isFavorite ? palette.favorite : _textOnArtworkSecondary,
                    onPressed: () => playlistProvider.toggleFavorite(song),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _playNextWithHint(PlayerProvider player) async {
    final advanced = await player.playNext();
    if (advanced || !mounted) return;
    LpToast.show(context, '已经是最后一首了');
  }

  Future<void> _playPreviousWithHint(PlayerProvider player) async {
    final moved = await player.playPrevious();
    if (moved || !mounted) return;
    LpToast.show(context, '已经是第一首了');
  }

  IconData _playModeIcon(PlayMode playMode) {
    switch (playMode) {
      case PlayMode.sequential:
        return Icons.format_list_numbered_rtl;
      case PlayMode.loop:
        return Icons.repeat;
      case PlayMode.repeatOne:
        return Icons.repeat_one;
      case PlayMode.shuffle:
        return Icons.shuffle;
    }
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

  void _showSleepTimerDialog(BuildContext context) {
    final player = context.read<PlayerProvider>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('定时关闭'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<int?>(
              dense: true,
              title: const Text('关闭'),
              value: null,
              groupValue: player.sleepTimerMinutes,
              onChanged: (v) {
                player.cancelSleepTimer();
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<int?>(
              dense: true,
              title: const Text('15分钟后'),
              value: 15,
              groupValue: player.sleepTimerMinutes,
              onChanged: (v) {
                player.startSleepTimer(v!);
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<int?>(
              dense: true,
              title: const Text('30分钟后'),
              value: 30,
              groupValue: player.sleepTimerMinutes,
              onChanged: (v) {
                player.startSleepTimer(v!);
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<int?>(
              dense: true,
              title: const Text('45分钟后'),
              value: 45,
              groupValue: player.sleepTimerMinutes,
              onChanged: (v) {
                player.startSleepTimer(v!);
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<int?>(
              dense: true,
              title: const Text('60分钟后'),
              value: 60,
              groupValue: player.sleepTimerMinutes,
              onChanged: (v) {
                player.startSleepTimer(v!);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _discPlayer?.removeListener(_handlePlayerChange);
    _discController.dispose();
    super.dispose();
  }
}
