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
import 'scan_paths_screen.dart';

class SongsScreen extends StatefulWidget {
  const SongsScreen({
    super.key,
    this.title = '全部音乐',
    this.subtitle,
    this.songs,
  });

  final String title;
  final String? subtitle;
  final List<SongModel>? songs;

  @override
  State<SongsScreen> createState() => _SongsScreenState();
}

class _SongsScreenState extends State<SongsScreen> {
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

  List<SongModel> _effectiveSongs(MusicLibraryProvider library) {
    final source = widget.songs ?? library.songs;
    if (widget.songs == null) {
      return source;
    }

    final blacklisted = library.blacklist.map((song) => song.path).toSet();
    if (blacklisted.isEmpty) {
      return source;
    }

    return source.where((song) => !blacklisted.contains(song.path)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();
    final allSongs = _effectiveSongs(library);

    return LpSearchPage(
      title: widget.title,
      subtitle: widget.subtitle ?? '共 ${allSongs.length} 首歌曲',
      searchHint: '搜索歌曲、歌手、专辑',
      actions: [LpSongSortButton(controller: _sort)],
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    MusicLibraryProvider library,
    String? query,
  ) {
    final allSongs = _effectiveSongs(library);

    if (widget.songs == null) {
      if (library.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      if (!library.hasPermission && allSongs.isEmpty) {
        return _buildNoPermissionView(context);
      }

      if (allSongs.isEmpty) {
        return _buildEmptyView(context, library);
      }
    } else if (allSongs.isEmpty) {
      return const LpEmptyState(
        icon: Icons.music_note_outlined,
        message: '暂无歌曲',
        hint: '换个分类试试',
      );
    }

    final playlistProvider = context.watch<PlaylistProvider>();

    return LpSongListView(
      songs: allSongs,
      controller: _sort,
      query: query,
      favoriteIds: playlistProvider.favoriteIds,
      onFavoriteTap: (song) => playlistProvider.toggleFavorite(song),
      onMoreTap: (song) => _showSongRowOptions(context, song),
      enableSelection: true,
    );
  }

  Widget _buildNoPermissionView(BuildContext context) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline,
              size: 56,
              color: palette.textSecondary,
            ),
            const SizedBox(height: 18),
            Text(
              '需要文件访问权限',
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              '授权后才能扫描你添加的目录中的音乐',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '获取权限',
              icon: Icons.lock_open,
              onPressed: () {
                context.read<MusicLibraryProvider>().loadSongs();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView(BuildContext context, MusicLibraryProvider library) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.music_note_outlined,
              size: 56,
              color: palette.textSecondary,
            ),
            const SizedBox(height: 18),
            Text(
              '暂无本地音乐',
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              '添加扫描路径，发现手机里的音乐',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '添加扫描路径',
              icon: Icons.folder_open,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const ScanPathsScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => library.loadSongs(),
              child: Text(
                '重新扫描',
                style: TextStyle(color: palette.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showSongRowOptions(BuildContext context, SongModel song) {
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
              _showAddToPlaylistSheet(context, song);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('加入播放队列'),
            onTap: () {
              context.read<PlayerProvider>().addToQueue(song);
              Navigator.pop(ctx);
              LpToast.show(context, '已添加到播放队列');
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
            leading: const Icon(Icons.block),
            title: const Text('移入黑名单'),
            onTap: () {
              context.read<MusicLibraryProvider>().addToBlacklist(song);
              Navigator.pop(ctx);
              LpToast.show(context, '已移入黑名单');
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

void _showAddToPlaylistSheet(BuildContext context, SongModel song) {
  final playlistProvider = context.read<PlaylistProvider>();
  final palette = LpPalette.of(context);
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('添加到歌单'),
      content: SizedBox(
        width: double.maxFinite,
        child: playlistProvider.playlists.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无歌单'),
              )
            : ListView.builder(
                shrinkWrap: true,
                itemCount: playlistProvider.playlists.length,
                itemBuilder: (context, index) {
                  final playlist = playlistProvider.playlists[index];
                  final alreadyAdded =
                      playlist.songs.any((item) => item.id == song.id);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: Icon(
                          alreadyAdded
                              ? Icons.check_circle_outline
                              : Icons.queue_music,
                          color: alreadyAdded ? palette.textSecondary : null,
                        ),
                        title: Text(
                          playlist.name,
                          style: alreadyAdded
                              ? TextStyle(color: palette.textSecondary)
                              : null,
                        ),
                        subtitle: Text('${playlist.songs.length} 首'),
                        trailing: alreadyAdded
                            ? Text(
                                '已添加',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                ),
                              )
                            : null,
                        onTap: alreadyAdded
                            ? null
                            : () {
                                playlistProvider.addSongToPlaylist(
                                    playlist.id, song);
                                Navigator.pop(ctx);
                                LpToast.show(context, '已添加到 ${playlist.name}');
                              },
                      ),
                      if (index != playlistProvider.playlists.length - 1)
                        const Divider(height: 1),
                    ],
                  );
                },
              ),
      ),
    ),
  );
}
