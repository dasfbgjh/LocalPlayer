import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/music_library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import '../services/music_download_service.dart';
import 'lp_style.dart';
import 'lp_toast.dart';
import 'song_detail_sheet.dart';

// 歌曲操作菜单与批量操作的统一封装。
// 各音乐列表页（歌曲、收藏、歌单、最近播放、下载管理）共用同一套菜单结构，
// 页面只需通过 SongOption / SongBatchAction 的工厂方法追加自己的操作。
// 单首菜单：添加到歌单 + 加入播放队列 + 详情 为公共项，其余按场景追加。
// 批量操作：歌单 + 队列 + 黑名单 为公共项，其余同样按场景追加。

// 单首歌曲菜单项
class SongOption {
  const SongOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final Future<void> Function(BuildContext context, SongModel song) onTap;
  final bool danger;

  // 从「我的最爱」中移除
  factory SongOption.removeFavorite() {
    return SongOption(
      icon: Icons.favorite_border,
      label: '从我喜欢中移除',
      danger: true,
      onTap: (context, song) async {
        await context.read<PlaylistProvider>().removeFavorite(song.id);
        if (!context.mounted) return;
        LpToast.show(context, '已从我喜欢中移除');
      },
    );
  }

  // 从指定歌单中移除
  factory SongOption.removeFromPlaylist(String playlistId) {
    return SongOption(
      icon: Icons.remove_circle_outline,
      label: '从歌单移除',
      danger: true,
      onTap: (context, song) async {
        await context
            .read<PlaylistProvider>()
            .removeSongFromPlaylist(playlistId, song.id);
        if (!context.mounted) return;
        LpToast.show(context, '已从歌单移除');
      },
    );
  }

  // 移入黑名单，本地音乐库不再展示
  factory SongOption.blacklist() {
    return SongOption(
      icon: Icons.block,
      label: '移入黑名单',
      onTap: (context, song) async {
        await context.read<MusicLibraryProvider>().addToBlacklist(song);
        if (!context.mounted) return;
        LpToast.show(context, '已移入黑名单');
      },
    );
  }

  // 删除已下载的音频文件，确认后再执行，onDeleted 由页面负责刷新列表
  factory SongOption.deleteDownloaded(
    Future<void> Function(SongModel song) onDeleted,
  ) {
    return SongOption(
      icon: Icons.delete_outline,
      label: '删除文件',
      danger: true,
      onTap: (context, song) async {
        final confirmed = await _confirmDelete(
          context,
          '删除文件',
          '将从本地删除《${song.title}》，此操作不可恢复。',
        );
        if (!confirmed) return;
        await onDeleted(song);
      },
    );
  }
}

// 批量操作项，回调拿到当前选中的歌曲
class LpBatchAction {
  const LpBatchAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final Future<void> Function(BuildContext context, List<SongModel> songs)
      onTap;
  final bool danger;
}

// 批量操作工厂，公共项与各页面专属项都从这里取，保证文案与行为一致
class SongBatchAction {
  // 默认三项，所有启用多选的列表都会展示
  static List<LpBatchAction> defaults() {
    return <LpBatchAction>[
      addToPlaylist(),
      addToQueue(),
      blacklist(),
    ];
  }

