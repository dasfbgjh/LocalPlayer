import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/video_model.dart';
import '../../providers/video_library_provider.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import 'video_player_screen.dart';
import 'video_scan_paths_screen.dart';

// 全部视频列表，支持搜索与字母索引
class VideosScreen extends StatelessWidget {
  const VideosScreen({
    super.key,
    this.title = '全部视频',
    this.subtitle,
    this.videos,
  });

  static const double _rowHeight = 88;

  final String title;
  final String? subtitle;
  final List<VideoModel>? videos;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<VideoLibraryProvider>();
    final allVideos = videos ?? library.videos;

    return LpSearchPage(
      title: title,
      subtitle: subtitle ?? '共 ${allVideos.length} 个视频',
      searchHint: '搜索视频、文件夹',
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    VideoLibraryProvider library,
    String? query,
  ) {
    final allVideos = videos ?? library.videos;

    if (videos == null) {
      if (library.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      if (!library.hasPermission && allVideos.isEmpty) {
        return _buildNoPermissionView(context);
      }

      if (allVideos.isEmpty) {
        return _buildEmptyView(context, library);
      }
    } else if (allVideos.isEmpty) {
      return const LpEmptyState(
        icon: Icons.movie_outlined,
        message: '暂无视频',
        hint: '换个文件夹试试',
      );
    }

    final sorted = List<VideoModel>.from(allVideos)
      ..sort((a, b) => PinyinUtils.compare(a.title, b.title));
    final visible = query == null
        ? sorted
        : sorted.where((video) => _matches(video, query)).toList();

    if (visible.isEmpty) {
      return const LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关视频',
        hint: '换个关键词试试',
      );
    }

    Widget rowBuilder(BuildContext context, int index, VideoModel video) {
      final missing = library.isMissingPath(video.path);
      return LpVideoRow(
        video: video,
        index: index + 1,
        isMissing: missing,
        onTap: () {
          if (missing) {
            LpToast.show(context, '文件不存在，无法播放');
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => VideoPlayerScreen(
                video: video,
                playlist: sorted,
              ),
            ),
          );
        },
      );
    }

    if (query != null) {
      return Column(
        children: [
          LpCountBar(text: '搜索结果 · ${visible.length} 个'),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) =>
                  rowBuilder(context, index, visible[index]),
            ),
          ),
        ],
      );
    }

    return LpAlphabetIndexList<VideoModel>(
      items: visible,
      rowHeight: _rowHeight,
      letterOf: (video) => PinyinUtils.indexLetter(video.title),
      footer: _buildListFooter(context, visible.length),
      itemBuilder: rowBuilder,
    );
  }

  bool _matches(VideoModel video, String query) {
    final lowerQuery = query.toLowerCase();
    return PinyinUtils.matches(video.title, lowerQuery) ||
        video.folderName.toLowerCase().contains(lowerQuery) ||
        video.folderPath.toLowerCase().contains(lowerQuery);
  }

  Widget _buildListFooter(BuildContext context, int count) {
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
        '$count 个视频',
        style: TextStyle(fontSize: 12, color: palette.textSecondary),
      ),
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
            Icon(Icons.lock_outline, size: 56, color: palette.textSecondary),
            const SizedBox(height: 18),
            Text(
              '需要文件访问权限',
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              '授权后才能扫描你添加的目录中的视频',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '获取权限',
              icon: Icons.lock_open,
              onPressed: () {
                context.read<VideoLibraryProvider>().loadVideos();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView(
    BuildContext context,
    VideoLibraryProvider library,
  ) {
    final palette = LpPalette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.movie_outlined, size: 56, color: palette.textSecondary),
            const SizedBox(height: 18),
            Text(
              '暂无本地视频',
              style: TextStyle(fontSize: 15, color: palette.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              '添加扫描路径，发现手机里的视频',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '管理扫描路径',
              icon: Icons.folder_open,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const VideoScanPathsScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => library.loadVideos(),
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
