import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_progress_bar.dart';
import 'package:he_music_flutter/app/theme/player/app_player_scene_palette.dart';

void main() {
  for (final style in AppUiStyle.values) {
    testWidgets('$style progress times stack only when they cannot fit', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [AppUiTheme(style: style)]),
          home: Scaffold(
            body: PlayerProgressBar(
              position: const Duration(hours: 1, seconds: 10),
              duration: const Duration(hours: 3),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      final current = find.text('01:00:10');
      final total = find.text('03:00:00');
      expect(tester.getCenter(current).dy, tester.getCenter(total).dy);
      expect(tester.getTopLeft(current).dx, 0);
      expect(tester.getTopRight(total).dx, 320);

      tester.platformDispatcher.textScaleFactorTestValue = 3;
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(total).dy,
        greaterThan(tester.getBottomLeft(current).dy),
      );
      final slider = find.byKey(const ValueKey('player-progress-slider'));
      expect(slider.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scrubbing previews locally and commits once on release', (
    tester,
  ) async {
    final seeks = <Duration>[];
    final completion = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerProgressBar(
            position: const Duration(seconds: 10),
            duration: const Duration(minutes: 3),
            onSeek: (position) {
              seeks.add(position);
              return completion.future;
            },
          ),
        ),
      ),
    );
    final sliderFinder = find.byType(Slider);
    final rect = tester.getRect(sliderFinder);
    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width * .3, rect.center.dy),
    );
    await gesture.moveTo(Offset(rect.left + rect.width * .7, rect.center.dy));
    await tester.pump();
    final preview = tester.widget<Slider>(sliderFinder).value;
    expect(preview, greaterThan(90000));
    expect(seeks, isEmpty);
    await gesture.up();
    await tester.pump();
    expect(seeks, hasLength(1));
    expect(seeks.single.inMilliseconds, closeTo(preview, 1));
    expect(tester.widget<Slider>(sliderFinder).value, closeTo(preview, 1));
    completion.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('new track cancels an in-flight preview', (tester) async {
    var enabled = true;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return PlayerProgressBar(
                position: const Duration(seconds: 10),
                duration: const Duration(minutes: 3),
                enabled: enabled,
                onSeek: (_) {},
              );
            },
          ),
        ),
      ),
    );
    var slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChangeStart!(60000);
    slider.onChanged!(90000);
    await tester.pump();
    update(() => enabled = false);
    await tester.pump();
    slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.value, 10000);
    expect(slider.onChanged, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'progress uses the scene accent while time labels stay readable',
    (tester) async {
      final scene = const PlayerScenePalette(
        surface: Colors.white,
        surfaceDeep: Colors.white,
        surfaceRaised: Colors.white,
        edge: Colors.black12,
        accent: Colors.deepPurple,
        foreground: Colors.black,
        secondaryForeground: Color(0xFF424242),
        onAccent: Colors.white,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [scene]),
          home: Scaffold(
            body: PlayerProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(minutes: 3),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final slider = tester.widget<SliderTheme>(find.byType(SliderTheme));
      expect(slider.data.activeTrackColor, scene.accent);
      expect(
        tester.widget<Text>(find.text('00:10')).style!.color,
        Colors.white.withValues(alpha: 0.74),
      );
    },
  );
}
