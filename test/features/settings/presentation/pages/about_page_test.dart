import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/app_navigation_service.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/about_page.dart';
import 'package:he_music_flutter/features/update/domain/entities/update_check_result.dart';
import 'package:he_music_flutter/features/update/domain/entities/update_current_app_info.dart';
import 'package:he_music_flutter/features/update/domain/entities/update_version.dart';
import 'package:he_music_flutter/features/update/domain/repositories/update_repository.dart';
import 'package:he_music_flutter/features/update/presentation/providers/update_providers.dart';
import 'package:he_music_flutter/shared/widgets/app_list_tile.dart';
import 'package:toastification/toastification.dart';

void main() {
  testWidgets('about page shows a logo and no arrows on unavailable links', (
    tester,
  ) async {
    await _pumpAboutPage(tester);

    expect(find.byKey(const ValueKey<String>('about-logo')), findsOneWidget);
    for (final label in ['版本更新记录', 'GitHub Release']) {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(AppListTile),
      );
      final tile = tester.widget<AppListTile>(row);
      expect(tile.enabled, isFalse);
      expect(tile.showChevron, isFalse);
    }
  });

  testWidgets('latest update status shows a Toastification message', (
    tester,
  ) async {
    await _pumpAboutPage(tester);

    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();

    _expectToast('当前已是最新版本');
    await _dismissToasts(tester);
  });

  testWidgets('failed update status shows a Toastification error', (
    tester,
  ) async {
    await _pumpAboutPage(tester, failure: StateError('检查更新测试失败'));

    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();

    _expectToast('Bad state: 检查更新测试失败');
    await _dismissToasts(tester);
  });
}

void _expectToast(String message) {
  expect(
    find.descendant(
      of: find.byType(ToastificationTheme),
      matching: find.text(message),
    ),
    findsOneWidget,
  );
  expect(find.byType(SnackBar), findsNothing);
}

Future<void> _pumpAboutPage(WidgetTester tester, {StateError? failure}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAppInfoProvider.overrideWith(
          (ref) async => const UpdateCurrentAppInfo(
            appName: 'HE Music',
            version: '1.0.0',
            buildNumber: '1',
          ),
        ),
        updateRepositoryProvider.overrideWithValue(_UpdateRepository(failure)),
      ],
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        theme: ThemeData(platform: TargetPlatform.android),
        home: const Scaffold(body: AboutPage()),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _dismissToasts(WidgetTester tester) async {
  toastification.dismissAll(delayForAnimation: false);
  await tester.pumpAndSettle();
}

class _UpdateRepository extends Fake implements UpdateRepository {
  _UpdateRepository(this.failure);

  final StateError? failure;

  @override
  Future<UpdateCheckResult> checkForUpdates({
    required UpdateVersion currentVersion,
  }) async {
    final error = failure;
    if (error != null) throw error;
    return const UpdateCheckResult.latest();
  }
}
