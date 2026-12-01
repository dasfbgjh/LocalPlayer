import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/music_library_provider.dart';
import '../../widgets/lp_style.dart';
import 'scan_settings_screen.dart';

// 扫描路径管理页面（扫描目录 + 排除目录 + 黑名单）
class ScanPathsScreen extends StatefulWidget {
  const ScanPathsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<ScanPathsScreen> createState() => _ScanPathsScreenState();
}

class _ScanPathsScreenState extends State<ScanPathsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final library = context.read<MusicLibraryProvider>();
      library.loadExcludePaths();
      library.loadBlacklist();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _addPath({required bool exclude}) async {
    final selectedDirectory = await FilePicker.platform.getDirectoryPath();
    if (selectedDirectory == null || !mounted) return;

    final library = context.read<MusicLibraryProvider>();
    if (exclude) {
      await library.addExcludePath(selectedDirectory);
    } else {
      await library.addCustomPath(selectedDirectory);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          exclude
              ? '已添加排除目录: $selectedDirectory'
              : '已添加扫描目录: $selectedDirectory',
        ),
      ),
    );
  }

  Future<void> _scan() async {
    final library = context.read<MusicLibraryProvider>();
    if (library.isLoading) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const LpScanProgressDialog(
        message: '正在查找本地音频文件，扫描完成前请勿退出',
      ),
    );

    try {
      await library.loadSongs();
    } finally {
      navigator.pop();
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => LpScanResultDialog(
        message: '共找到 ${library.songs.length} 首歌曲',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '扫描路径',
              subtitle: '管理扫描目录、排除目录与黑名单',
              onBack: () => Navigator.of(context).pop(),
              actions: [
                LpAccentButton(
                  label: '扫描',
                  expand: false,
                  height: 32,
                  onPressed: _scan,
                ),
                const SizedBox(width: 6),
                LpIconButton(
                  icon: Icons.tune,
                  size: 22,
                  color: LpPalette.of(context).accent,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ScanSettingsScreen(),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, child) => LpUnderlineTabs(
                  labels: const ['扫描目录', '排除目录', '黑名单'],
                  index: _tabController.index,
                  onChanged: (index) => _tabController.animateTo(index),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPathTab(exclude: false),
                  _buildPathTab(exclude: true),
                  _buildBlacklistTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPathTab({required bool exclude}) {
    return Consumer<MusicLibraryProvider>(
      builder: (context, library, child) {
        final paths = exclude ? library.excludePaths : library.customPaths;

        return Column(
          children: [
            if (paths.isEmpty)
              Expanded(
                child: LpEmptyState(
                  icon: exclude ? Icons.folder_off : Icons.folder_open,
                  hint: exclude ? '添加排除目录' : '添加扫描目录',
                  message: exclude ? '还没有排除的目录' : '还没有自定义扫描目录',
                ),
              )
            else ...[
              LpCountBar(
                text: exclude
                    ? '共 ${paths.length} 个排除目录'
                    : '共 ${paths.length} 个扫描目录',
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: paths.length,
                  itemBuilder: (context, index) {
                    final path = paths[index];
                    return LpPathTile(
                      path: path,
                      exclude: exclude,
                      onDelete: () {
                        if (exclude) {
                          library.removeExcludePath(path);
                        } else {
                          library.removeCustomPath(path);
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已删除: $path')),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: LpAccentButton(
                label: exclude ? '添加排除目录' : '添加扫描目录',
                icon: Icons.add,
                onPressed: () => _addPath(exclude: exclude),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showRestoreConfirmDialog(BuildContext context, SongModel song) {
    final palette = LpPalette.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('移出黑名单'),
        content: Text('确定要将 "${song.title}" 移出黑名单吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              context.read<MusicLibraryProvider>().removeFromBlacklist(song);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已移出黑名单: ${song.title}')),
              );
            },
            child: Text('移出', style: TextStyle(color: palette.accent)),
          ),
        ],
      ),
    );
  }

  Widget _buildBlacklistTab() {
    return Consumer<MusicLibraryProvider>(
      builder: (context, library, child) {
        final songs = library.blacklist;

        if (songs.isEmpty) {
          return const LpEmptyState(
            icon: Icons.block,
            hint: '歌曲菜单可移入黑名单',
            message: '黑名单中暂无歌曲',
          );
        }

        return Column(
          children: [
            LpCountBar(text: '共 ${songs.length} 首黑名单歌曲'),
            Expanded(
              child: ListView.builder(
                itemCount: songs.length,
                itemBuilder: (context, index) {
                  final song = songs[index];
                  return _BlacklistTile(
                    song: song,
                    onRemove: () => _showRestoreConfirmDialog(context, song),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}

class _BlacklistTile extends StatelessWidget {
  const _BlacklistTile({required this.song, required this.onRemove});

  final SongModel song;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.divider, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: palette.glassStrong,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.divider, width: 0.8),
            ),
            child: Icon(Icons.music_note, size: 22, color: palette.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: palette.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.restore,
              size: 20,
              color: palette.textSecondary,
            ),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
