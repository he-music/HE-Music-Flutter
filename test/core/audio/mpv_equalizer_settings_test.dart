import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';

void main() {
  test('legacy bass keeps the saved gains and is no longer a named preset', () {
    const stored = '{"enabled":true,"gains":[5,6,4,2,0,-1,-1,0,0,0]}';
    final settings = MpvEqualizerSettings.decode(stored);

    expect(settings.enabled, isTrue);
    expect(settings.gains, [5, 6, 4, 2, 0, -1, -1, 0, 0, 0]);
    expect(settings.preset, isNull);
    expect(MpvEqualizerSettings.decode(settings.encode()), settings);

    final updated = settings.withPreset(MpvEqualizerPreset.bass);
    expect(updated.preset, MpvEqualizerPreset.bass);
    expect(updated.gains.take(5), [5.5, 4.25, 3.5, 2.5, 1.25]);
    expect(
      MpvEqualizerSettings.decode(updated.encode()).withCustom().gains,
      settings.gains,
    );
  });

  test('fractional presets round-trip with no loss of precision', () {
    for (final preset in MpvEqualizerPreset.values) {
      final settings = MpvEqualizerSettings.off
          .withEnabled(true)
          .withPreset(preset);
      final restored = MpvEqualizerSettings.decode(settings.encode());

      expect(restored, settings);
      expect(restored.preset, preset);
      expect(
        restored.gains,
        hasLength(MpvEqualizerSettings.frequencies.length),
      );
      expect(restored.hasEffect, preset != MpvEqualizerPreset.flat);
    }
  });

  test('custom mode keeps identical gains and persists the selection', () {
    final preset = MpvEqualizerSettings.off
        .withEnabled(true)
        .withPreset(MpvEqualizerPreset.deepBass);
    final manual = preset.withCustom();

    expect(manual.gains, preset.gains);
    expect(manual.preset, isNull);
    expect(MpvEqualizerSettings.decode(manual.encode()), manual);
    expect(manual.withEnabled(false).withEnabled(true).preset, isNull);
    final edited = manual.withGain(2, 2.75);
    final away = edited
        .withPreset(MpvEqualizerPreset.deepBass)
        .withPreset(MpvEqualizerPreset.flat)
        .withEnabled(false);
    final restored = MpvEqualizerSettings.decode(away.encode());
    expect(restored.preset, MpvEqualizerPreset.flat);
    expect(restored.withEnabled(true).withCustom(), edited);
  });

  test('ignores a malformed custom slot without dropping the active curve', () {
    const saved =
        '{"enabled":true,"gains":[0,0,0,0,0,0,0,0,0,0],'
        '"savedCustomGains":[1]}';
    final settings = MpvEqualizerSettings.decode(saved);

    expect(settings.preset, MpvEqualizerPreset.flat);
    expect(settings.withCustom().gains, settings.gains);
  });

  test('a non-finite decoded gain invalidates the settings', () {
    const stored = '{"enabled":true,"gains":[1e500,0,0,0,0,0,0,0,0,0]}';

    expect(MpvEqualizerSettings.decode(stored), MpvEqualizerSettings.off);
  });
}
