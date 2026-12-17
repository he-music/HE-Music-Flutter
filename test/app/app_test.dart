import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:he_music_flutter/app/app.dart';
import 'package:he_music_flutter/app/app_navigation_service.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_data_source.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_environment.dart';
import 'package:he_music_flutter/app/config/app_theme_mode.dart';
import 'package:he_music_flutter/app/i18n/app_i18n.dart';
import 'package:he_music_flutter/app/router/app_router.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/app/startup/app_startup_provider.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_background.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/core/network/token_refresh_interceptor.dart';
import 'package:he_music_flutter/features/update/domain/entities/update_state.dart';
import 'package:he_music_flutter/features/update/presentation/controllers/update_controller.dart';
import 'package:he_music_flutter/features/update/presentation/providers/update_providers.dart';
import 'package:he_music_flutter/shared/widgets/animated_skeleton.dart';
import 'package:he_music_flutter/shared/widgets/underline_tab.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:he_music_flutter/shared/widgets/app_shell.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/home/presentation/widgets/discover_home_tab.dart';
import 'package:he_music_flutter/features/auth/presentation/pages/login_page.dart';
import 'package:he_music_flutter/shared/widgets/app_back_button.dart';

void main() {
  setUpAll(AppEnvironment.initialize);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('app uses dark status bar icons for light theme by default', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(themeMode: AppThemeMode.light));
    await tester.pump();

    final overlayStyle = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byWidgetPredicate(
            (widget) => widget is AnnotatedRegion<SystemUiOverlayStyle>,
          ),
        )
        .first
        .value;

    expect(overlayStyle.statusBarIconBrightness, Brightness.dark);
    expect(overlayStyle.statusBarBrightness, Brightness.light);
    expect(overlayStyle.statusBarColor, Colors.transparent);
  });

  testWidgets('app uses light status bar icons for dark theme by default', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(themeMode: AppThemeMode.dark));
    await tester.pump();

    final overlayStyle = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byWidgetPredicate(
            (widget) => widget is AnnotatedRegion<SystemUiOverlayStyle>,
          ),
        )
        .first
        .value;

    expect(overlayStyle.statusBarIconBrightness, Brightness.light);
    expect(overlayStyle.statusBarBrightness, Brightness.dark);
    expect(overlayStyle.statusBarColor, Colors.transparent);
  });

  testWidgets('app follows system locale when locale code is system', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(themeMode: AppThemeMode.light, localeCode: 'system'),
    );
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.locale, isNull);
  });

  testWidgets('locale-code translations follow the system locale', (
    tester,
  ) async {
    tester.binding.platformDispatcher.localeTestValue = const Locale('en');
    addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);

    expect(AppI18n.tByLocaleCode('system', 'startup.loading'), 'Starting');
  });

  testWidgets('app ignores unrelated config but still updates locale', (
    tester,
  ) async {
    late _MutableAppConfigController controller;
    final router = GoRouter(
      routes: <GoRoute>[
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: SizedBox.shrink()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWith(() {
            controller = _MutableAppConfigController();
            return controller;
          }),
          appRouterProvider.overrideWithValue(router),
        ],
        child: const HeMusicApp(),
      ),
    );
    await tester.pump();

    final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    controller.updateAuthToken('updated-token');
    await tester.pump();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)),
      same(initialApp),
    );

    controller.updateLocale('en');
    await tester.pump();

    final localizedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(localizedApp, isNot(same(initialApp)));
    expect(localizedApp.locale, const Locale('en'));
  });

  for (final systemReducedMotion in [false, true]) {
    testWidgets(
      'skin animation toggle preserves system motion and page animations ($systemReducedMotion)',
      (tester) async {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: systemReducedMotion);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        late _MutableAppConfigController controller;
        final router = GoRouter(
          routes: <GoRoute>[
            GoRoute(
              path: '/',
              builder: (context, state) => Scaffold(
                body: Column(
                  children: <Widget>[
                    Builder(
                      builder: (context) => TickerMode(
                        enabled: !MediaQuery.disableAnimationsOf(context),
                        child: const SkeletonBox(width: 104, height: 20),
                      ),
                    ),
                    UnderlineTab(
                      label: 'Tab',
                      selected: true,
                      enabled: true,
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWith(() {
                controller = _MutableAppConfigController();
                return controller;
              }),
              appRouterProvider.overrideWithValue(router),
            ],
            child: const HeMusicApp(),
          ),
        );
        await tester.pump();

        final skeleton = find.byType(SkeletonBox);
        final animationBuilder = find.descendant(
          of: skeleton,
          matching: find.byType(AnimatedBuilder),
        );
        final animation =
            tester.widget<AnimatedBuilder>(animationBuilder).listenable
                as Animation<double>;
        final underline = find.descendant(
          of: find.byType(UnderlineTab),
          matching: find.byType(AnimatedContainer),
        );
        for (final skinAnimation in [false, true]) {
          controller.updateSkinAnimation(skinAnimation);
          await tester.pump();
          expect(
            tester
                .widget<AppSkinBackgroundLayer>(
                  find.byType(AppSkinBackgroundLayer),
                )
                .enableAnimation,
            skinAnimation,
          );
          expect(
            MediaQuery.disableAnimationsOf(tester.element(skeleton)),
            systemReducedMotion,
          );
          expect(
            tester.widget<AnimatedContainer>(underline).duration,
            systemReducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
          );
          final progress = animation.value;
          await tester.pump(const Duration(milliseconds: 700));
          expect(
            animation.value,
            systemReducedMotion ? progress : isNot(progress),
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('app installs one fixed skin background below route content', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(themeMode: AppThemeMode.light));
    await tester.pump();

    expect(find.byType(AppSkinBackgroundLayer), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(AppSkinBackgroundLayer),
        matching: find.byType(Stack),
      ),
      findsWidgets,
    );
  });

  testWidgets('startup loading omits legacy gradient for immersive skin', (
    tester,
  ) async {
    final startup = Completer<void>();
    final router = _createStartupTestRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      _buildStartupLoadingApp(
        router: router,
        startup: startup,
        skinId: 'city_sound_creator',
      ),
    );
    await tester.pump();

    expect(find.text('HE-Music'), findsOneWidget);
    expect(_legacyGradientFinder, findsNothing);
  });

  testWidgets('startup loading keeps legacy gradient for classic skin', (
    tester,
  ) async {
    final startup = Completer<void>();
    final router = _createStartupTestRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      _buildStartupLoadingApp(
        router: router,
        startup: startup,
        skinId: 'classic',
      ),
    );
    await tester.pump();

    expect(_legacyGradientFinder, findsOneWidget);
  });

  testWidgets('startup 401 pushes login and system back returns home', (
    tester,
  ) async {
    final router = _createStartupTestRouter();
    addTearDown(router.dispose);
    final unauthorized = DioException(
      requestOptions: RequestOptions(path: '/v1/platforms'),
      response: Response<void>(
        requestOptions: RequestOptions(path: '/v1/platforms'),
        statusCode: 401,
      ),
      type: DioExceptionType.badResponse,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWith(
            () => _TestAppConfigController(
              themeMode: AppThemeMode.light,
              localeCode: 'zh',
            ),
          ),
          appRouterProvider.overrideWithValue(router),
          appStartupProvider.overrideWith(
            (ref) => Future<void>.error(unauthorized),
          ),
          appConfigDataSourceProvider.overrideWithValue(
            const _TestAppConfigDataSource(autoCheckUpdates: false),
          ),
        ],
        child: const HeMusicApp(enableStartupGateInTests: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录页'), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.login);
    expect(router.state.uri.queryParameters['redirect'], AppRoutes.home);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('首页'), findsOneWidget);
    expect(router.state.uri.path, AppRoutes.home);
  });

  for (final size in const [Size(390, 844), Size(1024, 768)]) {
    for (final systemBack in [true, false]) {
      testWidgets(
        'startup 401 returns to home at $size, systemBack=$systemBack',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final router = _createStartupTestRouter(withShell: true);
          addTearDown(router.dispose);
          final request = RequestOptions(path: '/v1/platforms');
          final unauthorized = DioException(
            requestOptions: request,
            response: Response<void>(requestOptions: request, statusCode: 401),
            type: DioExceptionType.badResponse,
          );
          final api = _UnauthorizedPlatformsApi(unauthorized);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appConfigProvider.overrideWith(
                  _HydratedTestAppConfigController.new,
                ),
                appRouterProvider.overrideWithValue(router),
                playerControllerProvider.overrideWith(
                  _EmptyPlayerController.new,
                ),
                onlineApiClientProvider.overrideWithValue(api),
                appConfigDataSourceProvider.overrideWithValue(
                  const _TestAppConfigDataSource(autoCheckUpdates: false),
                ),
              ],
              child: const HeMusicApp(enableStartupGateInTests: true),
            ),
          );
          for (var frame = 0; frame < 40; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(
            api.calls,
            1,
            reason:
                'Opening login must not retry platform loading from the covered home.',
          );
          expect(router.state.uri.path, AppRoutes.login);
          expect(find.byType(LoginPage), findsOneWidget);
          if (systemBack) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.byType(AppBackButton));
          }
          for (var frame = 0; frame < 40; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(router.state.uri.path, AppRoutes.home);
          expect(find.byType(DiscoverHomeTab), findsOneWidget);
          expect(api.calls, 1);
          await tester.tap(
            find.text(AppI18n.tByLocaleCode('zh', 'home.retry')),
          );
          for (var frame = 0; frame < 20; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(
            api.calls,
            2,
            reason: 'The home retry button must still refresh platforms.',
          );
          expect(router.state.uri.path, AppRoutes.home);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final scenario in [
    (
      name: 'HTTP 500',
      status: 500,
      type: DioExceptionType.badResponse,
      extra: <String, dynamic>{},
    ),
    (
      name: 'timeout',
      status: null,
      type: DioExceptionType.receiveTimeout,
      extra: <String, dynamic>{},
    ),
    (
      name: 'offline',
      status: null,
      type: DioExceptionType.connectionError,
      extra: <String, dynamic>{},
    ),
    (
      name: 'temporary refresh failure',
      status: 401,
      type: DioExceptionType.badResponse,
      extra: <String, dynamic>{'skipUnauthorizedRedirect': true},
    ),
    (
      name: 'replayed request failure',
      status: 401,
      type: DioExceptionType.badResponse,
      extra: <String, dynamic>{'tokenRefreshed': true},
    ),
  ]) {
    testWidgets(
      'startup ${scenario.name} keeps restored tokens and retries without login',
      (tester) async {
        globalTokenHolder.accessToken = null;
        globalTokenHolder.refreshToken = null;
        globalTokenHolder.expiresAt = null;
        addTearDown(() {
          globalTokenHolder.accessToken = null;
          globalTokenHolder.refreshToken = null;
          globalTokenHolder.expiresAt = null;
        });
        final router = _createStartupTestRouter();
        addTearDown(router.dispose);
        final request = RequestOptions(
          path: '/v1/platforms',
          extra: scenario.extra,
        );
        final error = DioException(
          requestOptions: request,
          type: scenario.type,
          response: scenario.status == null
              ? null
              : Response<void>(
                  requestOptions: request,
                  statusCode: scenario.status,
                ),
        );
        var attempts = 0;
        final container = ProviderContainer(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            appConfigDataSourceProvider.overrideWithValue(
              const _TestAppConfigDataSource(
                autoCheckUpdates: false,
                authToken: 'saved-access',
                refreshToken: 'saved-refresh',
              ),
            ),
            appStartupProvider.overrideWith((ref) async {
              if (++attempts == 1) throw error;
            }),
          ],
        );
        addTearDown(container.dispose);
        await tester.runAsync(
          () => container.read(appConfigProvider.notifier).waitUntilHydrated(),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const HeMusicApp(enableStartupGateInTests: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('启动失败'), findsOneWidget);
        expect(find.text('登录页'), findsNothing);
        expect(router.routeInformationProvider.value.uri.path, AppRoutes.home);
        expect(container.read(appConfigProvider).authToken, 'saved-access');
        expect(container.read(appConfigProvider).refreshToken, 'saved-refresh');
        expect(globalTokenHolder.accessToken, 'saved-access');
        expect(globalTokenHolder.refreshToken, 'saved-refresh');

        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(find.text('首页'), findsOneWidget);
        expect(router.state.uri.path, AppRoutes.home);
        expect(attempts, 2);
        expect(container.read(appConfigProvider).authToken, 'saved-access');
        expect(container.read(appConfigProvider).refreshToken, 'saved-refresh');
      },
    );
  }

  testWidgets(
    'startup network error exhausts automatic retries then manual retry shows home',
    (tester) async {
      final router = _createStartupTestRouter();
      final apiClient = _RetryOnlineApiClient();
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(
              _HydratedTestAppConfigController.new,
            ),
            appRouterProvider.overrideWithValue(router),
            onlineApiClientProvider.overrideWithValue(apiClient),
            appConfigDataSourceProvider.overrideWithValue(
              const _TestAppConfigDataSource(autoCheckUpdates: false),
            ),
          ],
          child: const HeMusicApp(enableStartupGateInTests: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('启动失败'), findsOneWidget);
      expect(apiClient.fetchPlatformsCallCount, 3);

      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('正在启动'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(apiClient.fetchPlatformsCallCount, 4);

      apiClient.retryResult.complete();
      await tester.pumpAndSettle();

      expect(find.text('首页'), findsOneWidget);
      expect(apiClient.fetchPlatformsCallCount, 4);
    },
  );

  testWidgets('startup transform timeout shows timeout guidance', (
    tester,
  ) async {
    final router = _createStartupTestRouter();
    addTearDown(router.dispose);
    final timeout = DioException.transformTimeout(
      timeout: const Duration(seconds: 1),
      requestOptions: RequestOptions(path: '/v1/platforms'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWith(
            () => _TestAppConfigController(
              themeMode: AppThemeMode.light,
              localeCode: 'zh',
            ),
          ),
          appRouterProvider.overrideWithValue(router),
          appStartupProvider.overrideWith((ref) => Future<void>.error(timeout)),
          appConfigDataSourceProvider.overrideWithValue(
            const _TestAppConfigDataSource(autoCheckUpdates: false),
          ),
        ],
        child: const HeMusicApp(enableStartupGateInTests: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('网络连接超时，请检查网络后重试。'), findsOneWidget);
  });

  for (final unavailable in [false, true]) {
    testWidgets(
      'local routes remain available while platforms are ${unavailable ? 'failed' : 'loading'}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(480, 320));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = _createStartupTestRouter();
        addTearDown(router.dispose);
        final platforms = Completer<void>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appRouterProvider.overrideWithValue(router),
              appConfigProvider.overrideWith(
                _HydratedTestAppConfigController.new,
              ),
              appConfigDataSourceProvider.overrideWithValue(
                const _TestAppConfigDataSource(autoCheckUpdates: false),
              ),
              appLocalStartupProvider.overrideWith((ref) async {}),
              appStartupProvider.overrideWith((ref) => platforms.future),
            ],
            child: const HeMusicApp(enableStartupGateInTests: true),
          ),
        );
        if (unavailable) {
          platforms.completeError(
            DioException(
              requestOptions: RequestOptions(path: '/v1/platforms'),
              type: DioExceptionType.connectionError,
            ),
          );
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('已下载'));
        await tester.pump();
        await tester.tap(find.text('已下载'));
        await tester.pumpAndSettle();
        expect(find.text('下载内容'), findsOneWidget);
        router.go(AppRoutes.library);
        await tester.pumpAndSettle();
        expect(find.text('本地内容'), findsOneWidget);
        router.go(AppRoutes.onlineSearch);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.text('在线搜索内容'), findsNothing);
        if (!unavailable) {
          platforms.complete();
          await tester.pumpAndSettle();
          expect(find.text('在线搜索内容'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'refreshing usable platform metadata keeps the current page mounted',
    (tester) async {
      final router = _createStartupTestRouter();
      addTearDown(router.dispose);
      final platforms = _RefreshablePlatforms();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            appConfigProvider.overrideWith(
              _HydratedTestAppConfigController.new,
            ),
            appConfigDataSourceProvider.overrideWithValue(
              const _TestAppConfigDataSource(autoCheckUpdates: false),
            ),
            onlinePlatformsProvider.overrideWith(() => platforms),
          ],
          child: const HeMusicApp(enableStartupGateInTests: true),
        ),
      );
      await tester.pumpAndSettle();
      final home = tester.element(find.text('首页'));
      platforms.publish();
      await tester.pump();
      expect(tester.element(find.text('首页')), same(home));
      await tester.pumpAndSettle();
      expect(tester.element(find.text('首页')), same(home));
    },
  );

  testWidgets('startup checks updates only after initialization completes', (
    tester,
  ) async {
    final startup = Completer<void>();
    final router = _createStartupTestRouter();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(
          () => _TestAppConfigController(
            themeMode: AppThemeMode.light,
            localeCode: 'zh',
          ),
        ),
        appConfigDataSourceProvider.overrideWithValue(
          const _TestAppConfigDataSource(autoCheckUpdates: true),
        ),
        appRouterProvider.overrideWithValue(router),
        appStartupProvider.overrideWith((ref) => startup.future),
        updateControllerProvider.overrideWith(_CountingUpdateController.new),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const HeMusicApp(enableStartupGateInTests: true),
      ),
    );
    await tester.pump();

    final controller =
        container.read(updateControllerProvider.notifier)
            as _CountingUpdateController;
    expect(controller.checkCount, 0);

    startup.complete();
    await tester.pump();
    await tester.pump();

    expect(controller.checkCount, 1);
  });
}

