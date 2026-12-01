import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/music_library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import '../../widgets/song_detail_sheet.dart';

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
          onMoreTap: (song) => _showSongOptions(context, song),
          enableSelection: true,
          extraActions: [
            LpBatchAction(
              icon: Icons.favorite_border,
              label: '取消收藏',
              danger: true,
              onTap: (selected) async {
                await playlistProvider
                    .removeFavorites(selected.map((song) => song.id));
                if (!context.mounted) return;
                LpToast.show(context, '已取消收藏 ${selected.length} 首');
              },
            ),
          ],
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

  void _showSongOptions(BuildContext context, SongModel song) {
    final playlistProvider = context.read<PlaylistProvider>();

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
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('从我喜欢中移除'),
              onTap: () {
                playlistProvider.removeFavorite(song.id);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已从我喜欢中移除')),
                );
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
