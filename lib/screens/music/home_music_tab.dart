import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:local_player/widgets/lp_toast.dart';
import 'package:provider/provider.dart';

import '../../providers/music_library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/play_queue_sheet.dart';
import 'albums_screen.dart';
import 'artists_screen.dart';
import 'equalizer_screen.dart';
import 'favorites_screen.dart';
import 'folders_screen.dart';
import 'music_downloaded_screen.dart';
import 'online_music_screen.dart';
import 'playlists_screen.dart';
import 'recently_played_screen.dart';
import 'scan_paths_screen.dart';
import 'songs_screen.dart';

class HomeMusicTab extends StatelessWidget {
  const HomeMusicTab({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();

    if (!library.hasPermission) {
      return _buildPermissionTip(context, library);
    }

    if (library.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final palette = LpPalette.of(context);
    final playlistCount = context.watch<PlaylistProvider>().playlists.length;
    // 用 select 只订阅队列长度和当前曲名，避免播放进度刷新导致整页重建
    final queueCount = context.select<PlayerProvider, int>(
      (player) => player.queue.length,
    );
    final currentTitle = context.select<PlayerProvider, String?>(
      (player) => player.currentSong?.title,
    );
    final recentCount = context.select<PlayerProvider, int>(
      (player) => player.recentSongs.length,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildAllMusicCard(context, palette, library),
        const SizedBox(height: 12),
        _buildQuickGrid(context, palette, playlistCount),
        const SizedBox(height: 12),
        _buildGroupCard(context, palette, library),
        const SizedBox(height: 12),
        LpGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              LpMenuRow(
                icon: Icons.queue_music,
                title: '播放队列',
                subtitle: queueCount == 0
                    ? '队列为空'
                    : currentTitle == null
                        ? '共 $queueCount 首'
                        : '共 $queueCount 首 · 正在播放 $currentTitle',
                onTap: () => showPlayQueueSheet(context),
              ),
              LpMenuRow(
                icon: Icons.history,
                title: '最近播放',
                subtitle: recentCount == 0 ? '暂无播放记录' : '共 $recentCount 首',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RecentlyPlayedScreen(),
                  ),
                ),
              ),
              LpMenuRow(
                icon: Icons.cloud_outlined,
                title: '在线音乐',
                subtitle: '在线搜索音乐',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const OnlineMusicScreen()),
                ),
              ),
              LpMenuRow(
                icon: Icons.download_done,
                title: '下载管理',
                subtitle: '管理已下载的音乐文件',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MusicDownloadedScreen(),
                  ),
                ),
              ),
              LpMenuRow(
                icon: Icons.graphic_eq,
                title: '均衡器',
                subtitle: '自定义音效风格',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EqualizerScreen()),
                ),
              ),
              LpMenuRow(
                icon: Icons.folder_special,
                title: '扫描路径管理',
                subtitle: '扫描 ${library.customPaths.length} 个 · '
                    '排除 ${library.excludePaths.length} 个目录',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ScanPathsScreen()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionTip(
    BuildContext context,
    MusicLibraryProvider library,
  ) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: LpGlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.library_music,
                size: 42,
                color: palette.textSecondary,
              ),
              const SizedBox(height: 14),
              Text(
                '需要文件访问权限',
                style: TextStyle(fontSize: 15, color: palette.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                '授权后可扫描你添加的目录中的音乐',
                style: TextStyle(fontSize: 11, color: palette.textSecondary),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 200,
                child: LpAccentButton(
                  label: '立即授权',
                  onPressed: () => library.loadSongs(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAllMusicCard(
    BuildContext context,
    LpPalette palette,
    MusicLibraryProvider library,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SongsScreen()),
      ),
      child: Row(
        children: [
          Icon(Icons.headphones, size: 32, color: palette.accent),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '全部音乐',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '共 ${library.songs.length} 首歌曲',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          LpIconButton(
            icon: Icons.shuffle,
            size: 22,
            color: palette.accent,
            onPressed: () => _shufflePlay(context, library),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildGroupCard(
    BuildContext context,
    LpPalette palette,
    MusicLibraryProvider library,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          LpMenuRow(
            icon: Icons.person_outline,
            title: '歌手',
            subtitle: '共 ${library.artists.length} 位歌手',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArtistsScreen()),
            ),
          ),
          LpMenuRow(
            icon: Icons.album_outlined,
            title: '专辑',
            subtitle: '共 ${library.albums.length} 张专辑',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AlbumsScreen()),
            ),
          ),
          LpMenuRow(
            icon: Icons.folder_outlined,
            title: '文件夹',
            subtitle: '按文件夹浏览歌曲',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FoldersScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickGrid(
    BuildContext context,
    LpPalette palette,
    int playlistCount,
  ) {
    return LpGlassCard(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: _buildGridCell(
              palette,
              icon: Icons.favorite_border,
              label: '我的最爱',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FavoritesScreen()),
              ),
            ),
          ),
          Container(width: 0.6, height: 74, color: palette.divider),
          Expanded(
            child: _buildGridCell(
              palette,
              icon: Icons.playlist_play_rounded,
              label: '我的歌单',
              badge: playlistCount == 0 ? null : '$playlistCount',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PlaylistsScreen()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridCell(
    LpPalette palette, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    String? badge,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 74,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: palette.accent),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (badge != null)
                    Text(
                      '$badge 个',
                      style: TextStyle(
                        fontSize: 10,
                        color: palette.textSecondary,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _shufflePlay(BuildContext context, MusicLibraryProvider library) {
    final songs = library.songs
        .where((song) => !library.isMissingPath(song.path))
        .toList();
    if (songs.isEmpty) {
      LpToast.show(context, '还没有可播放的歌曲');
      return;
    }
    final start = math.Random().nextInt(songs.length);
    LpToast.show(context, '为您点播了一首 ${songs[start].title}');
    context.read<PlayerProvider>().playSongs(songs, startIndex: start);
  }
}
