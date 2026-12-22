import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/core/audio/song_map_energy_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('reads only local PCM windows, and reuses an unchanged file', () async {
    final directory = await Directory.systemTemp.createTemp('song_map_test_');
    addTearDown(() => directory.delete(recursive: true));
    final file = await File('${directory.path}/song').writeAsBytes([1]);
    final windows = <(int, int)>[];

    messenger.setMockMethodCallHandler(MixProfileCache.channel, (call) async {
      expect(call.method, 'readMixEdge');
      final arguments = call.arguments as Map<Object?, Object?>;
      final start = arguments['startUs']! as int;
      final end = arguments['endUs']! as int;
      expect(arguments['uri'], file.uri.toString());
      windows.add((start, end));
      const rate = 100;
      final pcm = Float32List((end - start) * rate ~/ 1000000);
      pcm.fillRange(0, pcm.length, start == 0 ? 0.5 : 1);
      return [rate, pcm];
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
    );

    const duration = Duration(seconds: 42);
    final reader = SongMapEnergyReader();
    final energies = await reader.start().read(file.uri, duration);
    expect(windows, [
      (0, 20000000),
      (20000000, 40000000),
      (40000000, 42000000),
    ]);
    expect(energies, hasLength(84));
    expect(energies.take(40), everyElement(0.25));
    expect(energies.skip(40), everyElement(1.0));

    expect(await reader.start().read(file.uri, duration), same(energies));
    expect(
      await reader.start().read(
        Uri.parse('https://example.test/song'),
        duration,
      ),
      isEmpty,
    );
    expect(windows, hasLength(3));
  });
}
