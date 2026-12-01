import 'package:flutter/material.dart';

class EqualizerWidget extends StatelessWidget {
  final List<double> bands;
  final void Function(int index, double value)? onBandChanged;
  final bool isEnabled;

  const EqualizerWidget({
    super.key,
    required this.bands,
    this.onBandChanged,
    this.isEnabled = true,
  });

  static const List<String> _bandLabels = [
    '60Hz',
    '230Hz',
    '910Hz',
    '3.6kHz',
    '14kHz'
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(5, (index) {
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${bands[index].toStringAsFixed(1)} dB',
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 8),
                          ),
                          child: Slider(
                            value: bands[index],
                            min: -12,
                            max: 12,
                            onChanged: isEnabled && onBandChanged != null
                                ? (value) => onBandChanged!(index, value)
                                : null,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      _bandLabels[index],
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}
