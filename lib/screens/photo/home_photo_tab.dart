import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/photo_library_provider.dart';
import '../../widgets/lp_style.dart';
import 'photo_folders_screen.dart';
import 'photo_scan_paths_screen.dart';
import 'photos_screen.dart';

class HomePhotoTab extends StatelessWidget {
  const HomePhotoTab({super.key});

  @override
  Widget build(BuildContext context) {
    final photoLibrary = context.watch<PhotoLibraryProvider>();

    if (photoLibrary.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final palette = LpPalette.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (!photoLibrary.hasPermission)
          _buildPermissionCard(palette, photoLibrary)
        else ...[
          _buildAllPhoto(context, palette, photoLibrary),
          const SizedBox(height: 12),
          LpGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                LpMenuRow(
                  icon: Icons.folder_outlined,
                  title: '文件夹',
                  subtitle: '共 ${photoLibrary.folders.length} 个文件夹',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PhotoFoldersScreen(),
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
                title: '图片扫描路径',
                subtitle: '扫描 ${photoLibrary.customPaths.length} 个 · '
                    '排除 ${photoLibrary.excludePaths.length} 个目录',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PhotoScanPathsScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionCard(
    LpPalette palette,
    PhotoLibraryProvider photoLibrary,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.photo_library_outlined,
                size: 30,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '需要读取本地图片权限',
                      style:
                          TextStyle(fontSize: 15, color: palette.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '授权后即可扫描并浏览手机中的图片',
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
            onPressed: () => photoLibrary.loadPhotos(),
          ),
        ],
      ),
    );
  }

  Widget _buildAllPhoto(
    BuildContext context,
    LpPalette palette,
    PhotoLibraryProvider photoLibrary,
  ) {
    return LpGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PhotosScreen()),
      ),
      child: Row(
        children: [
          Icon(Icons.photo_library_outlined, size: 32, color: palette.accent),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '全部图片',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '共 ${photoLibrary.photos.length} 张图片',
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