GoRouter _createStartupTestRouter({bool withShell = false}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    routes: <RouteBase>[
      if (withShell)
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: AppRoutes.home,
                  builder: (_, _) => const DiscoverHomeTab(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: AppRoutes.my,
                  builder: (_, _) => const Scaffold(body: Text('我的页')),
                ),
              ],
            ),
          ],
        )
      else
        GoRoute(
          path: AppRoutes.home,
          builder: (context, state) => const Scaffold(body: Text('首页')),
        ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => withShell
            ? LoginPage(redirectLocation: state.uri.queryParameters['redirect'])
            : const Scaffold(body: Text('登录页')),
      ),
      GoRoute(
        path: AppRoutes.library,
        builder: (_, _) => const Scaffold(body: Text('本地内容')),
      ),
      GoRoute(
        path: AppRoutes.downloads,
        builder: (_, _) => const Scaffold(body: Text('下载内容')),
      ),
      GoRoute(
        path: AppRoutes.onlineSearch,
        builder: (_, _) => const Scaffold(body: Text('在线搜索内容')),
      ),
    ],
  );
}

Widget _buildApp({required AppThemeMode themeMode, String localeCode = 'zh'}) {
  final router = GoRouter(
    routes: <GoRoute>[
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: SizedBox.shrink()),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWith(
        () => _TestAppConfigController(
          themeMode: themeMode,
          localeCode: localeCode,
        ),
      ),
      appRouterProvider.overrideWithValue(router),
    ],
    child: const HeMusicApp(),
  );
}

