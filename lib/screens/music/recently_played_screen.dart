import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/song_detail_sheet.dart';

class RecentlyPlayedScreen extends StatefulWidget {
  const RecentlyPlayedScreen({super.key});

  @override
  State<RecentlyPlayedScreen> createState() => _RecentlyPlayedScreenState();
}

class _RecentlyPlayedScreenState extends State<RecentlyPlayedScreen> {
  // 记录本身自带时间顺序，所以不读取持久化的排序设置，仅用于搜索匹配
  final SongSortController _sort = SongSortController();

  @override
  void dispose() {
    _sort.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 记录列表每次变化都会换成新实例，select 只在这时重建，
    // 避免播放进度每秒刷新导致整页重建
    final songs = context.select<PlayerProvider, List<SongModel>>(
      (player) => player.recentSongs,
    );
    final playlistProvider = context.watch<PlaylistProvider>();

    return LpSearchPage(
      title: '最近播放',
      subtitle: '${songs.length} 首歌曲',
      searchHint: '搜索歌曲、歌手、专辑',
      bodyBuilder: (context, query) {
        if (songs.isEmpty) {
          return const LpEmptyState(
            icon: Icons.history,
            hint: '播放过的歌曲会记录在这里',
            message: '还没有播放记录',
          );
        }

        return LpSongListView(
          songs: songs,
          controller: _sort,
          query: query,
          preserveOrder: true,
          favoriteIds: playlistProvider.favoriteIds,
          onFavoriteTap: (song) => playlistProvider.toggleFavorite(song),
          onMoreTap: (song) => _showSongOptions(context, song),
          enableSelection: true,
        );
      },
    );
  }

  void _showSongOptions(BuildContext context, SongModel song) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('添加到歌单'),
              onTap: () {
                Navigator.pop(ctx);
                _showAddToPlaylistDialog(context, song);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('加入播放队列'),
              onTap: () {
                context.read<PlayerProvider>().addToQueue(song);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已添加到播放队列')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('详情'),
              onTap: () {
                Navigator.pop(ctx);
                showSongDetailSheet(context, song);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, SongModel song) {
    final playlistProvider = context.read<PlaylistProvider>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加到歌单'),
        content: SizedBox(
          width: double.maxFinite,
          child: playlistProvider.playlists.isEmpty
              ? const Text('暂无歌单')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: playlistProvider.playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlistProvider.playlists[index];
                    return ListTile(
                      title: Text(playlist.name),
                      subtitle: Text('${playlist.songs.length} 首'),
                      onTap: () {
                        playlistProvider.addSongToPlaylist(playlist.id, song);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已添加到 ${playlist.name}')),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
