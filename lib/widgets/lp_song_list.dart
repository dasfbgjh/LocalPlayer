import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../providers/music_library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import 'alphabet_index_list.dart';
import 'lp_song_sort.dart';
import 'lp_style.dart';
import 'lp_toast.dart';

// 音乐列表的公共渲染：排序 + 搜索过滤 + 字母索引 + 空结果提示
// 各页面只负责提供数据源和各自的「更多」菜单，播放队列统一用当前排序结果
// enableSelection 打开后，长按任意歌曲进入多选，可批量加入歌单 / 播放队列 / 黑名单
// extraActions 供页面追加自己的批量操作（如取消收藏、从歌单移除）
class LpSongListView extends StatefulWidget {
  const LpSongListView({
    super.key,
    required this.songs,
    required this.controller,
    required this.onMoreTap,
    this.query,
    this.favoriteIds = const <int>[],
    this.onFavoriteTap,
    this.onSongTap,
    this.rowHeight = 64,
    this.enableSelection = false,
    this.extraActions = const <LpBatchAction>[],
    this.preserveOrder = false,
  });

  final List<SongModel> songs;
  final SongSortController controller;
  final void Function(SongModel song) onMoreTap;
  final String? query;
  final List<int> favoriteIds;
  final void Function(SongModel song)? onFavoriteTap;

  // 需要自定义播放范围时传入，默认播放当前排序后的整张列表
  final void Function(SongModel song, List<SongModel> sorted, int index)?
      onSongTap;
  final double rowHeight;
  final bool enableSelection;
  final List<LpBatchAction> extraActions;

  // 保持传入顺序（如最近播放按时间倒序），不套用排序与字母索引
  final bool preserveOrder;

  @override
  State<LpSongListView> createState() => _LpSongListViewState();
}

class _LpSongListViewState extends State<LpSongListView> {
  // 多选状态以歌曲 id 记录，列表数据变化（如移入黑名单）后自动失效
  final Set<int> _selectedIds = <int>{};
  // 当前可见（已排序 + 已按搜索过滤）的歌曲 id，供「全选」只选屏幕上这批
  Set<int> _visibleIds = const <int>{};

