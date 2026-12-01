import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/photo_model.dart';
import '../../providers/photo_library_provider.dart';
import '../../services/photo_view_mode_service.dart';
import '../../utils/pinyin_utils.dart';
import '../../widgets/alphabet_index_list.dart';
import '../../widgets/lp_search_page.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import 'photo_scan_paths_screen.dart';
import 'photo_viewer_screen.dart';

// 全部图片页，支持列表/瀑布流切换、搜索与字母索引
class PhotosScreen extends StatefulWidget {
  const PhotosScreen({
    super.key,
    this.title = '全部图片',
    this.subtitle,
    this.photos,
  });

  static const double _rowHeight = 76;

  final String title;
  final String? subtitle;
  final List<PhotoModel>? photos;

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  static const int _waterfallPageSize = 60;
  static const int _waterfallColumns = 2;

  bool _waterfall = false;
  int _waterfallLimit = _waterfallPageSize;

  @override
  void initState() {
    super.initState();
    _loadViewMode();
  }

  Future<void> _loadViewMode() async {
    final saved = await PhotoViewModeService.loadWaterfall();
    if (!mounted || saved == null || saved == _waterfall) return;
    setState(() {
      _waterfall = saved;
      _waterfallLimit = _waterfallPageSize;
    });
  }

  void _toggleViewMode() {
    setState(() {
      _waterfall = !_waterfall;
      _waterfallLimit = _waterfallPageSize;
    });
    PhotoViewModeService.saveWaterfall(_waterfall);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<PhotoLibraryProvider>();
    final allPhotos = widget.photos ?? library.photos;

    return LpSearchPage(
      title: widget.title,
      subtitle: widget.subtitle ?? '共 ${allPhotos.length} 张图片',
      searchHint: '搜索图片、文件夹',
      actions: [
        LpIconButton(
          icon: _waterfall ? Icons.view_list : Icons.grid_view,
          size: 20,
          onPressed: _toggleViewMode,
        ),
        const SizedBox(width: 2),
      ],
      bodyBuilder: (context, query) => _buildBody(context, library, query),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PhotoLibraryProvider library,
    String? query,
  ) {
    final allPhotos = widget.photos ?? library.photos;

    if (widget.photos == null) {
      if (library.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      if (!library.hasPermission && allPhotos.isEmpty) {
        return _buildNoPermissionView(context);
      }

      if (allPhotos.isEmpty) {
        return _buildEmptyView(context, library);
      }
    } else if (allPhotos.isEmpty) {
      return const LpEmptyState(
        icon: Icons.photo_library_outlined,
        message: '暂无图片',
        hint: '换个文件夹试试',
      );
    }

    final visible = query == null
        ? List<PhotoModel>.from(allPhotos)
        : allPhotos.where((photo) => _matches(photo, query)).toList();
    visible.sort((a, b) => PinyinUtils.compare(a.title, b.title));

    if (visible.isEmpty) {
      return const LpEmptyState(
        icon: Icons.search_off,
        message: '没有找到相关图片',
        hint: '换个关键词试试',
      );
    }

    Widget rowBuilder(BuildContext context, int index, PhotoModel photo) {
      final missing = library.isMissingPath(photo.path);
      return _PhotoRow(
        photo: photo,
        index: index + 1,
        isMissing: missing,
        onTap: () {
          if (missing) {
            LpToast.show(context, '文件不存在，无法查看');
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PhotoViewerScreen(
                photos: visible,
                initialIndex: index,
              ),
            ),
          );
        },
      );
    }

    if (_waterfall) {
      return _buildWaterfall(context, library, visible);
    }

    if (query != null) {
      return Column(
        children: [
          LpCountBar(text: '搜索结果 · ${visible.length} 张'),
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

    return LpAlphabetIndexList<PhotoModel>(
      items: visible,
      rowHeight: PhotosScreen._rowHeight,
      letterOf: (photo) => PinyinUtils.indexLetter(photo.title),
      footer: _buildListFooter(context, visible.length),
      itemBuilder: rowBuilder,
    );
  }

  Widget _buildWaterfall(
    BuildContext context,
    PhotoLibraryProvider library,
    List<PhotoModel> photos,
  ) {
    final limited = photos.take(_waterfallLimit).toList();
    final buckets = List.generate(_waterfallColumns, (_) => <PhotoModel>[]);
    final columnHeights = List<double>.filled(_waterfallColumns, 0);

    for (final photo in limited) {
      var target = 0;
      for (var i = 1; i < _waterfallColumns; i++) {
        if (columnHeights[i] < columnHeights[target]) target = i;
      }
      buckets[target].add(photo);
      columnHeights[target] += 1 / photo.aspectRatio;
    }

    final indexOfPhoto = <String, int>{
      for (var i = 0; i < photos.length; i++) photos[i].path: i,
    };

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 320 &&
            _waterfallLimit < photos.length) {
          setState(() {
            _waterfallLimit =
                (_waterfallLimit + _waterfallPageSize) > photos.length
                    ? photos.length
                    : _waterfallLimit + _waterfallPageSize;
          });
        }
        return false;
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _waterfallColumns; i++)
                  Expanded(
                    child: Column(
                      children: [
                        for (final photo in buckets[i])
                          _buildWaterfallItem(
                            context,
                            library,
                            photos,
                            photo,
                            indexOfPhoto[photo.path] ?? 0,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            if (_waterfallLimit < photos.length)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '加载中 · 已显示 ${limited.length}/${photos.length} 张',
                  style: TextStyle(
                    fontSize: 12,
                    color: LpPalette.of(context).textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaterfallItem(
    BuildContext context,
    PhotoLibraryProvider library,
    List<PhotoModel> photos,
    PhotoModel photo,
    int index,
  ) {
    final palette = LpPalette.of(context);
    final missing = library.isMissingPath(photo.path);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: photo.aspectRatio,
          child: Material(
            color: palette.glass,
            child: InkWell(
              onTap: () {
                if (missing) {
                  LpToast.show(context, '文件不存在，无法查看');
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PhotoViewerScreen(
                      photos: photos,
                      initialIndex: index,
                    ),
                  ),
                );
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (missing)
                    Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        size: 28,
                        color: palette.textSecondary,
                      ),
                    )
                  else
                    Image.file(
                      File(photo.path),
                      fit: BoxFit.cover,
                      cacheWidth: 320,
                      gaplessPlayback: true,
                      errorBuilder: (context, error, stackTrace) => Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: 28,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            LpPalette.mediaScrim.withOpacity(0.62),
                          ],
                        ),
                      ),
                      child: Text(
                        missing ? '文件不存在' : photo.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: LpPalette.onMedia,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _matches(PhotoModel photo, String query) {
    final lowerQuery = query.toLowerCase();
    return PinyinUtils.matches(photo.title, lowerQuery) ||
        photo.folderName.toLowerCase().contains(lowerQuery) ||
        photo.folderPath.toLowerCase().contains(lowerQuery);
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
        '$count 张图片',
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
              '授权后才能扫描你添加的目录中的图片',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
            const SizedBox(height: 20),
            LpAccentButton(
              label: '获取权限',
              icon: Icons.lock_open,
              onPressed: () {
                context.read<PhotoLibraryProvider>().loadPhotos();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView(
    BuildContext context,
    PhotoLibraryProvider library,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LpEmptyState(
              icon: Icons.photo_library_outlined,
              hint: '还没有图片',
              message: library.customPaths.isEmpty
                  ? '先去添加图片扫描目录，再执行扫描'
                  : '点击下方按钮扫描你添加的目录',
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LpAccentButton(
                  label: '扫描目录',
                  icon: Icons.add,
                  expand: false,
                  height: 38,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PhotoScanPathsScreen(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                LpAccentButton(
                  label: '开始扫描',
                  icon: Icons.refresh,
                  expand: false,
                  height: 38,
                  onPressed: () => library.loadPhotos(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoRow extends StatelessWidget {
  const _PhotoRow({
    required this.photo,
    required this.index,
    required this.isMissing,
    required this.onTap,
  });

  final PhotoModel photo;
  final int index;
  final bool isMissing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: PhotosScreen._rowHeight,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.divider, width: 0.6),
            ),
          ),
          padding: const EdgeInsets.only(left: 14, right: 14),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: isMissing
                      ? Container(
                          color: palette.glass,
                          child: Icon(
                            Icons.broken_image_outlined,
                            size: 20,
                            color: palette.textSecondary,
                          ),
                        )
                      : Image.file(
                          File(photo.path),
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          cacheWidth: 168,
                          gaplessPlayback: true,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                            color: palette.glass,
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 20,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$index. ',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          TextSpan(
                            text: photo.title,
                            style: TextStyle(
                              fontSize: 15,
                              color: isMissing
                                  ? palette.textSecondary
                                  : palette.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isMissing
                          ? '文件不存在'
                          : '${photo.folderName} · ${photo.sizeFormatted}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
