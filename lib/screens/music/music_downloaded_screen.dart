import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/playlist_provider.dart';
import '../../services/music_download_service.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_song_list.dart';
import '../../widgets/lp_song_sort.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import '../../widgets/song_actions.dart';

// 下载管理：列出在线音乐下载目录里已落盘的音乐，复用歌曲列表与操作菜单
class MusicDownloadedScreen extends StatefulWidget {
  const MusicDownloadedScreen({super.key});

  @override
  State<MusicDownloadedScreen> createState() => _MusicDownloadedScreenState();
}

class _MusicDownloadedScreenState extends State<MusicDownloadedScreen> {
  // 文件按下载时间倒序排列，不套用持久化的排序设置，仅用于搜索匹配
  final SongSortController _sort = SongSortController();
  List<SongModel>? _songs;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sort.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _songs = null;
      _error = null;
    });

    try {
      final songs = await MusicDownloadService.listSongs();
      if (!mounted) return;
      setState(() => _songs = songs);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '读取下载目录失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = _songs;

    return LpSearchPage(
      title: '下载管理',
      subtitle: songs == null ? '正在读取下载目录…' : '共 ${songs.length} 首歌曲',
      searchHint: '搜索歌曲、歌手、专辑',
      actions: [
        LpIconButton(
          icon: Icons.refresh,
          onPressed: _load,
        ),
      ],
      bodyBuilder: (context, query) => _buildBody(context, query),
    );
  }

  Widget _buildBody(BuildContext context, String? query) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LpEmptyState(
              icon: Icons.folder_off_outlined,
              message: _error!,
              hint: '请确认应用有文件访问权限',
            ),
            TextButton(
              onPressed: _load,
              child: Text(
                '重试',
                style: TextStyle(color: LpPalette.of(context).accent),
              ),
            ),
          ],
        ),
      );
    }

    final songs = _songs;
    if (songs == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (songs.isEmpty) {
      return const LpEmptyState(
        icon: Icons.download_done,
        message: '还没有下载的音乐',
        hint: '在在线音乐页点歌曲右侧的 ↓ 选择音质即可下载',
      );
    }

    final playlistProvider = context.watch<PlaylistProvider>();

    return LpSongListView(
      songs: songs,
      controller: _sort,
      query: query,
      preserveOrder: true,
      favoriteIds: playlistProvider.favoriteIds,
      onFavoriteTap: (song) => playlistProvider.toggleFavorite(song),
      onMoreTap: (song) => showSongOptionsSheet(
        context,
        song,
        extras: [
          SongOption.blacklist(),
          SongOption.deleteDownloaded(_delete),
        ],
      ),
      enableSelection: true,
      extraActions: [SongBatchAction.deleteDownloaded(_deleteMany)],
    );
  }

  Future<void> _delete(SongModel song) async {
    try {
      await MusicDownloadService.deleteSong(song);
    } catch (_) {
      if (!mounted) return;
      LpToast.show(context, '删除失败，请检查文件权限');
      return;
    }

    if (!mounted) return;
    setState(() {
      _songs = _songs
          ?.where((item) => item.path != song.path)
          .toList(growable: false);
    });
    LpToast.show(context, '已删除《${song.title}》');
  }

  Future<void> _deleteMany(List<SongModel> songs) async {
    final deleted = await deleteDownloadedSongs(songs);
    if (!mounted) return;

    final removedPaths = songs.map((song) => song.path).toSet();
    setState(() {
      _songs = _songs
          ?.where((item) => !removedPaths.contains(item.path))
          .toList(growable: false);
    });
    LpToast.show(
      context,
      deleted == songs.length
          ? '已删除 $deleted 首'
          : '已删除 $deleted 首，${songs.length - deleted} 首删除失败',
    );
  }
}
