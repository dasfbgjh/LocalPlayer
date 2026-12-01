import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/photo_library_provider.dart';
import '../../widgets/lp_style.dart';

// 图片扫描路径管理页面（扫描目录 + 排除目录）
class PhotoScanPathsScreen extends StatefulWidget {
  const PhotoScanPathsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<PhotoScanPathsScreen> createState() => _PhotoScanPathsScreenState();
}

class _PhotoScanPathsScreenState extends State<PhotoScanPathsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PhotoLibraryProvider>().loadExcludePaths();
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

    final library = context.read<PhotoLibraryProvider>();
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
    final library = context.read<PhotoLibraryProvider>();
    if (library.isLoading) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const LpScanProgressDialog(
        message: '正在查找本地图片文件，扫描完成前请勿退出',
      ),
    );

    try {
      await library.loadPhotos();
    } finally {
      navigator.pop();
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => LpScanResultDialog(
        message: '共找到 ${library.photos.length} 张图片',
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
              title: '图片扫描路径',
              subtitle: '管理扫描目录与排除目录',
              onBack: () => Navigator.of(context).pop(),
              actions: [
                LpAccentButton(
                  label: '扫描',
                  expand: false,
                  height: 32,
                  onPressed: _scan,
                ),
                const SizedBox(width: 6),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, child) => LpUnderlineTabs(
                  labels: const ['扫描目录', '排除目录'],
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPathTab({required bool exclude}) {
    return Consumer<PhotoLibraryProvider>(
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
}