Widget _buildStartupLoadingApp({
  required GoRouter router,
  required Completer<void> startup,
  required String skinId,
}) {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWith(
        () => _TestAppConfigController(
          themeMode: AppThemeMode.light,
          localeCode: 'zh',
          skinId: skinId,
        ),
      ),
      appRouterProvider.overrideWithValue(router),
      appStartupProvider.overrideWith((ref) => startup.future),
      appConfigDataSourceProvider.overrideWithValue(
        const _TestAppConfigDataSource(autoCheckUpdates: false),
      ),
    ],
    child: const HeMusicApp(enableStartupGateInTests: true),
  );
}

final Finder _legacyGradientFinder = find.byWidgetPredicate(
  (widget) =>
      widget is DecoratedBox &&
      widget.decoration is BoxDecoration &&
      (widget.decoration as BoxDecoration).gradient is LinearGradient,
);

class _UnauthorizedPlatformsApi extends OnlineApiClient {
  _UnauthorizedPlatformsApi(this.error) : super(Dio());
  final DioException error;
  int calls = 0;

  @override
  Future<List<String>> listAuthProviders() async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchPlatforms({
    bool silentErrorMessage = false,
  }) async {
    calls++;
    throw error;
  }
}

class _EmptyPlayerController extends PlayerController {
  @override
  PlayerPlaybackState build() =>
      PlayerPlaybackState.initial(const <PlayerTrack>[]);
  @override
  Future<void> initialize() async {}
}

