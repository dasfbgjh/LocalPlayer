import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/song_actions.dart';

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
          onMoreTap: (song) => showSongOptionsSheet(context, song),
          enableSelection: true,
        );
      },
    );
  }
}
