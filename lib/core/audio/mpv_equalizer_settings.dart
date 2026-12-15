import 'dart:convert';

import 'package:flutter/foundation.dart';

// These presets use HE-Music's ISO-style centers and filters. The curves
// reference macOS Music 1.7.2, with HE-Music tuning for playback.
enum MpvEqualizerPreset {
  flat([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  bass([5.5, 4.25, 3.5, 2.5, 1.25, 0, 0, 0, 0, 0]),
  deepBass([5.5, 7, 7.5, 4, 0.75, 0, 0, 0, 0, 0]),
  vocal([-1.5, -3, -3, 1.5, 3.75, 3.75, 3, 1.5, 0, -1.5]),
  pop([-1.5, 0, 0, 2, 4, 4, 2, 0, -1, -1.5]),
  rock([4, 4.5, 3, 1.5, -0.5, -1, 0.5, 2.5, 3.5, 4.5]),
  electronic([4.25, 3.75, 1.25, 0, -2.25, 2.25, 0.75, 1.25, 4, 4.75]),
  dance([3.5, 6.5, 5, 0, 2, 3.75, 5.25, 4.5, 3.5, 1.5]),
  classical([3.75, 4.25, 3, 2.5, -1.5, -1.5, 0, 2.25, 3.25, 3.75]);

  const MpvEqualizerPreset(this.gains);

  final List<double> gains;
}

@immutable
final class MpvEqualizerSettings {
  const MpvEqualizerSettings._(
    this.enabled,
    this.gains, {
    bool custom = false,
    List<double>? savedCustomGains,
  }) : _custom = custom,
       _savedCustomGains = savedCustomGains;

  static const frequencies = [
    31.25,
    62.5,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];
  static const maxGain = 12.0;
  static const off = MpvEqualizerSettings._(false, [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ]);

  final bool enabled;
  final List<double> gains;
  final bool _custom;
  // When custom is active, its curve is already stored in gains.
  final List<double>? _savedCustomGains;

  MpvEqualizerPreset? get preset {
    if (_custom) return null;
    for (final preset in MpvEqualizerPreset.values) {
      if (listEquals(gains, preset.gains)) return preset;
    }
    return null;
  }

  bool get hasEffect => enabled && gains.any((gain) => gain != 0);

  MpvEqualizerSettings withEnabled(bool value) => MpvEqualizerSettings._(
    value,
    gains,
    custom: _custom,
    savedCustomGains: _savedCustomGains,
  );

  MpvEqualizerSettings withPreset(MpvEqualizerPreset value) =>
      MpvEqualizerSettings._(
        enabled,
        value.gains,
        savedCustomGains: preset == null ? gains : _savedCustomGains,
      );

  MpvEqualizerSettings withCustom() =>
      MpvEqualizerSettings._(enabled, _savedCustomGains ?? gains, custom: true);

  MpvEqualizerSettings resetCustom() => MpvEqualizerSettings._(
    enabled,
    MpvEqualizerPreset.flat.gains,
    custom: true,
  );

  MpvEqualizerSettings withGain(int band, double gain) {
    final next = gains.toList();
    next[band] = gain.clamp(-maxGain, maxGain).toDouble();
    return MpvEqualizerSettings._(
      enabled,
      List.unmodifiable(next),
      custom: true,
    );
  }

  String encode() => jsonEncode({
    'enabled': enabled,
    'gains': gains,
    if (_custom) 'custom': true,
    if (_savedCustomGains != null) 'savedCustomGains': _savedCustomGains,
  });

  static MpvEqualizerSettings decode(String? value) {
    if (value == null) return off;
    try {
      final decoded = jsonDecode(value);
      if (decoded case {
        'enabled': final bool enabled,
        'gains': final rawGains,
      }) {
        final gains = _decodeGains(rawGains);
        if (gains == null) return off;
        final custom = decoded['custom'] == true;
        return MpvEqualizerSettings._(
          enabled,
          gains,
          custom: custom,
          savedCustomGains: custom
              ? null
              : _decodeGains(decoded['savedCustomGains']),
        );
      }
    } on FormatException {
      return off;
    }
    return off;
  }

  static List<double>? _decodeGains(Object? value) {
    if (value is! List ||
        value.length != frequencies.length ||
        !value.every((gain) => gain is num && gain.isFinite)) {
      return null;
    }
    return List.unmodifiable(
      value.cast<num>().map((gain) => gain.clamp(-maxGain, maxGain).toDouble()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MpvEqualizerSettings &&
      enabled == other.enabled &&
      _custom == other._custom &&
      listEquals(_savedCustomGains, other._savedCustomGains) &&
      listEquals(gains, other.gains);

  @override
  int get hashCode => Object.hash(
    enabled,
    _custom,
    Object.hashAll(gains),
    Object.hashAll(_savedCustomGains ?? const <double>[]),
  );
}