  static LpBatchAction addToPlaylist() {
    return LpBatchAction(
      icon: Icons.playlist_add,
      label: '歌单',
      onTap: (context, songs) async {
        final playlistProvider = context.read<PlaylistProvider>();
        final palette = LpPalette.of(context);
        final playlists = playlistProvider.playlists;

        final picked = await showDialog<PlaylistTarget>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('添加到歌单'),
            content: SizedBox(
              width: double.maxFinite,
              child: playlists.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('暂无歌单'),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              leading: const Icon(Icons.queue_music),
                              title: Text(playlist.name),
                              subtitle: Text('${playlist.songs.length} 首'),
                              onTap: () => Navigator.pop(
                                ctx,
                                PlaylistTarget(playlist.id, playlist.name),
                              ),
                            ),
                            if (index != playlists.length - 1)
                              Divider(height: 1, color: palette.divider),
                          ],
                        );
                      },
                    ),
            ),
          ),
        );
        if (picked == null) return;

        final added =
            await playlistProvider.addSongsToPlaylist(picked.id, songs);
        if (!context.mounted) return;
        LpToast.show(
          context,
          added == 0
              ? '所选歌曲已在「${picked.name}」中'
              : '已添加 $added 首到「${picked.name}」',
        );
      },
    );
  }

  static LpBatchAction addToQueue() {
    return LpBatchAction(
      icon: Icons.playlist_play_rounded,
      label: '队列',
      onTap: (context, songs) async {
        await context.read<PlayerProvider>().addAllToQueue(songs);
        if (!context.mounted) return;
        LpToast.show(context, '已添加 ${songs.length} 首到播放队列');
      },
    );
  }

  static LpBatchAction blacklist() {
    return LpBatchAction(
      icon: Icons.block,
      label: '黑名单',
      onTap: (context, songs) async {
        await context.read<MusicLibraryProvider>().addManyToBlacklist(songs);
        if (!context.mounted) return;
        LpToast.show(context, '已移入黑名单 ${songs.length} 首');
      },
    );
  }

  // 取消收藏
  static LpBatchAction removeFavorite() {
    return LpBatchAction(
      icon: Icons.favorite_border,
      label: '取消收藏',
      danger: true,
      onTap: (context, songs) async {
        await context
            .read<PlaylistProvider>()
            .removeFavorites(songs.map((song) => song.id));
        if (!context.mounted) return;
        LpToast.show(context, '已取消收藏 ${songs.length} 首');
      },
    );
  }

  // 从指定歌单移除
  static LpBatchAction removeFromPlaylist(String playlistId) {
    return LpBatchAction(
      icon: Icons.remove_circle_outline,
      label: '移出歌单',
      danger: true,
      onTap: (context, songs) async {
        await context.read<PlaylistProvider>().removeSongsFromPlaylist(
              playlistId,
              songs.map((song) => song.id).toSet(),
            );
        if (!context.mounted) return;
        LpToast.show(context, '已从歌单移除 ${songs.length} 首');
      },
    );
  }

  // 批量删除已下载的文件，onDeleted 由页面负责刷新列表
  static LpBatchAction deleteDownloaded(
    Future<void> Function(List<SongModel> songs) onDeleted,
  ) {
    return LpBatchAction(
      icon: Icons.delete_outline,
      label: '删除文件',
      danger: true,
      onTap: (context, songs) async {
        final confirmed = await _confirmDelete(
          context,
          '删除文件',
          '将从本地删除 ${songs.length} 首已下载的音乐，此操作不可恢复。',
        );
        if (!confirmed) return;
        await onDeleted(songs);
      },
    );
  }
}

// 歌单选择结果，携带 id 与名称便于提示文案
class PlaylistTarget {
  const PlaylistTarget(this.id, this.name);

  final String id;
  final String name;
}

// 单首歌曲的操作菜单，extras 追加页面专属项，addToPlaylist 可按场景隐藏
Future<void> showSongOptionsSheet(
  BuildContext context,
  SongModel song, {
  bool addToPlaylist = true,
  List<SongOption> extras = const <SongOption>[],
}) {
  return showModalBottomSheet<void>(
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
          if (addToPlaylist)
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
          for (final option in extras)
            ListTile(
              leading: Icon(
                option.icon,
                color: option.danger ? LpPalette.of(context).danger : null,
              ),
              title: Text(
                option.label,
                style: option.danger
                    ? TextStyle(color: LpPalette.of(context).danger)
                    : null,
              ),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(option.onTap(context, song));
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

// 删除类操作不可撤销，统一先确认再执行
Future<bool> _confirmDelete(
  BuildContext context,
  String title,
  String message,
) async {
  final palette = LpPalette.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(
        message,
        style: TextStyle(fontSize: 13, color: palette.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            '取消',
            style: TextStyle(color: palette.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('删除', style: TextStyle(color: palette.danger)),
        ),
      ],
    ),
  );
  return result ?? false;
}

// 批量删除下载文件，逐首删除音频与同名歌词
Future<int> deleteDownloadedSongs(List<SongModel> songs) async {
  var deleted = 0;
  for (final song in songs) {
    try {
      await MusicDownloadService.deleteSong(song);
      deleted++;
    } catch (_) {
      // 单首失败不影响其余文件继续删除
    }
  }
  return deleted;
}
