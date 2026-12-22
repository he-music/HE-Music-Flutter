import 'dart:ui' show PointerDeviceKind, lerpDouble;

import 'package:flutter/rendering.dart'
    show OffsetLayer, PictureLayer, RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:he_music_flutter/features/player/domain/song_map.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_song_map.dart';
import 'package:material_ui/material_ui.dart';

const _duration = Duration(seconds: 60);

Future<void> _mount(
  WidgetTester tester,
  List<Duration> seeks, {
  bool enabled = true,
  Duration duration = _duration,
  ValueNotifier<Duration>? position,
}) {
  if (position == null) {
    position = ValueNotifier(const Duration(seconds: 12));
    addTearDown(position.dispose);
  }
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: PlayerSongMap(
              terrain: buildSongMapTerrain(
                duration,
                lyrics: const LyricDocument(
                  lines: [
                    LyricLine(
                      start: Duration(seconds: 12),
                      text: 'A line to preview',
                    ),
                  ],
                ),
              ),
              position: position,
              duration: duration,
              enabled: enabled,
              onSeek: (position) async => seeks.add(position),
              title: 'Song Map',
              sectionLabel: (kind) => kind.name,
            ),
          ),
        ),
      ),
    ),
  );
}

Finder get _surface => find.bySemanticsLabel('Song Map');

void main() {
  testWidgets(
    'position dot sits on the terrain ridge without a vertical line',
    (tester) async {
      await _mount(tester, []);
      final map = find.byType(PlayerSongMap);
      final chart = find
          .descendant(of: map, matching: find.byType(CustomPaint))
          .last;
      final size = tester.getSize(chart);
      final knots = tester.widget<PlayerSongMap>(map).terrain.knots;
      final x = 0.2 * size.width;
      final next = knots.indexWhere((knot) => knot.x > 0.2);
      final start = knots[next - 1];
      final end = knots[next];
      final t = (x - start.x * size.width) / ((end.x - start.x) * size.width);
      final baseline = size.height - 5;
      double y(double height) => baseline - height * (size.height - 9);
      final ridgeY = lerpDouble(
        y(start.height),
        y(end.height),
        t * t * (3 - 2 * t),
      );
      expect(ridgeY, lessThan(baseline));
      expect(chart, paints..circle(x: x, y: ridgeY));
      expect(chart, paintsExactlyCountTimes(#drawLine, 0));

      await _mount(tester, [], duration: Duration.zero);
      expect(chart, paintsExactlyCountTimes(#drawCircle, 0));
    },
  );

  testWidgets('position ticks repaint only playback and update whole seconds', (
    tester,
  ) async {
    final position = ValueNotifier(const Duration(seconds: 12));
    addTearDown(position.dispose);
    await _mount(tester, [], position: position);
    final map = find.byType(PlayerSongMap);
    final charts = find.descendant(of: map, matching: find.byType(CustomPaint));
    final layers = find.descendant(
      of: map,
      matching: find.byType(RepaintBoundary),
    );
    final landscape = tester.renderObject<RenderRepaintBoundary>(layers.first);
    final playback = tester.renderObject<RenderRepaintBoundary>(layers.last);
    final landscapeLayer = landscape.debugLayer as OffsetLayer;
    final landscapePicture =
        (landscapeLayer.firstChild! as PictureLayer).picture;
    final surface = tester.widget<LayoutBuilder>(
      find.descendant(of: map, matching: find.byType(LayoutBuilder)),
    );
    final oldTime = tester.widget<Text>(find.text('0:12'));
    playback.debugResetMetrics();

    for (final milliseconds in [12250, 12500, 12750]) {
      position.value = Duration(milliseconds: milliseconds);
      await tester.pump();
    }
    expect(playback.debugAsymmetricPaintCount, 3);
    expect(
      (landscapeLayer.firstChild! as PictureLayer).picture,
      same(landscapePicture),
    );
    expect(tester.widget<Text>(find.text('0:12')), same(oldTime));
    expect(tester.widget<LayoutBuilder>(find.byWidget(surface)), same(surface));
    expect(charts.last, paints..circle(x: 63.75));

    position.value = const Duration(seconds: 13);
    await tester.pump();
    expect(find.text('0:13'), findsOneWidget);
    expect(find.byWidget(surface), findsOneWidget);
    expect(
      (landscapeLayer.firstChild! as PictureLayer).picture,
      same(landscapePicture),
    );
  });

  testWidgets('tap and keyboard seek from the same accessible surface', (
    tester,
  ) async {
    final seeks = <Duration>[];
    await _mount(tester, seeks);
    final bounds = tester.getRect(_surface);
    await tester.tapAt(
      Offset(bounds.left + bounds.width * 0.75, bounds.center.dy),
    );
    await tester.pump();
    expect(seeks, [const Duration(seconds: 45)]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(seeks.last, const Duration(seconds: 17));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(seeks.last, _duration);
  });

  testWidgets(
    'drag previews without seeking until release; cancel never seeks',
    (tester) async {
      final seeks = <Duration>[];
      await _mount(tester, seeks);
      final bounds = tester.getRect(_surface);
      final gesture = await tester.startGesture(bounds.center);
      await gesture.moveTo(
        Offset(bounds.left + bounds.width * 0.20, bounds.center.dy),
      );
      await gesture.moveBy(const Offset(2, 0));
      await tester.pump();
      expect(find.text('A line to preview'), findsOneWidget);
      expect(seeks, isEmpty);
      await gesture.cancel();
      await tester.pump();
      expect(find.text('A line to preview'), findsNothing);
      expect(seeks, isEmpty);

      final second = await tester.startGesture(bounds.center);
      await second.moveTo(
        Offset(bounds.left + bounds.width * 0.75, bounds.center.dy),
      );
      await second.up();
      await tester.pump();
      expect(seeks, [const Duration(seconds: 45)]);
    },
  );

  testWidgets('hover only inspects; disabled map cannot seek', (tester) async {
    final seeks = <Duration>[];
    await _mount(tester, seeks);
    final bounds = tester.getRect(_surface);
    final point = Offset(bounds.left + bounds.width * 0.22, bounds.center.dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(point);
    await tester.pump();
    expect(find.text('A line to preview'), findsOneWidget);
    expect(seeks, isEmpty);
    await mouse.removePointer();

    await _mount(tester, seeks, enabled: false);
    await tester.tapAt(point);
    await tester.pump();
    expect(seeks, isEmpty);
  });
}
