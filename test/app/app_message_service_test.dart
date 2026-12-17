import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/app_message_service.dart';
import 'package:he_music_flutter/app/app_navigation_service.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:toastification/toastification.dart';

void main() {
  for (final (platform, width, style) in [
    (TargetPlatform.android, 400.0, AppUiStyle.material),
    (TargetPlatform.android, 1000.0, AppUiStyle.cupertino),
    (TargetPlatform.iOS, 400.0, AppUiStyle.cupertino),
    (TargetPlatform.iOS, 1000.0, AppUiStyle.material),
  ]) {
    testWidgets('$platform $style uses a centered toast below the safe area', (
      tester,
    ) async {
      await _pumpHost(tester, width: width, platform: platform, style: style);
      AppMessageService.showInfo('Mobile update');
      await tester.pumpAndSettle();

      final toast = find.byType(ToastificationTheme);
      expect(toast, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.getCenter(toast).dx, closeTo(width / 2, 1));
      expect(tester.getTopLeft(toast).dy, inInclusiveRange(32, 100));
      await _dismiss(tester);
    });
  }

  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    testWidgets('$platform shows its toast in the top-right', (tester) async {
      await _pumpHost(tester, width: 800, platform: platform);
      AppMessageService.showWarning('Desktop warning');
      await tester.pumpAndSettle();
      final toast = find.byType(ToastificationTheme);
      expect(toast, findsOneWidget);
      expect(tester.getCenter(toast).dx, greaterThan(550));
      expect(tester.getTopLeft(toast).dy, lessThan(100));
      await _dismiss(tester);
    });
  }

  testWidgets('empty messages are ignored and duplicates keep the same toast', (
    tester,
  ) async {
    await _pumpHost(tester);
    AppMessageService.showError('  ');
    await tester.pump();
    expect(find.byType(ToastificationTheme), findsNothing);

    AppMessageService.showError('Repeated error');
    await tester.pumpAndSettle();
    final text = find.text('Repeated error');
    final first = tester.element(text);
    AppMessageService.showError(' Repeated error ');
    await tester.pumpAndSettle();
    expect(text, findsOneWidget);
    expect(tester.element(text), same(first));
    await _dismiss(tester);

    final firstOverlay = rootNavigatorKey.currentState!.overlay;
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpHost(tester);
    expect(rootNavigatorKey.currentState!.overlay, isNot(same(firstOverlay)));
    AppMessageService.showError('Repeated error');
    await tester.pumpAndSettle();
    expect(text, findsOneWidget);
    await _dismiss(tester);
  });

  testWidgets('messages requested in the same frame keep only the last toast', (
    tester,
  ) async {
    await _pumpHost(tester);
    AppMessageService.showWarning('Earlier warning');
    AppMessageService.showSuccess('Latest result');
    await tester.pumpAndSettle();
    expect(find.text('Earlier warning'), findsNothing);
    expect(find.text('Latest result'), findsOneWidget);
    expect(find.byType(ToastificationTheme), findsOneWidget);
    await _dismiss(tester);
  });

  testWidgets('a transient toast announces itself and expires', (tester) async {
    await _pumpHost(tester);
    AppMessageService.showInfo('Transient message');
    await tester.pumpAndSettle();
    final message = find.text('Transient message');
    final semantics = tester.widgetList<Semantics>(
      find.ancestor(of: message, matching: find.byType(Semantics)),
    );
    expect(
      semantics.any((widget) => widget.properties.liveRegion == true),
      isTrue,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(message, findsNothing);
  });

  testWidgets('accessible action survives theme changes and runs once', (
    tester,
  ) async {
    final style = ValueNotifier(AppUiStyle.material);
    final brightness = ValueNotifier(Brightness.light);
    final platform = ValueNotifier(TargetPlatform.android);
    addTearDown(style.dispose);
    addTearDown(brightness.dispose);
    addTearDown(platform.dispose);
    await _pumpHost(
      tester,
      width: 800,
      styleListenable: style,
      brightness: brightness,
      platformListenable: platform,
      accessibleNavigation: true,
    );
    var actions = 0;
    AppMessageService.showError(
      'Actionable toast',
      actionLabel: 'Retry',
      onAction: () => actions++,
    );
    await tester.pumpAndSettle();
    final toast = find.byType(ToastificationTheme);
    expect(tester.getCenter(toast).dx, closeTo(400, 1));
    style.value = AppUiStyle.cupertino;
    brightness.value = Brightness.dark;
    platform.value = TargetPlatform.macOS;
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Actionable toast'), findsOneWidget);
    expect(tester.getCenter(toast).dx, greaterThan(550));
    final colors = tester
        .widgetList<Container>(
          find.descendant(of: toast, matching: find.byType(Container)),
        )
        .map((widget) => widget.decoration)
        .whereType<BoxDecoration>()
        .map((decoration) => decoration.color?.toARGB32());
    expect(
      colors,
      contains(ThemeData.dark().colorScheme.surfaceContainerHigh.toARGB32()),
    );
    final callback = tester
        .widget<CupertinoButton>(
          find.ancestor(
            of: find.text('Retry'),
            matching: find.byType(CupertinoButton),
          ),
        )
        .onPressed!;
    callback();
    callback();
    await tester.pumpAndSettle();
    expect(actions, 1);
    expect(find.text('Actionable toast'), findsNothing);
  });
}

Future<void> _pumpHost(
  WidgetTester tester, {
  double width = 400,
  TargetPlatform platform = TargetPlatform.android,
  ValueNotifier<TargetPlatform>? platformListenable,
  AppUiStyle style = AppUiStyle.material,
  bool accessibleNavigation = false,
  ValueNotifier<AppUiStyle>? styleListenable,
  ValueNotifier<Brightness>? brightness,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  tester.view.viewPadding = const FakeViewPadding(top: 32);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ListenableBuilder(
      listenable: Listenable.merge([
        styleListenable,
        brightness,
        platformListenable,
      ]),
      builder: (context, _) => MaterialApp(
        navigatorKey: rootNavigatorKey,
        theme: ThemeData(
          platform: platformListenable?.value ?? platform,
          brightness: brightness?.value,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(accessibleNavigation: accessibleNavigation),
          child: AppUiStyleScope(
            style: styleListenable?.value ?? style,
            child: child!,
          ),
        ),
        home: const Scaffold(body: SizedBox.expand()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _dismiss(WidgetTester tester) async {
  toastification.dismissAll(delayForAnimation: false);
  await tester.pumpAndSettle();
}
