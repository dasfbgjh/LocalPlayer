import 'package:flutter/material.dart';

import 'lp_style.dart';
import 'mini_player.dart';

typedef LpSearchBodyBuilder = Widget Function(
  BuildContext context,
  String? query,
);

class LpSearchPage extends StatefulWidget {
  const LpSearchPage({
    super.key,
    required this.title,
    required this.searchHint,
    required this.bodyBuilder,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final String searchHint;
  final List<Widget> actions;
  final LpSearchBodyBuilder bodyBuilder;

  @override
  State<LpSearchPage> createState() => _LpSearchPageState();
}

class _LpSearchPageState extends State<LpSearchPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchController.clear();
        _query = '';
      }
    });
    if (_searching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocus.requestFocus();
        }
      });
    }
  }

  void _clearQuery() {
    _searchController.clear();
    setState(() => _query = '');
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
              title: widget.title,
              subtitle: widget.subtitle,
              onBack: () => Navigator.of(context).pop(),
              actions: [
                ...widget.actions,
                LpIconButton(
                  icon: _searching ? Icons.close : Icons.search,
                  size: 21,
                  onPressed: _toggleSearch,
                ),
                const SizedBox(width: 4),
              ],
            ),
            if (_searching) _buildSearchField(palette),
            Expanded(
              child: _searching && _query.isEmpty
                  ? LpEmptyState(
                      icon: Icons.search,
                      message: '输入关键词',
                      hint: widget.searchHint,
                    )
                  : widget.bodyBuilder(context, _searching ? _query : null),
            ),
            const LpMiniPlayerBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField(LpPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: palette.glass,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: palette.divider, width: 0.8),
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            Icon(Icons.search, size: 18, color: palette.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                style: TextStyle(fontSize: 14, color: palette.textPrimary),
                cursorColor: palette.accent,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: widget.searchHint,
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            if (_query.isNotEmpty)
              LpIconButton(
                icon: Icons.cancel,
                size: 16,
                color: palette.textSecondary,
                onPressed: _clearQuery,
              ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
