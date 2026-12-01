import 'package:flutter/material.dart';

import '../../models/live_channel.dart';
import '../../services/live_channel_service.dart';
import '../../widgets/lp_style.dart';
import 'live_channel_screen.dart';

// 直播频道分类列表
class LiveCategoriesScreen extends StatefulWidget {
  const LiveCategoriesScreen({super.key});

  @override
  State<LiveCategoriesScreen> createState() => _LiveCategoriesScreenState();
}

class _LiveCategoriesScreenState extends State<LiveCategoriesScreen> {
  List<LiveCategory>? _categories;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final categories = await LiveChannelService.loadCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  int get _channelCount => (_categories ?? const <LiveCategory>[])
      .fold(0, (sum, category) => sum + category.channels.length);

  @override
  Widget build(BuildContext context) {
    final categories = _categories;

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '电视直播',
              subtitle: categories == null
                  ? '正在加载频道数据'
                  : '${categories.length} 个分类 · $_channelCount 个频道',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(child: _buildBody(categories)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(List<LiveCategory>? categories) {
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LpEmptyState(
              icon: Icons.wifi_off,
              hint: '频道数据加载失败',
              message: '请检查资源文件后重试',
            ),
            const SizedBox(height: 18),
            LpAccentButton(
              label: '重新加载',
              expand: false,
              onPressed: () {
                setState(() {
                  _failed = false;
                  _categories = null;
                });
                _load();
              },
            ),
          ],
        ),
      );
    }

    if (categories == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (categories.isEmpty) {
      return const LpEmptyState(
        icon: Icons.live_tv_outlined,
        hint: '暂无直播频道',
        message: '未找到可用的频道数据',
      );
    }

    final featured = categories.where((item) => item.featured).toList();
    final local = categories.where((item) => !item.featured).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (featured.isNotEmpty) ...[
          _buildGroupLabel('精选频道'),
          _buildGroupCard(featured, Icons.tv),
          const SizedBox(height: 14),
        ],
        if (local.isNotEmpty) ...[
          _buildGroupLabel('地方频道'),
          _buildGroupCard(local, Icons.location_city),
        ],
      ],
    );
  }

  Widget _buildGroupLabel(String label) {
    final palette = LpPalette.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, color: palette.textSecondary),
      ),
    );
  }

  Widget _buildGroupCard(List<LiveCategory> categories, IconData icon) {
    return LpGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          for (final category in categories)
            LpMenuRow(
              icon: icon,
              title: category.name,
              subtitle: '${category.channels.length} 个频道',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LiveChannelScreen(category: category),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
