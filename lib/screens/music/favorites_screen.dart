import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/music_library_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/song_actions.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final SongSortController _sort = SongSortController();

  @override
  void initState() {
    super.initState();
    _sort.load();
  }

  @override
  void dispose() {
    _sort.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider>();
    final songs = _favoriteSongs(library, playlistProvider);

    return LpSearchPage(
      title: '我的最爱',
      subtitle: '${songs.length} 首歌曲',
      searchHint: '搜索歌曲、歌手、专辑',
      actions: [LpSongSortButton(controller: _sort)],
      bodyBuilder: (context, query) {
        if (songs.isEmpty) {
          return const LpEmptyState(
            icon: Icons.favorite_border,
            hint: '点 ♡ 收藏',
            message: '一首歌都木有哦～～',
          );
        }

        return LpSongListView(
          songs: songs,
          controller: _sort,
          query: query,
          favoriteIds: playlistProvider.favoriteIds,
          onFavoriteTap: (song) => playlistProvider.removeFavorite(song.id),
          onMoreTap: (song) => showSongOptionsSheet(
            context,
            song,
            extras: [SongOption.removeFavorite()],
          ),
          enableSelection: true,
          extraActions: [SongBatchAction.removeFavorite()],
        );
      },
    );
  }

  List<SongModel> _favoriteSongs(
    MusicLibraryProvider library,
    PlaylistProvider playlistProvider,
  ) {
    final favoriteIds = playlistProvider.favoriteIds;
    return library.songs
        .where((song) => favoriteIds.contains(song.id))
        .toList();
  }
}
