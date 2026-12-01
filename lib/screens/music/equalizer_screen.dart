import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/equalizer_provider.dart';
import '../../widgets/equalizer_widget.dart';
import '../../widgets/lp_style.dart';

class EqualizerScreen extends StatelessWidget {
  const EqualizerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);

    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Consumer<EqualizerProvider>(
          builder: (context, equalizer, child) {
            return Column(
              children: [
                LpPageHeader(
                  title: '均衡器',
                  subtitle: equalizer.isEnabled ? '已开启' : '已关闭',
                  onBack: () => Navigator.of(context).pop(),
                  actions: [
                    Switch(
                      value: equalizer.isEnabled,
                      activeColor: palette.accent,
                      onChanged: (_) => equalizer.toggleEnabled(),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '预设',
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: List.generate(
                            equalizer.presets.length,
                            (index) {
                              final selected =
                                  equalizer.currentPresetIndex == index;
                              final enabled = equalizer.isEnabled;
                              return GestureDetector(
                                onTap: enabled
                                    ? () => equalizer.setPreset(index)
                                    : null,
                                child: Opacity(
                                  opacity: enabled ? 1.0 : 0.45,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? palette.accentFill
                                          : palette.glass,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: selected
                                            ? palette.accentFill
                                            : palette.divider,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      equalizer.presets[index].name,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: selected
                                            ? LpPalette.onAccent
                                            : palette.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                          decoration: BoxDecoration(
                            color: palette.glass,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: palette.divider,
                              width: 0.8,
                            ),
                          ),
                          child: SizedBox(
                            height: 320,
                            child: EqualizerWidget(
                              bands: equalizer.currentBands,
                              isEnabled: equalizer.isEnabled,
                              onBandChanged: (index, value) =>
                                  equalizer.setBandValue(index, value),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