class _TestAppConfigController extends AppConfigController {
  _TestAppConfigController({
    required this.themeMode,
    required this.localeCode,
    this.skinId = 'classic',
  });

  final AppThemeMode themeMode;
  final String localeCode;
  final String skinId;

  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(
      localeCode: localeCode,
      themeMode: themeMode,
      skinId: skinId,
    );
  }
}

class _HydratedTestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(localeCode: 'zh');
  }

  @override
  Future<void> waitUntilHydrated() => Future<void>.value();
}

class _MutableAppConfigController extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(localeCode: 'zh');

  void updateAuthToken(String value) {
    state = state.copyWith(authToken: value);
  }

  void updateLocale(String value) {
    state = state.copyWith(localeCode: value);
  }

  void updateSkinAnimation(bool value) {
    state = state.copyWith(enableSkinAnimation: value);
  }
}

class _TestAppConfigDataSource extends AppConfigDataSource {
  const _TestAppConfigDataSource({
    required this.autoCheckUpdates,
    this.authToken,
    this.refreshToken,
  });

  final bool autoCheckUpdates;
  final String? authToken;
  final String? refreshToken;

  @override
  Future<AppConfigState> load() async {
    return AppConfigState.initial.copyWith(
      autoCheckUpdates: autoCheckUpdates,
      authToken: authToken,
      refreshToken: refreshToken,
    );
  }
}

