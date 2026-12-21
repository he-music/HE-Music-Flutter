import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_input.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_scene.dart';
import 'package:he_music_flutter/app/theme/skin/prism_rain_scroll_depth.dart';
import 'package:he_music_flutter/app/theme/skin/prism_rain_touch_effect.dart';
import 'package:he_music_flutter/app/theme/skins/prism_rain_skin.dart';
import 'package:he_music_flutter/shared/widgets/app_bottom_navigation_bar.dart';

const _captureKey = ValueKey('prism-rain-interaction-capture');
const _navEffect = ValueKey('prism-rain-nav-touch');
const _depthEffect = ValueKey('prism-rain-scroll-depth');

void main() {
  testWidgets(
    'scene tap and native button both work without rebuilding the page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final skin = prismRainSkin();
      var taps = 0, builds = 0;
      final page = AppSkinInputSurface(
        child: Builder(
          builder: (_) {
            builds++;
            return Scaffold(
              backgroundColor: Colors.transparent,
              body: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand(),
              ),
            );
          },
        ),
      );
      Widget host({bool reduced = false}) => MaterialApp(
        theme: AppTheme.dark(skin),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: RepaintBoundary(
            key: _captureKey,
            child: AppSkinScene(
              skin: skin,
              enableAnimation: false,
              child: child!,
            ),
          ),
        ),
        home: page,
      );
      final lens = find.byType(PrismRainTouchEffect);
      await tester.pumpWidget(host());
      for (
        var i = 0;
        i < 60 && tester.widget<PrismRainTouchEffect>(lens).sceneImage == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      final sampled = tester.widget<PrismRainTouchEffect>(lens).sceneImage;
      final wallpaper = find.descendant(
        of: find.byKey(const ValueKey('app-skin-wallpaper')),
        matching: find.byType(RawImage),
      );
      expect(sampled, isNotNull);
      expect(
        sampled!.isCloneOf(tester.widget<RawImage>(wallpaper).image!),
        isTrue,
      );
      final originalBuilds = builds;
      final idle = await _pixels(tester);
      const window = Offset(315, 350);
      await tester.tapAt(window);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(taps, 1);
      expect(listEquals(await _pixels(tester), idle), isFalse);
      expect(builds, originalBuilds);
      await tester.pumpAndSettle();
      expect(listEquals(await _pixels(tester), idle), isTrue);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.tapAt(const Offset(100, 350));
      await tester.pump();
      expect(taps, 2);
      expect(listEquals(await _pixels(tester), idle), isTrue);
      final drag = await tester.startGesture(window);
      await drag.moveBy(const Offset(0, -55));
      await drag.moveBy(const Offset(0, 55));
      await drag.up();
      await tester.pump();
      expect(taps, 2);
      expect(listEquals(await _pixels(tester), idle), isTrue);

      await tester.pumpWidget(host(reduced: true));
      expect(lens, findsNothing);
      await tester.tapAt(window);
      expect(taps, 3);
    },
  );

  for (final style in AppUiStyle.values) {
    testWidgets(
      'prism rain ${style.name} nav responds before native selection',
      (tester) async {
        final selections = <int>[];
        Widget host({bool reduced = false}) => MaterialApp(
          theme: AppTheme.dark(prismRainSkin(), uiStyle: style),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: Scaffold(
            bottomNavigationBar: RepaintBoundary(
              key: _captureKey,
              child: AppBottomNavigationBar(
                child: NavigationBar(
                  selectedIndex: 0,
                  backgroundColor: Colors.transparent,
                  onDestinationSelected: selections.add,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.library_music),
                      label: 'Library',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(host());
        final initial = await _pixels(tester);
        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Library')),
        );
        await tester.pump(const Duration(milliseconds: 45));
        expect(selections, isEmpty);
        expect(find.byKey(_navEffect), findsOneWidget);
        expect(listEquals(await _pixels(tester), initial), isFalse);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(selections, [1]);
        expect(listEquals(await _pixels(tester), initial), isTrue);

        await tester.pumpWidget(host(reduced: true));
        expect(find.byKey(_navEffect), findsNothing);
        await tester.tap(find.text('Library'));
        expect(selections, [1, 1]);
        expect(
          find.byType(
            style == AppUiStyle.material ? NavigationBar : CupertinoTabBar,
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'prism rain depth moves only during scroll and does not rebuild the page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var builds = 0;
      final content = PrismRainScrollContent(
        child: Builder(
          builder: (_) {
            builds++;
            return ListView.builder(
              itemExtent: 50,
              itemCount: 80,
              itemBuilder: (_, _) => const SizedBox(),
            );
          },
        ),
      );
      Widget host({bool reduced = false, bool enabled = true}) => MaterialApp(
        theme: AppTheme.dark(prismRainSkin()),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: RepaintBoundary(
          key: _captureKey,
          child: PrismRainScrollScene(
            enabled: enabled,
            alignment: const Alignment(0, -.12),
            background: const ColoredBox(color: Colors.black),
            child: content,
          ),
        ),
      );
      await tester.pumpWidget(host(enabled: false));
      expect(find.byKey(_depthEffect), findsNothing);
      final scrollable = tester.state(find.byType(Scrollable));

      await tester.pumpWidget(host());
      expect(find.byKey(_depthEffect), findsOneWidget);
      expect(tester.state(find.byType(Scrollable)), same(scrollable));
      final originalBuilds = builds;
      final idle = await _pixels(tester);
      final gesture = await tester.startGesture(const Offset(160, 440));
      await gesture.moveBy(const Offset(0, -40));
      await gesture.moveBy(const Offset(0, -110));
      await tester.pump();
      expect(listEquals(await _pixels(tester), idle), isFalse);
      expect(builds, originalBuilds);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(listEquals(await _pixels(tester), idle), isTrue);
      expect(builds, originalBuilds);

      await tester.pumpWidget(host(reduced: true));
      expect(find.byKey(_depthEffect), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(listEquals(await _pixels(tester), idle), isTrue);
      await tester.pumpWidget(host(enabled: false));
      expect(find.byKey(_depthEffect), findsNothing);

      await tester.pumpWidget(host());
      expect(find.byKey(_depthEffect), findsOneWidget);
      expect(listEquals(await _pixels(tester), idle), isTrue);
      expect(tester.state(find.byType(Scrollable)), same(scrollable));
    },
  );
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      return (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }))!;
}
