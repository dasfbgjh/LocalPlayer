import 'package:flutter/material.dart';

import 'lp_style.dart';

class LpAlphabetIndexList<T> extends StatefulWidget {
  const LpAlphabetIndexList({
    super.key,
    required this.items,
    required this.letterOf,
    required this.itemBuilder,
    this.rowHeight = 64,
    this.letters = defaultLetters,
    this.footer,
    this.padding,
  });

  static const List<String> defaultLetters = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
    '#',
  ];

  final List<T> items;
  final String Function(T item) letterOf;
  final Widget Function(BuildContext context, int index, T item) itemBuilder;
  final double rowHeight;
  final List<String> letters;
  final Widget? footer;
  final EdgeInsets? padding;

  @override
  State<LpAlphabetIndexList<T>> createState() => _LpAlphabetIndexListState<T>();
}

class _LpAlphabetIndexListState<T> extends State<LpAlphabetIndexList<T>> {
  final ScrollController _scrollController = ScrollController();
  Map<String, int> _letterStarts = const {};
  String? _activeLetter;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncActiveLetter);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_syncActiveLetter);
    _scrollController.dispose();
    super.dispose();
  }

  Map<String, int> _buildLetterStarts(List<T> items) {
    final starts = <String, int>{};
    for (var i = 0; i < items.length; i++) {
      final letter = widget.letterOf(items[i]);
      starts.putIfAbsent(letter, () => i);
    }
    return starts;
  }

  void _jumpToLetter(String letter, {required bool animate}) {
    final index = _letterStarts[letter];
    if (index == null) {
      return;
    }
    setState(() => _activeLetter = letter);
    if (!_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    final target =
        (index * widget.rowHeight).clamp(0.0, position.maxScrollExtent);
    if (animate) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  void _syncActiveLetter() {
    if (_dragging || _letterStarts.isEmpty) {
      return;
    }
    if (!_scrollController.hasClients) {
      return;
    }
    final index = (_scrollController.offset / widget.rowHeight).round();
    String? letter;
    for (final entry in _letterStarts.entries) {
      if (entry.value <= index) {
        letter = entry.key;
      } else {
        break;
      }
    }
    if (letter != null && letter != _activeLetter) {
      setState(() => _activeLetter = letter);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final hasFooter = widget.footer != null;

    _letterStarts = _buildLetterStarts(items);
    if (_activeLetter != null && !_letterStarts.containsKey(_activeLetter)) {
      _activeLetter = null;
    }

    final list = ListView.builder(
      controller: _scrollController,
      padding: widget.padding,
      itemCount: items.length + (hasFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == items.length) {
          return widget.footer!;
        }
        return widget.itemBuilder(context, index, items[index]);
      },
    );

    if (_letterStarts.isEmpty) {
      return list;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: list),
            _AlphabetIndexBar(
              letters: widget.letters,
              available: _letterStarts.keys.toSet(),
              active: _activeLetter,
              onSelect: (letter, dragging) {
                if (dragging != _dragging) {
                  setState(() => _dragging = dragging);
                }
                _jumpToLetter(letter, animate: !dragging);
              },
              onDragEnd: () {
                if (_dragging) setState(() => _dragging = false);
              },
            ),
          ],
        ),
        if (_dragging && _activeLetter != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(child: _buildLetterBubble(context, _activeLetter!)),
            ),
          ),
      ],
    );
  }

  Widget _buildLetterBubble(BuildContext context, String letter) {
    final palette = LpPalette.of(context);

    return Container(
      width: 68,
      height: 68,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.glass,
        shape: BoxShape.circle,
        border: Border.all(color: palette.divider, width: 0.8),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          color: palette.accent,
        ),
      ),
    );
  }
}

class _AlphabetIndexBar extends StatelessWidget {
  final List<String> letters;
  final Set<String> available;
  final String? active;
  final void Function(String letter, bool dragging) onSelect;
  final VoidCallback onDragEnd;

  const _AlphabetIndexBar({
    required this.letters,
    required this.available,
    required this.active,
    required this.onSelect,
    required this.onDragEnd,
  });

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return SizedBox(
      width: 24,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.maxHeight;
          if (letters.isEmpty || !maxHeight.isFinite || maxHeight <= 0) {
            return const SizedBox.shrink();
          }
          final cell = maxHeight / letters.length;
          if (cell < 8) {
            return const SizedBox.shrink();
          }
          final fontSize = (cell * 0.62).clamp(8.0, 13.0);

          String letterAt(double dy) {
            final index = (dy / cell).floor().clamp(0, letters.length - 1);
            return letters[index];
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              final letter = letterAt(details.localPosition.dy);
              if (available.contains(letter)) {
                onSelect(letter, false);
              }
            },
            onVerticalDragStart: (details) {
              final letter = letterAt(details.localPosition.dy);
              if (available.contains(letter)) {
                onSelect(letter, true);
              }
            },
            onVerticalDragUpdate: (details) {
              final letter = letterAt(details.localPosition.dy);
              if (available.contains(letter)) {
                onSelect(letter, true);
              }
            },
            onVerticalDragEnd: (_) => onDragEnd(),
            onVerticalDragCancel: onDragEnd,
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                for (final letter in letters)
                  Expanded(
                    child: Center(
                      child: Text(
                        letter,
                        style: TextStyle(
                          fontSize: fontSize,
                          height: 1,
                          fontWeight: letter == active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: letter == active
                              ? palette.accent
                              : palette.textSecondary.withOpacity(
                                  available.contains(letter) ? 1.0 : 0.35,
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
