import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/features/music_library/domain/entities/local_song.dart';
import 'package:he_music_flutter/features/music_library/presentation/pages/metadata_edit_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('metadata editor rejects out-of-range years before saving', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appConfigProvider.overrideWith(_TestAppConfig.new)],
        child: const MaterialApp(home: MetadataEditPage(song: _song)),
      ),
    );

    final year = find.widgetWithText(TextField, 'Year');
    const error = 'Enter a year from 1 to 9999, or leave it blank';
    for (final invalidYear in ['0', '10000']) {
      await tester.ensureVisible(year);
      await tester.enterText(year, invalidYear);
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text(error), findsOneWidget);
    }

    await tester.enterText(year, '2026');
    await tester.pumpAndSettle();
    expect(find.text(error), findsNothing);
  });
}

class _TestAppConfig extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(localeCode: 'en');
}

const _song = LocalSong(
  id: 'local-song',
  title: 'Song',
  filePath: '/tmp/song.flac',
  artist: 'Artist',
  album: 'Album',
  duration: Duration(minutes: 3),
  mimeType: 'audio/flac',
  size: 1024,
  year: 1999,
);
