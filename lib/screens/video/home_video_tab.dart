import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/video_library_provider.dart';
import '../../widgets/lp_style.dart';
import 'live_categories_screen.dart';
import 'video_folders_screen.dart';
import 'video_scan_paths_screen.dart';
import 'videos_screen.dart';

class HomeVideoTab extends StatelessWidget {
  const HomeVideoTab({super.key});

  @override
  Widget build(BuildContext context) {
    final videoLibrary = context.watch<VideoLibraryProvider>();

    if (videoLibrary.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final palette = LpPalette.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (!videoLibrary.hasPermission)
          _buildPermissionCard(palette, videoLibrary)
        else ...[
          _buildAllVideo(context, palette, videoLibrary),
          const SizedBox(height: 12),
          LpGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                LpMenuRow(
                  icon: Icons.folder_outlined,
                  title: '文件夹',
                  subtitle: '共 ${videoLibrary.folders.length} 个文件夹',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const VideoFoldersScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        LpGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              LpMenuRow(
                icon: Icons.folder_special,
                title: '视频扫描路径',
                subtitle: '扫描 ${videoLibrary.customPaths.length} 个 · '
                    '排除 ${videoLibrary.excludePaths.length} 个目录',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const VideoScanPathsScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildTV(context, palette),
      ],
    );
  }

  Widget _buildPermissionCard(
    LpPalette palette,
    VideoLibraryProvider videoLibrary,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.video_library_outlined,
                size: 30,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '需要读取本地视频权限',
                      style:
                          TextStyle(fontSize: 15, color: palette.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '授权后即可扫描并播放手机中的视频',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LpAccentButton(
            label: '立即授权',
            onPressed: () => videoLibrary.loadVideos(),
          ),
        ],
      ),
    );
  }

  Widget _buildAllVideo(
    BuildContext context,
    LpPalette palette,
    VideoLibraryProvider videoLibrary,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const VideosScreen()),
      ),
      child: Row(
        children: [
          Icon(Icons.movie_outlined, size: 32, color: palette.accent),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '全部视频',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '共 ${videoLibrary.videos.length} 个视频',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(
              Icons.arrow_forward_ios,
              size: 14,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTV(BuildContext context, LpPalette palette) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const LiveCategoriesScreen()),
      ),
      child: Row(
        children: [
          Icon(Icons.live_tv, size: 32, color: palette.accent),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '电视直播',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '央视 · 卫视 · 地方台频道',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(
              Icons.arrow_forward_ios,
              size: 14,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