class _CountingUpdateController extends UpdateController {
  int checkCount = 0;

  @override
  UpdateState build() => UpdateState.initial;

  @override
  Future<void> checkForUpdates() async {
    checkCount += 1;
  }
}

class _RefreshablePlatforms extends OnlinePlatformsController {
  List<OnlinePlatform> _platforms() => [
    OnlinePlatform(
      id: 'qq',
      name: 'QQ',
      shortName: 'QQ',
      status: 1,
      featureSupportFlag: BigInt.one,
    ),
  ];
  @override
  Future<List<OnlinePlatform>> build() async => _platforms();
  void publish() => state = AsyncData(_platforms());
}

class _RetryOnlineApiClient extends OnlineApiClient {
  _RetryOnlineApiClient() : super(Dio());

  int fetchPlatformsCallCount = 0;
  final retryResult = Completer<void>();

  @override
  Future<List<Map<String, dynamic>>> fetchPlatforms({
    bool silentErrorMessage = false,
  }) async {
    fetchPlatformsCallCount += 1;
    if (fetchPlatformsCallCount <= 3) {
      throw DioException(
        requestOptions: RequestOptions(path: '/v1/platforms'),
        type: DioExceptionType.connectionError,
      );
    }
    await retryResult.future;
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'qq',
        'name': 'QQ',
        'shortname': 'QQ',
        'status': 1,
        'feature_support_flag': 0,
      },
    ];
  }
}
