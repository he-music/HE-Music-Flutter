import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/player/app_player_style_bottom_sheet.dart';
import '../../../../core/audio/mpv_equalizer_settings.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_sheet_header.dart';
import '../../../../shared/widgets/app_slider.dart';

Future<void> showPlayerEqualizerSheet(BuildContext context) =>
    showPlayerStyledBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      fitContent: true,
      showDragHandle: true,
      builder: (context) => const PlayerEqualizerSheet(),
    );

class PlayerEqualizerSheet extends ConsumerStatefulWidget {
  const PlayerEqualizerSheet({super.key});

  @override
  ConsumerState<PlayerEqualizerSheet> createState() =>
      _PlayerEqualizerSheetState();
}

class _PlayerEqualizerSheetState extends ConsumerState<PlayerEqualizerSheet> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _apply(MpvEqualizerSettings settings) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await ref.read(appConfigProvider.notifier).setMpvEqualizer(settings);
    } catch (error) {
      debugPrint('Could not update MPV equalizer: $error');
      if (mounted) _failed = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(
      appConfigProvider.select((state) => state.mpvEqualizer),
    );
    final locale = ref.watch(
      appConfigProvider.select((state) => state.localeCode),
    );
    String label(String key) =>
        AppI18n.tByLocaleCode(locale, 'player.equalizer.$key');
    final preset = settings.preset;
    final canEdit = settings.enabled && !_saving;
    final theme = Theme.of(context);
    Widget presetButton(String title, bool selected, VoidCallback onPressed) =>
        Semantics(
          selected: selected,
          child: selected
              ? AppButton.tonal(onPressed: null, child: Text(title))
              : AppButton.outlined(
                  onPressed: canEdit ? onPressed : null,
                  child: Text(title),
                ),
        );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSheetHeader(title: label('title')),
          if (_failed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  label('error'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSwitchListTile(
                    title: Text(label('enabled')),
                    value: settings.enabled,
                    contentPadding: EdgeInsets.zero,
                    onChanged: _saving
                        ? null
                        : (value) =>
                              unawaited(_apply(settings.withEnabled(value))),
                  ),
                  Text(
                    '${label('presets')} · ${label(preset?.name ?? 'custom')}',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final option in MpvEqualizerPreset.values)
                        presetButton(
                          label(option.name),
                          option == preset,
                          () => unawaited(_apply(settings.withPreset(option))),
                        ),
                      presetButton(
                        label('custom'),
                        preset == null,
                        () => unawaited(_apply(settings.withCustom())),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (preset == null)
                    OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.end,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            label('manual_adjustment'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        AppButton.text(
                          onPressed: canEdit && settings.hasEffect
                              ? () => unawaited(_apply(settings.resetCustom()))
                              : null,
                          child: Text(label('restore_flat')),
                        ),
                      ],
                    )
                  else
                    const SizedBox(height: 4),
                  for (
                    var band = 0;
                    band < MpvEqualizerSettings.frequencies.length;
                    band++
                  )
                    _BandSlider(
                      frequency: MpvEqualizerSettings.frequencies[band],
                      gain: settings.gains[band],
                      onCommit: canEdit
                          ? (gain) =>
                                unawaited(_apply(settings.withGain(band, gain)))
                          : null,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BandSlider extends StatefulWidget {
  const _BandSlider({
    required this.frequency,
    required this.gain,
    required this.onCommit,
  });

  final double frequency;
  final double gain;
  final ValueChanged<double>? onCommit;

  @override
  State<_BandSlider> createState() => _BandSliderState();
}

class _BandSliderState extends State<_BandSlider> {
  double? _draft;

  static String _decibels(double gain) {
    final fixed = gain.toStringAsFixed(2);
    final value = fixed.endsWith('.00')
        ? fixed.substring(0, fixed.length - 3)
        : fixed.endsWith('0')
        ? fixed.substring(0, fixed.length - 1)
        : fixed;
    return '${gain > 0 ? '+' : ''}$value dB';
  }

  static double _manualGain(double value) => (value * 10).round() / 10;

  @override
  Widget build(BuildContext context) {
    const maxGain = MpvEqualizerSettings.maxGain;
    final frequency = widget.frequency >= 1000
        ? '${widget.frequency ~/ 1000} kHz'
        : '${widget.frequency.toStringAsFixed(widget.frequency % 1 == 0 ? 0 : (widget.frequency == 31.25 ? 2 : 1))} Hz';
    final value = _draft ?? widget.gain;
    final onCommit = widget.onCommit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text('$frequency · ${_decibels(value)}')),
        Semantics(
          label: frequency,
          child: AppSlider(
            value: value,
            min: -maxGain,
            max: maxGain,
            semanticFormatterCallback: _decibels,
            onChanged: onCommit == null
                ? null
                : (value) => setState(() => _draft = _manualGain(value)),
            onChangeEnd: (value) {
              final gain = _draft;
              if (gain == null) return;
              setState(() => _draft = null);
              if (gain != widget.gain) onCommit?.call(gain);
            },
          ),
        ),
      ],
    );
  }
}
