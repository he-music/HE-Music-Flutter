import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/core/device/device_info_provider.dart';
import 'package:he_music_flutter/features/auth/presentation/pages/login_page.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _testDeviceInfo = DeviceInfoData(
  deviceId: 'flutter_macos_test-uuid',
  platform: 'macos',
  appType: 'flutter',
  appVersion: '1.0.0',
  deviceName: 'Test Device',
);

void main() {
  testWidgets('pending polls do not rebuild the QR image', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = _LoginPageTestClient.desktop();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.macOS, client: client),
    );
    await tester.pump();
    await tester.tap(find.text('二维码登录'));
    await tester.pump();
    final initialImage = tester.widget<QrImageView>(find.byType(QrImageView));
    for (var index = 0; index < 3; index++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(
        tester.widget<QrImageView>(find.byType(QrImageView)),
        same(initialImage),
      );
    }
    expect(client.statusCallCount, 3);
    expect(client.createQrCallCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('QR polling updates scanned hints, expiry and locale', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = _LoginPageTestClient.desktop();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.macOS, client: client),
    );
    await tester.pump();
    await tester.tap(find.text('二维码登录'));
    await tester.pump();
    client.nextStatus = const QrLoginSessionStatusResult(
      sessionId: 'qls_desktop',
      status: 'scanned',
      checkInterval: 2,
      expiresAt: 1774593600,
      clientName: 'HE Music macOS',
      userHint: '请在手机确认',
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('请在手机确认'), findsOneWidget);
    client.nextStatus = const QrLoginSessionStatusResult(
      sessionId: 'qls_desktop',
      status: 'expired',
      checkInterval: 2,
      expiresAt: 1774593600,
      clientName: 'HE Music macOS',
      userHint: '',
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('请在手机确认'), findsNothing);
    expect(find.text('二维码已过期，请重新扫码'), findsOneWidget);
    expect(find.text('刷新二维码'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LoginPage)),
    );
    (container.read(appConfigProvider.notifier) as _TestAppConfigController)
        .updateLocale('en');
    await tester.pump();
    expect(
      find.text('The QR code expired. Please scan again.'),
      findsOneWidget,
    );
    expect(find.text('Refresh QR Code'), findsOneWidget);
    expect(find.text('二维码已过期，请重新扫码'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('desktop login page defaults to password tab', (tester) async {
    await tester.pumpWidget(
      _buildApp(
        platform: TargetPlatform.macOS,
        client: _LoginPageTestClient.desktop(),
      ),
    );
    await tester.pump();

    expect(find.text('密码登录'), findsOneWidget);
    expect(find.text('二维码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('desktop login page creates qr only after switching tab', (
    tester,
  ) async {
    final client = _LoginPageTestClient.desktop();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.macOS, client: client),
    );
    await tester.pump();

    expect(client.createQrCallCount, 0);

    await tester.tap(find.text('二维码登录'));
    await tester.pump();

    expect(find.byType(QrImageView), findsOneWidget);
    expect(client.createQrCallCount, 1);
  });

  testWidgets('desktop qr polling pauses in background and resumes once', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = _LoginPageTestClient.desktop();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.macOS, client: client),
    );
    await tester.pump();
    await tester.tap(find.text('二维码登录'));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(client.statusCallCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(client.statusCallCount, 1);
    expect(client.lastStatusRequestWasSilent, isTrue);
  });

  testWidgets('desktop login page recreates qr session after reopening', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(() => _TestAppConfigController()),
        onlineApiClientProvider.overrideWithValue(
          _LoginPageTestClient.desktop(),
        ),
        deviceInfoProvider.overrideWithValue(AsyncData(_testDeviceInfo)),
      ],
    );
    addTearDown(container.dispose);
    final client =
        container.read(onlineApiClientProvider) as _LoginPageTestClient;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.macOS),
          home: const LoginPage(redirectLocation: null),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('二维码登录'));
    await tester.pump();

    expect(client.createQrCallCount, 1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.macOS),
          home: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.macOS),
          home: const LoginPage(redirectLocation: null),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('二维码登录'));
    await tester.pump();

    expect(client.createQrCallCount, 2);
  });

  testWidgets(
    'desktop login page shows overlay and refresh only when expired',
    (tester) async {
      final client = _LoginPageTestClient.desktop(
        qrSessionResult: const QrLoginSessionResult(
          sessionId: 'qls_desktop',
          qrContent: 'hemusic://auth/qr?sid=qls_desktop&c=challenge_desktop',
          resultToken: 'result_desktop',
          status: 'expired',
          checkInterval: 2,
          expiresAt: 1774593600,
        ),
      );
      await tester.pumpWidget(
        _buildApp(platform: TargetPlatform.macOS, client: client),
      );
      await tester.pump();

      await tester.tap(find.text('二维码登录'));
      await tester.pump();

      expect(find.text('二维码已过期，请重新扫码'), findsOneWidget);
      expect(find.text('刷新二维码'), findsOneWidget);
    },
  );

  testWidgets('mobile login page supports qr login via tab switch', (
    tester,
  ) async {
    final client = _LoginPageTestClient.desktop();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.android, client: client),
    );
    await tester.pump();

    expect(find.text('扫一扫登录设备'), findsNothing);
    expect(find.text('二维码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(client.createQrCallCount, 0);

    await tester.tap(find.text('二维码登录'));
    await tester.pump();

    expect(find.byType(QrImageView), findsOneWidget);
    expect(client.createQrCallCount, 1);
  });

  testWidgets(
    'mobile tab switch dismisses keyboard and preserves credentials',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _buildApp(
          platform: TargetPlatform.android,
          client: _LoginPageTestClient.desktop(),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'tester');
      await tester.enterText(find.byType(TextField).last, 'password');
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.text('二维码登录'));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('密码登录'));
      await tester.pump();
      expect(find.text('tester'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'password',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('password login keeps keyboard hidden after challenge returns', (
    tester,
  ) async {
    final client = _LoginPageTestClient.mobile();
    await tester.pumpWidget(
      _buildApp(platform: TargetPlatform.android, client: client),
    );
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'tester');
    await tester.enterText(fields.at(1), 'password');
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.widgetWithText(FilledButton, '立即登录'));
    await tester.pump();

    expect(client.loginCallCount, 1);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<TextField>(fields.at(0)).canRequestFocus, isFalse);
    expect(tester.widget<TextField>(fields.at(1)).canRequestFocus, isFalse);

    final navigator = Navigator.of(tester.element(find.byType(LoginPage)));
    final challengeRoute = navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('验证码验证')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await challengeRoute;

    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('沉浸式皮肤下登录页保留内容但不渲染旧渐变', (tester) async {
    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.forest,
    ).resolve(AppSkinRegistry.citySoundCreatorId);

    await tester.pumpWidget(
      _buildApp(
        platform: TargetPlatform.android,
        client: _LoginPageTestClient.mobile(),
        theme: AppTheme.light(skin),
      ),
    );
    await tester.pump();

    expect(find.text('登录'), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).gradient is LinearGradient,
      ),
      findsNothing,
    );
  });
}

