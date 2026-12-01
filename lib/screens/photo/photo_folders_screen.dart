import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/photo_model.dart';
import '../../providers/photo_library_provider.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import 'photo_scan_paths_screen.dart';
import 'photos_screen.dart';

// 图片文件夹列表，按文件夹查看全部图片
class PhotoFoldersScreen extends StatelessWidget {
  const PhotoFoldersScreen({super.key});

  static const double _rowHeight = 68;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<PhotoLibraryProvider>();
    final folders = library.folders;

    return LpSearchPage(
      title: '文件夹',
      subtitle: '共 ${folders.length} 个文件夹',
      searchHint: '搜索文件夹',
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PhotoLibraryProvider library,
    String? query,
  ) {
    if (!library.hasPermission && library.photos.isEmpty) {
      return const LpEmptyState(
        icon: Icons.lock_outline,
        message: '需要文件访问权限',
        hint: '授权后才能读取文件夹',
      );
    }

    if (library.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final groups = library.folders.entries
        .map((entry) => _PhotoFolderGroup(
              path: entry.key,
              photos: entry.value,
            ))
        .toList()
      ..sort((a, b) => PinyinUtils.compare(a.name, b.name));

    if (groups.isEmpty) {
      return _buildEmptyView(context);
    }

    final lowerQuery = query?.toLowerCase();
    final visible = query == null
        ? groups
        : groups
            .where((group) =>
                PinyinUtils.matches(group.name, lowerQuery!) ||
                group.path.toLowerCase().contains(lowerQuery))
            .toList();

    if (visible.isEmpty) {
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
              ? '共 ${visible.length} 个文件夹'
              : '搜索结果 · ${visible.length} 个',
        ),
        Expanded(
          child: LpAlphabetIndexList<_PhotoFolderGroup>(
            items: visible,
            rowHeight: _rowHeight,
            letterOf: (group) => PinyinUtils.indexLetter(group.name),
            itemBuilder: (context, index, group) => LpSectionTile(
              icon: Icons.folder,
              title: group.name,
              subtitle: '${group.photos.length} 张图片 · ${group.path}',
              height: _rowHeight,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PhotosScreen(
                    title: group.name,
                    subtitle: group.path,
                    photos: group.photos,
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
            Icon(Icons.folder_open, size: 56, color: palette.textSecondary),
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
                    builder: (_) => const PhotoScanPathsScreen(),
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

class _PhotoFolderGroup {
  const _PhotoFolderGroup({required this.path, required this.photos});

  final String path;
  final List<PhotoModel> photos;

  String get name {
    final parts = path.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }
}
