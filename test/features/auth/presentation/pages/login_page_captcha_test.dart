import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/router/app_router.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/core/captcha/captcha_coordinator.dart';
import 'package:he_music_flutter/core/device/device_info_provider.dart';
import 'package:he_music_flutter/core/network/api_dio_provider.dart';
import 'package:he_music_flutter/core/network/captcha_challenge_interceptor.dart';
import 'package:he_music_flutter/features/auth/presentation/pages/captcha_page.dart';

void main() {
  testWidgets('closing captcha restores password login without retrying', (
    tester,
  ) async {
    final router = createAppRouter(AppRoutes.login);
    final adapter = _LoginAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      CaptchaChallengeInterceptor(
        dio: dio,
        coordinator: CaptchaCoordinator(router),
      ),
    );
    addTearDown(router.dispose);
    addTearDown(dio.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWith(_TestConfig.new),
          apiDioProvider.overrideWithValue(dio),
          deviceInfoProvider.overrideWithValue(
            const AsyncData(
              DeviceInfoData(
                deviceId: 'test-device',
                platform: 'android',
                appType: 'flutter',
                appVersion: '1.0.0',
                deviceName: 'Test Device',
              ),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    final submit = find.widgetWithText(FilledButton, '立即登录');
    await tester.enterText(fields.first, 'tester');
    await tester.enterText(fields.last, 'password');

    for (var attempt = 1; attempt <= 2; attempt++) {
      await tester.tap(submit);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(adapter.loginCalls, attempt);
      expect(find.byType(CaptchaPage), findsOneWidget);

      if (attempt == 1) {
        await tester.tap(find.byIcon(Icons.close));
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CaptchaPage), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(tester.widget<TextField>(fields.first).controller!.text, 'tester');
      expect(
        tester.widget<TextField>(fields.last).controller!.text,
        'password',
      );
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Captcha required'), findsNothing);
      expect(find.text('请求已取消'), findsNothing);
      expect(adapter.loginCalls, attempt);
    }
  });
}

class _TestConfig extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial;
}

class _LoginAdapter implements HttpClientAdapter {
  int loginCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final (status, body) = switch (options.path) {
      '/v1/auth/providers' => (200, {'list': <String>[]}),
      '/v1/user/login' => (
        403,
        {
          'reason': 'CAPTCHA_REQUIRED',
          'message': 'Captcha required',
          'metadata': {'scene': '1', 'meta': 'tester'},
        },
      ),
      '/v1/captcha' when options.method == 'GET' => (
        200,
        {
          'session_id': 'session',
          'challenge_id': 'challenge',
          'expires_at': DateTime.now()
              .add(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
          'method': 1,
          'type': 1,
        },
      ),
      _ => throw StateError(
        'Unexpected request: ${options.method} ${options.path}',
      ),
    };
    if (options.path == '/v1/user/login') loginCalls++;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
