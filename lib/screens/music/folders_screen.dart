import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/song_model.dart';
import '../../providers/music_library_provider.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import 'scan_paths_screen.dart';
import 'songs_screen.dart';

class FoldersScreen extends StatefulWidget {
  const FoldersScreen({super.key});

  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
  static const double _rowHeight = 68;

  List<_FolderGroup>? _groups;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  Future<void> _loadFolders() async {
    final folders =
        await context.read<MusicLibraryProvider>().getSongsByFolder();
    if (!mounted) return;
    setState(() {
      _groups = folders.entries
          .map((entry) => _FolderGroup(path: entry.key, songs: entry.value))
          .toList();
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<MusicLibraryProvider>();

    return LpSearchPage(
      title: '文件夹',
      subtitle: '共 ${_groups?.length ?? 0} 个文件夹',
      searchHint: '搜索文件夹',
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    MusicLibraryProvider library,
    String? query,
  ) {
    if (!library.hasPermission) {
      return const LpEmptyState(
        icon: Icons.lock_outline,
        message: '需要文件访问权限',
        hint: '授权后才能读取文件夹',
      );
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final all = _groups ?? const <_FolderGroup>[];
    if (all.isEmpty) {
      return _buildEmptyView(context);
    }

    final lowerQuery = query?.toLowerCase();
    final groups = query == null
        ? all
        : all
            .where((group) =>
                PinyinUtils.matches(group.name, lowerQuery!) ||
                group.path.toLowerCase().contains(lowerQuery))
            .toList();

    if (groups.isEmpty) {
      return const LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关文件夹',
        hint: '换个关键词试试',
      );
    }

    return Column(
      children: [
        LpCountBar(
          text: query == null
              ? '共 ${groups.length} 个文件夹'
              : '搜索结果 · ${groups.length} 个',
        ),
        Expanded(
          child: LpAlphabetIndexList<_FolderGroup>(
            items: groups,
            rowHeight: _rowHeight,
            letterOf: (group) => PinyinUtils.indexLetter(group.name),
            itemBuilder: (context, index, group) => LpSectionTile(
              icon: Icons.folder,
              title: group.name,
              subtitle: '${group.songs.length} 首 · ${group.path}',
              height: _rowHeight,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SongsScreen(
                    title: group.name,
                    subtitle: group.path,
                    songs: group.songs,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_open,
              size: 56,
              color: palette.textSecondary,
            ),
            const SizedBox(height: 18),
            Text(
              '暂无文件夹',
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              '添加扫描路径后即可按文件夹浏览',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '添加扫描路径',
              icon: Icons.add,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const ScanPathsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderGroup {
  const _FolderGroup({required this.path, required this.songs});

  final String path;
  final List<SongModel> songs;

  String get name => path.split('/').last;
}
