import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/playlist_model.dart';
import '../../models/song_model.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/song_detail_sheet.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Consumer<PlaylistProvider>(
          builder: (context, playlistProvider, child) {
            final playlists = playlistProvider.playlists;
            return Column(
              children: [
                LpPageHeader(
                  title: '我的歌单',
                  subtitle: '${playlists.length} 个歌单',
                  onBack: () => Navigator.of(context).pop(),
                  actions: [
                    LpIconButton(
                      icon: Icons.add,
                      onPressed: () => _showCreatePlaylistDialog(context),
                    ),
                  ],
                ),
                ..._buildList(playlists, palette),
                const LpMiniPlayerBar(),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildList(List<PlaylistModel> playlists, LpPalette palette) {
    if (playlists.isEmpty) {
      return [
        const Expanded(
          child: LpEmptyState(
            icon: Icons.queue_music,
            hint: '点击右上角 + 新建歌单',
            message: '还没有歌单，先建一个吧',
          ),
        )
      ];
    }

    return [
      LpCountBar(text: '共 ${playlists.length} 个歌单'),
      Expanded(
        child: ListView.builder(
          itemCount: playlists.length,
          itemBuilder: (context, index) {
            return Material(
              color: Colors.transparent,
              child: _buildListItem(context, playlists[index], palette),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildListItem(
    BuildContext context,
    PlaylistModel playlist,
    LpPalette palette,
  ) {
    return InkWell(
      onTap: () => _showPlaylistSongs(context, playlist),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: palette.divider,
              width: 0.6,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.queue_music,
              size: 24,
              color: palette.accent,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${playlist.songs.length} 首歌曲',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_horiz,
                size: 20,
                color: palette.textSecondary,
              ),
              onSelected: (value) {
                if (value == 'rename') {
                  _showRenameDialog(
                    context,
                    playlist.id,
                    playlist.name,
                  );
                } else if (value == 'delete') {
                  _showDeleteConfirmDialog(
                    context,
                    playlist.id,
                    playlist.name,
                  );
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'rename',
                  child: Text('重命名'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('删除'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCreatePlaylistDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建歌单'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '歌单名称',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;

              final existed = context
                  .read<PlaylistProvider>()
                  .playlists
                  .any((playlist) => playlist.name == name);
              if (existed) {
                LpToast.show(ctx, '歌单 "$name" 已存在');
                return;
              }

              context.read<PlaylistProvider>().createPlaylist(name);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已创建歌单: $name')),
              );
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(
    BuildContext context,
    String id,
    String currentName,
  ) {
    final controller = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名歌单'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '歌单名称',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;

              if (name == currentName) {
                Navigator.pop(ctx);
                return;
              }

              final existed = context.read<PlaylistProvider>().playlists.any(
                  (playlist) => playlist.id != id && playlist.name == name);
              if (existed) {
                // SnackBar 会被弹窗遮罩压暗，这里改用 root overlay 的轻提示
                LpToast.show(ctx, '歌单 "$name" 已存在');
                return;
              }

              context.read<PlaylistProvider>().renamePlaylist(id, name);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已重命名为: $name')),
              );
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmDialog(
    BuildContext context,
    String id,
    String name,
  ) {
    final palette = LpPalette.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除歌单'),
        content: Text('确定要删除歌单 "$name" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              context.read<PlaylistProvider>().deletePlaylist(id);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已删除歌单: $name')),
              );
            },
            child: Text('删除', style: TextStyle(color: palette.danger)),
          ),
        ],
      ),
    );
  }

  void _showPlaylistSongs(BuildContext context, PlaylistModel playlist) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _PlaylistDetailScreen(playlist: playlist),
      ),
    );
  }
}

class _PlaylistDetailScreen extends StatefulWidget {
  final PlaylistModel playlist;

  const _PlaylistDetailScreen({required this.playlist});

  @override
  State<_PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<_PlaylistDetailScreen> {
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
    // 从 provider 取最新的歌单数据，移除歌曲后列表能立即刷新
    final playlist = context.watch<PlaylistProvider>().playlists.firstWhere(
          (item) => item.id == widget.playlist.id,
          orElse: () => widget.playlist,
        );

    return LpSearchPage(
      title: playlist.name,
      subtitle: '${playlist.songs.length} 首歌曲',
      searchHint: '搜索歌曲、歌手、专辑',
      actions: [LpSongSortButton(controller: _sort)],
      bodyBuilder: (context, query) {
        if (playlist.songs.isEmpty) {
          return const LpEmptyState(
            icon: Icons.music_off,
            hint: '添加歌曲',
            message: '这个歌单还是空的',
          );
        }

        return LpSongListView(
          songs: playlist.songs,
          controller: _sort,
          query: query,
          onMoreTap: (song) => _showSongOptions(context, song, playlist),
          enableSelection: true,
          extraActions: [
            LpBatchAction(
              icon: Icons.remove_circle_outline,
              label: '移出歌单',
              danger: true,
              onTap: (selected) async {
                await context.read<PlaylistProvider>().removeSongsFromPlaylist(
                      playlist.id,
                      selected.map((song) => song.id).toSet(),
                    );
                if (!context.mounted) return;
                LpToast.show(context, '已从歌单移除 ${selected.length} 首');
              },
            ),
          ],
        );
      },
    );
  }

  void _showSongOptions(
    BuildContext context,
    SongModel song,
    PlaylistModel playlist,
  ) {
    final playlistProvider = context.read<PlaylistProvider>();
    final palette = LpPalette.of(context);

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
              leading: Icon(
                Icons.remove_circle_outline,
                color: palette.danger,
              ),
              title: Text(
                '从歌单移除',
                style: TextStyle(color: palette.danger),
              ),
              onTap: () {
                playlistProvider.removeSongFromPlaylist(playlist.id, song.id);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已从歌单移除')),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
