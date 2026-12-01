import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/lx_source_service.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';

// 音源管理：自定义源脚本的添加、删除与选中
class LxSourcesScreen extends StatefulWidget {
  const LxSourcesScreen({super.key});

  @override
  State<LxSourcesScreen> createState() => _LxSourcesScreenState();
}

class _LxSourcesScreenState extends State<LxSourcesScreen> {
  LxSourceStore _store = const LxSourceStore();
  bool _loading = true;
  // 正在重新拉取更新的音源 id，用于在对应行显示进度并禁止重复点击
  String? _refreshingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = await LxSourceService.load();
    if (!mounted) return;
    setState(() {
      _store = store;
      _loading = false;
    });
  }

  Future<void> _addSource() async {
    final source = await Navigator.of(context).push<LxSource>(
      MaterialPageRoute(builder: (_) => const LxSourceEditorScreen()),
    );
    if (source == null || !mounted) return;

    setState(() {
      _store = LxSourceStore(
        sources: [..._store.sources, source],
        // 首个音源自动选中，后续添加不改变当前选择
        selectedId: _store.selectedId ?? source.id,
      );
    });
    await LxSourceService.save(_store);
  }

  Future<void> _deleteSource(LxSource source) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除音源'),
        content: Text('确定要删除音源 "${source.name}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      final sources = _store.sources
          .where((item) => item.id != source.id)
          .toList(growable: false);
      _store = LxSourceStore(
        sources: sources,
        selectedId: _store.selectedId == source.id ? null : _store.selectedId,
      );
    });
    await LxSourceService.save(_store);
  }

  Future<void> _selectSource(LxSource source) async {
    if (_store.selectedId == source.id) return;
    setState(() {
      _store = LxSourceStore(
        sources: _store.sources,
        selectedId: source.id,
      );
    });
    await LxSourceService.save(_store);
  }

  // 网络音源重新拉取脚本，内容有变化时替换并落盘
  Future<void> _updateSource(LxSource source) async {
    final url = source.url;
    if (url == null || _refreshingId != null) return;

    setState(() => _refreshingId = source.id);
    try {
      final code = await LxSourceService.fetchCode(url);
      if (!mounted) return;
      if (code == source.code) {
        LpToast.show(context, '音源已是最新');
        return;
      }

      setState(() {
        _store = LxSourceStore(
          sources: [
            for (final item in _store.sources)
              if (item.id == source.id) item.copyWith(code: code) else item,
          ],
          selectedId: _store.selectedId,
        );
      });
      await LxSourceService.save(_store);
      if (!mounted) return;
      LpToast.show(context, '已更新音源 ${source.name}');
    } catch (error) {
      if (!mounted) return;
      LpToast.show(context, '更新失败：${_describeError(error)}');
    } finally {
      if (mounted) setState(() => _refreshingId = null);
    }
  }

  String _describeError(Object error) {
    if (error is HttpException) return error.message;
    if (error is TimeoutException) return '请求超时';
    if (error is SocketException) return '网络连接失败';
    if (error is FormatException) return error.message.toString();
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '音源管理',
              subtitle: '选中音源后在线音乐页生效',
              onBack: () => Navigator.of(context).pop(),
              actions: [
                LpIconButton(
                  icon: Icons.add,
                  onPressed: _addSource,
                ),
                const SizedBox(width: 4),
              ],
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_store.sources.isEmpty) {
      return const LpEmptyState(
        icon: Icons.extension_outlined,
        message: '还没有音源',
        hint: '点击右上角 + 添加自定义源脚本',
      );
    }

    return Column(
      children: [
        LpCountBar(text: '共 ${_store.sources.length} 个音源'),
        Expanded(
          child: ListView.builder(
            itemCount: _store.sources.length,
            itemBuilder: (context, index) {
              final source = _store.sources[index];
              return _SourceTile(
                source: source,
                selected: source.id == _store.selectedId,
                refreshing: _refreshingId == source.id,
                onTap: () => _selectSource(source),
                onRefresh:
                    source.url == null ? null : () => _updateSource(source),
                onDelete: () => _deleteSource(source),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.source,
    required this.selected,
    required this.refreshing,
    required this.onTap,
    required this.onRefresh,
    required this.onDelete,
  });

  final LxSource source;
  final bool selected;
  final bool refreshing;
  // 仅网络音源提供更新入口，本地添加的音源为 null
  final VoidCallback? onRefresh;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    final detail = source.url == null
        ? '${source.code.length} 字符'
        : '网络音源 · ${source.code.length} 字符';
    final subtitle = selected ? '当前选中 · $detail' : detail;

    return InkWell(
      onTap: onTap,
      child: Container(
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
              child: Icon(
                selected ? Icons.radio_button_checked : Icons.extension,
                size: 22,
                color: selected ? palette.accent : palette.textSecondary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    source.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: palette.textPrimary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: selected ? palette.accent : palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (onRefresh != null)
              refreshing
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.accent,
                        ),
                      ),
                    )
                  : IconButton(
                      icon: Icon(
                        Icons.refresh,
                        size: 20,
                        color: palette.accent,
                      ),
                      tooltip: '重新拉取',
                      onPressed: onRefresh,
                    ),
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                size: 20,
                color: palette.danger,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// 添加音源：手动输入脚本、从系统文件导入，或从网络链接拉取后填充到编辑框
class LxSourceEditorScreen extends StatefulWidget {
  const LxSourceEditorScreen({super.key});

  @override
  State<LxSourceEditorScreen> createState() => _LxSourceEditorScreenState();
}

class _LxSourceEditorScreenState extends State<LxSourceEditorScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  String? _importedFile;
  // 成功拉取过的链接，保存时写入音源，供列表页重新拉取更新
  String? _sourceUrl;
  bool _fetching = false;
  String? _hint;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  // 网络链接拉取：下载脚本后填入编辑框，并记录来源地址
  Future<void> _fetchFromUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _hint = '请先填写网络链接');
      return;
    }

    setState(() {
      _fetching = true;
      _hint = null;
    });

    try {
      final text = await LxSourceService.fetchCode(url);
      if (!mounted) return;
      setState(() {
        _codeController.text = text;
        _sourceUrl = url;
        _importedFile = null;
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = LxSourceService.guessName(text);
        }
      });
      if (!text.contains('lx')) {
        LpToast.show(context, '链接内容可能不是自定义源脚本');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _hint = '拉取失败：${_describeError(error)}');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  String _describeError(Object error) {
    if (error is HttpException) return error.message;
    if (error is TimeoutException) return '请求超时';
    if (error is SocketException) return '网络连接失败';
    if (error is FormatException) return error.message.toString();
    return error.toString();
  }

  // 系统文件选择：读取文本后填入编辑框，便于导入后再确认或修改
  Future<void> _importFromFile() async {
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
    } catch (_) {
      if (!mounted) return;
      LpToast.show(context, '打开文件选择器失败');
      return;
    }

    final files = result?.files ?? const <PlatformFile>[];
    if (files.isEmpty) return;
    final file = files.first;

    String? content;
    try {
      if (file.bytes != null) {
        content = utf8.decode(file.bytes!, allowMalformed: true);
      } else if (file.path != null) {
        content = await File(file.path!).readAsString();
      }
    } catch (_) {
      content = null;
    }

    if (!mounted) return;
    if (content == null || content.trim().isEmpty) {
      LpToast.show(context, '文件读取失败或内容为空');
      return;
    }

    final text = content;
    setState(() {
      _codeController.text = text;
      _importedFile = file.name;
      // 文件导入的脚本没有来源地址，避免更新时被网络内容覆盖
      _sourceUrl = null;
      _hint = null;
      if (_nameController.text.trim().isEmpty) {
        _nameController.text = LxSourceService.guessName(text);
      }
    });

    if (!text.contains('lx')) {
      LpToast.show(context, '文件内容可能不是自定义源脚本');
    }
  }

  void _submit() {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _hint = '请粘贴脚本内容、从文件导入或从网络链接拉取');
      return;
    }

    final name = _nameController.text.trim();
    Navigator.pop(
      context,
      LxSource(
        id: LxSourceService.newId(),
        name: name.isEmpty ? LxSourceService.guessName(code) : name,
        code: code,
        url: _sourceUrl,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '添加音源',
              subtitle: '手动输入、文件导入或网络链接拉取',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: '名称（留空自动识别）',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _urlController,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              labelText: '网络链接（可选）',
                              hintText: 'https://...',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: _fetching ? null : _fetchFromUrl,
                          icon: _fetching
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.cloud_download_outlined,
                                  size: 18,
                                ),
                          label: const Text('拉取'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _importedFile != null
                                ? '音源脚本 · 来自 ${_importedFile!}'
                                : _sourceUrl != null
                                    ? '音源脚本 · 来自网络链接'
                                    : '音源脚本',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: _hint == null
                                  ? palette.textSecondary
                                  : palette.danger,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _importFromFile,
                          icon: const Icon(Icons.folder_open, size: 18),
                          label: const Text('从文件导入'),
                        ),
                      ],
                    ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: palette.glassStrong,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _hint == null
                                ? palette.divider
                                : palette.danger,
                            width: 0.8,
                          ),
                        ),
                        child: TextField(
                          controller: _codeController,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            height: 1.5,
                            color: palette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.all(12),
                            hintText: '粘贴自定义源脚本内容',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_hint != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _hint!,
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.danger,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: LpAccentButton(
                        label: '保存',
                        icon: Icons.check,
                        onPressed: _submit,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
