import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/flac_replay_gain.dart';
import 'package:he_music_flutter/core/audio/track_replay_gain.dart';

void main() {
  final fixture = File('third_party/audiotags/test/fixtures/silence.flac');
  late Directory directory;
  late File file;
  final zero = TrackReplayGain.tryParse({'track_gain_db': 0, 'track_peak': 2})!;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('flac-tags');
    file = await fixture.copy('${directory.path}/track.flac');
  });

  tearDown(() => directory.delete(recursive: true));

  test(
    'writes standard track comments with explicit zero and a linear peak',
    () async {
      expect(await FlacReplayGain.read(file), isNull);
      await FlacReplayGain.update(file, fallback: zero);
      final decoded = await FlacReplayGain.read(file);
      expect(decoded?.gainDb, 0);
      expect(decoded?.peak, 2);
      expect(decoded?.scale, closeTo(0.5, 1e-9));
      final tagged = String.fromCharCodes(await file.readAsBytes());
      expect(tagged, contains('REPLAYGAIN_TRACK_GAIN=0.0 dB'));
      expect(tagged, contains('REPLAYGAIN_TRACK_PEAK=2.0'));
    },
  );

  test(
    'preserves existing zero and peak through a tag writer that discards them',
    () async {
      await FlacReplayGain.update(file, fallback: zero);
      final other = TrackReplayGain.tryParse({
        'track_gain_db': -12,
        'track_peak': 0.5,
      });
      for (final fallback in [null, other]) {
        await FlacReplayGain.update(
          file,
          fallback: fallback,
          writeMetadata: (path) async {
            expect(path, isNot(file.path));
            await fixture.copy(path);
            expect(await FlacReplayGain.read(File(path)), isNull);
          },
        );
        expect((await FlacReplayGain.read(file))?.gainDb, 0);
        expect((await FlacReplayGain.read(file))?.peak, 2);
      }
    },
  );

  test(
    'does not alter the original when a staged metadata writer fails',
    () async {
      await FlacReplayGain.update(file, fallback: zero);
      final before = await file.readAsBytes();
      await expectLater(
        FlacReplayGain.update(
          file,
          writeMetadata: (path) async {
            await File(path).writeAsBytes([42]);
            throw const FileSystemException('write failed');
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsBytes(), before);
      expect(await directory.list().map((entry) => entry.path).toList(), [
        file.path,
      ]);
    },
  );

  test(
    'ignores missing gain and rejects a mislabeled non-FLAC source',
    () async {
      final before = await file.readAsBytes();
      await FlacReplayGain.update(file);
      expect(await file.readAsBytes(), before);
      final fake = await File(
        '${directory.path}/fake.flac',
      ).writeAsString('RIFF');
      await FlacReplayGain.update(fake, fallback: zero);
      expect(await fake.readAsString(), 'RIFF');
      expect(await FlacReplayGain.read(fake), isNull);
      final renamed = await fixture.copy('${directory.path}/track.mp3');
      await FlacReplayGain.update(renamed, fallback: zero);
      expect(await renamed.readAsBytes(), before);
    },
  );
}
