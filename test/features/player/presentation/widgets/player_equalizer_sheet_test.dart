import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_data_source.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_custom_skin_config.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_custom_skin_store.dart';
import 'package:he_music_flutter/core/audio/mpv_audio_platform.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_equalizer_sheet.dart';
import 'package:he_music_flutter/shared/widgets/app_button.dart';
import 'package:he_music_flutter/shared/widgets/app_slider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final style in AppUiStyle.values) {
    testWidgets('EQ controls persist edits and remain reachable in $style', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 500);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appCustomSkinStoreProvider.overrideWithValue(
              _TestCustomSkinStore(),
            ),
            bootstrapAppConfigProvider.overrideWithValue(
              AppConfigState.initial.copyWith(localeCode: 'en'),
            ),
            mpvAudioPlatformProvider.overrideWithValue(
              MpvAudioPlatform.withPlayer(() => throw UnimplementedError()),
            ),
          ],
          child: AppUiStyleScope(
            style: style,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showPlayerEqualizerSheet(context),
                    child: const Text('Open EQ'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open EQ'));
      await tester.pumpAndSettle();
      final toggle = find.byType(
        style == AppUiStyle.cupertino ? CupertinoSwitch : Switch,
      );
      final sliders = find.byType(AppSlider);
      expect(sliders, findsNWidgets(10));
      expect(tester.widget<AppSlider>(sliders.first).onChanged, isNull);
      for (final label in [
        'Flat',
        'Bass boost',
        'Deep bass',
        'Vocal boost',
        'Pop',
        'Rock',
        'Electronic',
        'Dance',
        'Classical',
        'Custom',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<AppSlider>(sliders.first).onChanged, isNotNull);
      expect(find.text('Bass boost').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Bass boost'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppSlider>(sliders.first).value, 5.5);
      expect(find.text('62.5 Hz · +4.25 dB'), findsOneWidget);

      await tester.tap(find.text('Deep bass').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Presets · Deep bass'), findsOneWidget);
      expect(tester.widget<AppSlider>(sliders.at(2)).value, 7.5);
      expect(
        (await const AppConfigDataSource().load()).mpvEqualizer.preset,
        MpvEqualizerPreset.deepBass,
      );

      final custom = find.text('Custom');
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      expect(find.text('Presets · Custom'), findsOneWidget);
      final manual = (await const AppConfigDataSource().load()).mpvEqualizer;
      expect(manual.preset, isNull);
      expect(manual.gains, MpvEqualizerPreset.deepBass.gains);

      await tester.ensureVisible(sliders.first);
      final rect = tester.getRect(sliders.first);
      await tester.tapAt(Offset(rect.left + rect.width / 3, rect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Presets · Custom'), findsOneWidget);
      final edited = await const AppConfigDataSource().load();
      expect(edited.mpvEqualizer.enabled, isTrue);
      expect(edited.mpvEqualizer.gains.first, lessThan(0));
      expect(
        edited.mpvEqualizer.gains[1],
        MpvEqualizerPreset.deepBass.gains[1],
      );

      final bass = find.text('Bass boost');
      await tester.ensureVisible(bass);
      await tester.tap(bass);
      await tester.pumpAndSettle();
      expect(find.text('Presets · Bass boost'), findsOneWidget);
      final reset = find.text('Reset to flat');
      expect(reset, findsNothing);
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      expect(find.text('Presets · Custom'), findsOneWidget);
      expect(
        (await const AppConfigDataSource().load()).mpvEqualizer,
        edited.mpvEqualizer,
      );

      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      final resetSettings =
          (await const AppConfigDataSource().load()).mpvEqualizer;
      expect(resetSettings.preset, isNull);
      expect(resetSettings.gains, MpvEqualizerPreset.flat.gains);
      expect(find.text('Presets · Custom'), findsOneWidget);
      expect(
        tester
            .widget<AppButton>(
              find.ancestor(of: reset, matching: find.byType(AppButton)),
            )
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(bass);
      await tester.tap(bass);
      await tester.pumpAndSettle();
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      expect(
        (await const AppConfigDataSource().load()).mpvEqualizer,
        resetSettings,
      );

      await tester.ensureVisible(sliders.last);
      await tester.pumpAndSettle();
      expect(sliders.last.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _TestCustomSkinStore extends AppCustomSkinStore {
  @override
  Future<void> cleanupOrphans(AppCustomSkinConfig? current) async {}
}