Widget _buildApp({
  required TargetPlatform platform,
  required OnlineApiClient client,
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWith(() => _TestAppConfigController()),
      onlineApiClientProvider.overrideWithValue(client),
      deviceInfoProvider.overrideWithValue(AsyncData(_testDeviceInfo)),
    ],
    child: MaterialApp(
      theme: (theme ?? ThemeData()).copyWith(platform: platform),
      home: const LoginPage(redirectLocation: null),
    ),
  );
}

class _TestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial;
  }

  void updateLocale(String locale) =>
      state = state.copyWith(localeCode: locale);
}

class _LoginPageTestClient extends OnlineApiClient {
  _LoginPageTestClient._({
    required this.providers,
    required this.qrSessionResult,
  }) : super(Dio());

  final List<String> providers;
  final QrLoginSessionResult qrSessionResult;
  int createQrCallCount = 0;
  int statusCallCount = 0;
  int loginCallCount = 0;
  bool? lastStatusRequestWasSilent;
  QrLoginSessionStatusResult? nextStatus;
  final Completer<Map<String, dynamic>> _loginCompleter = Completer();

  factory _LoginPageTestClient.desktop({
    QrLoginSessionResult? qrSessionResult,
  }) {
    return _LoginPageTestClient._(
      providers: const <String>[],
      qrSessionResult:
          qrSessionResult ??
          const QrLoginSessionResult(
            sessionId: 'qls_desktop',
            qrContent: 'hemusic://auth/qr?sid=qls_desktop&c=challenge_desktop',
            resultToken: 'result_desktop',
            status: 'pending',
            checkInterval: 2,
            expiresAt: 1774593600,
          ),
    );
  }

  factory _LoginPageTestClient.mobile() {
    return _LoginPageTestClient._(
      providers: const <String>[],
      qrSessionResult: const QrLoginSessionResult(
        sessionId: '',
        qrContent: '',
        resultToken: '',
        status: '',
        checkInterval: 0,
        expiresAt: 0,
      ),
    );
  }

  @override
  Future<List<String>> listAuthProviders() async {
    return providers;
  }

  @override
  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    Map<String, dynamic>? deviceInfo,
  }) {
    loginCallCount += 1;
    return _loginCompleter.future;
  }

  @override
  Future<QrLoginSessionResult> createQrLoginSession({
    required String clientType,
    required String clientName,
    required String scene,
    Map<String, dynamic>? deviceInfo,
  }) async {
    createQrCallCount += 1;
    return qrSessionResult;
  }

  @override
  Future<QrLoginSessionStatusResult> getQrLoginSessionStatus({
    required String sessionId,
    bool silentErrorMessage = false,
  }) async {
    statusCallCount += 1;
    lastStatusRequestWasSilent = silentErrorMessage;
    return nextStatus ??
        const QrLoginSessionStatusResult(
          sessionId: 'qls_desktop',
          status: 'pending',
          checkInterval: 2,
          expiresAt: 1774593600,
          clientName: 'HE Music macOS',
          userHint: '等待扫码',
        );
  }
}