  bool get _selecting => _selectedIds.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, child) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();
    final currentId = context.select<PlayerProvider, int?>(
      (player) => player.currentSong?.id,
    );
    final player = context.read<PlayerProvider>();

    // 数据源已不再包含的选中项（例如批量移入黑名单后）直接剔除
    if (_selecting) {
      final ids = widget.songs.map((song) => song.id).toSet();
      _selectedIds.retainWhere(ids.contains);
    }

    final sorted = widget.preserveOrder
        ? List<SongModel>.from(widget.songs)
        : widget.controller.sort(widget.songs);
    final searching = widget.query != null && widget.query!.isNotEmpty;
    final visible = searching
        ? sorted
            .where((song) => widget.controller.matches(song, widget.query!))
            .toList()
        : sorted;
    _visibleIds = visible.map((song) => song.id).toSet();

    if (visible.isEmpty) {
      const empty = LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关歌曲',
        hint: '换个关键词试试',
      );
      if (!_selecting) return empty;
      return Column(
        children: [
          const Expanded(child: empty),
          _buildSelectionBar(context),
        ],
      );
    }

    Widget rowBuilder(BuildContext context, int index, SongModel song) {
      final missing = library.isMissingPath(song.path);
      return LpSongRow(
        song: song,
        index: index + 1,
        isPlaying: currentId == song.id,
        isFavorite: widget.favoriteIds.contains(song.id),
        isMissing: missing,
        selected: _selecting ? _selectedIds.contains(song.id) : null,
        onFavoriteTap: widget.onFavoriteTap == null
            ? null
            : () => widget.onFavoriteTap!(song),
        onTap: () {
          if (_selecting) {
            _toggleSelect(song);
            return;
          }
          if (missing) {
            LpToast.show(context, '文件不存在，无法播放');
            return;
          }
          if (widget.onSongTap != null) {
            widget.onSongTap!(song, sorted, index);
            return;
          }
          player.playSongs(
            sorted,
            startIndex: sorted.indexWhere((item) => item.id == song.id),
          );
        },
        onMoreTap: () => widget.onMoreTap(song),
        onLongPress: () {
          if (widget.enableSelection) {
            _toggleSelect(song);
            return;
          }
          widget.onMoreTap(song);
        },
      );
    }

    Widget list;
    if (searching) {
      list = Column(
        children: [
          LpCountBar(text: '搜索结果 · ${visible.length} 首'),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) => rowBuilder(
                context,
                index,
                visible[index],
              ),
            ),
          ),
        ],
      );
    } else if (widget.preserveOrder) {
      list = Column(
        children: [
          LpCountBar(text: '共 ${visible.length} 首'),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) => rowBuilder(
                context,
                index,
                visible[index],
              ),
            ),
          ),
        ],
      );
    } else {
      list = LpAlphabetIndexList<SongModel>(
        items: visible,
        rowHeight: widget.rowHeight,
        letterOf: widget.controller.indexLetter,
        footer: _buildFooter(context, visible.length),
        itemBuilder: rowBuilder,
      );
    }

    if (!_selecting) return list;
    return Column(
      children: [
        Expanded(child: list),
        _buildSelectionBar(context),
      ],
    );
  }

  void _toggleSelect(SongModel song) {
    setState(() {
      if (!_selectedIds.remove(song.id)) _selectedIds.add(song.id);
    });
  }

  void _exitSelection() {
    if (_selectedIds.isEmpty) return;
    setState(() => _selectedIds.clear());
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length >= _visibleIds.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(_visibleIds);
      }
    });
  }

  List<SongModel> _selectedSongs() {
    return widget.songs
        .where((song) => _selectedIds.contains(song.id))
        .toList();
  }

  Widget _buildSelectionBar(BuildContext context) {
    final palette = LpPalette.of(context);
    final allSelected =
        _visibleIds.isNotEmpty && _selectedIds.length >= _visibleIds.length;

    // 操作项多时挤在一行会溢出，所以拆成「选择状态」和「批量操作」两行
    final actions = <Widget>[
      _SelectionAction(
        icon: Icons.playlist_add,
        label: '歌单',
        onTap: _addToPlaylist,
      ),
      _SelectionAction(
        icon: Icons.playlist_play_rounded,
        label: '队列',
        onTap: _addToQueue,
      ),
      _SelectionAction(
        icon: Icons.block,
        label: '黑名单',
        onTap: _addToBlacklist,
      ),
      for (final action in widget.extraActions)
        _SelectionAction(
          icon: action.icon,
          label: action.label,
          danger: action.danger,
          onTap: () => _runExtraAction(action),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.divider, width: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 36,
            child: Row(
              children: [
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '已选 ${_selectedIds.length} 首',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _toggleSelectAll,
                  child: Text(
                    allSelected ? '取消全选' : '全选',
                    style: TextStyle(fontSize: 13, color: palette.accent),
                  ),
                ),
                IconButton(
                  icon:
                      Icon(Icons.close, size: 20, color: palette.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: _exitSelection,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                for (final action in actions) Expanded(child: action),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addToPlaylist() async {
    final songs = _selectedSongs();
    if (songs.isEmpty) return;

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

    final added = await playlistProvider.addSongsToPlaylist(picked.id, songs);
    if (!mounted) return;
    _exitSelection();
    LpToast.show(
      context,
      added == 0 ? '所选歌曲已在「${picked.name}」中' : '已添加 $added 首到「${picked.name}」',
    );
  }

  Future<void> _addToQueue() async {
    final songs = _selectedSongs();
    if (songs.isEmpty) return;

    await context.read<PlayerProvider>().addAllToQueue(songs);
    if (!mounted) return;
    _exitSelection();
    LpToast.show(context, '已添加 ${songs.length} 首到播放队列');
  }

  Future<void> _addToBlacklist() async {
    final songs = _selectedSongs();
    if (songs.isEmpty) return;

    await context.read<MusicLibraryProvider>().addManyToBlacklist(songs);
    if (!mounted) return;
    _exitSelection();
    LpToast.show(context, '已移入黑名单 ${songs.length} 首');
  }

  // 页面自定义的批量操作由页面自己处理提示文案，这里只负责退出多选
  Future<void> _runExtraAction(LpBatchAction action) async {
    final songs = _selectedSongs();
    if (songs.isEmpty) return;

    await action.onTap(songs);
    if (!mounted) return;
    _exitSelection();
  }

  Widget _buildFooter(BuildContext context, int count) {
    final palette = LpPalette.of(context);

    return Container(
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Text(
        '$count 首歌曲',
        style: TextStyle(fontSize: 12, color: palette.textSecondary),
      ),
    );
  }
}

// 歌单选择结果，携带 id 与名称便于提示文案
class PlaylistTarget {
  const PlaylistTarget(this.id, this.name);

  final String id;
  final String name;
}

// 页面追加的批量操作，回调收到当前选中的歌曲
class LpBatchAction {
  const LpBatchAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final Future<void> Function(List<SongModel> songs) onTap;
  final bool danger;
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final color = danger ? palette.danger : null;

    // 在操作栏第二行里被 Expanded 包裹，撑满整格以便点击热区覆盖整行
    return InkResponse(
      onTap: onTap,
      radius: 28,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: color ?? palette.textPrimary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: color ?? palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
