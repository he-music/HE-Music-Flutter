import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/network/auth_token_interceptor.dart';
import 'package:he_music_flutter/core/network/unauthorized_redirect_interceptor.dart';
import 'package:he_music_flutter/core/network/token_refresh_interceptor.dart';

const _testDeviceInfo = <String, dynamic>{
  'device_id': 'flutter_macos_test-uuid',
  'platform': 'macos',
  'app_type': 'flutter',
  'app_version': '1.0.0',
  'device_name': 'Test Mac',
};

void main() {
  group('TokenRefreshInterceptor', () {
    for (final scenario in [
      (
        status: 401,
        body: <String, dynamic>{'reason': 'INVALID_REFRESH_TOKEN'},
        clear: true,
      ),
      (
        status: 401,
        body: <String, dynamic>{'reason': 'UNAUTHORIZED'},
        clear: false,
      ),
      (
        status: 503,
        body: <String, dynamic>{'reason': 'UNAVAILABLE'},
        clear: false,
      ),
      (
        status: 500,
        body: <String, dynamic>{'reason': 'INVALID_REFRESH_TOKEN'},
        clear: false,
      ),
      (status: 200, body: <String, dynamic>{}, clear: false),
      (status: 200, body: <String, dynamic>{'code': 401}, clear: false),
    ]) {
      test('刷新 ${scenario.status} ${scenario.body} 仅明确失效时清除凭据', () async {
        final server = await _TokenRefreshTestServer.start(
          initialRequestTarget: 1,
          refreshStatus: scenario.status,
          refreshBody: scenario.body,
        );
        final holder = TokenHolder(
          accessToken: 'expired-token',
          refreshToken: 'refresh-token',
        );
        final dio = _createDio(
          server.baseUrl,
          holder,
          TokenRefreshCoordinator(holder),
          [],
        );
        var unauthorizedCount = 0;
        dio.interceptors.add(
          UnauthorizedRedirectInterceptor(
            readCurrentLocation: () => '/',
            onUnauthorized: (_) {
              unauthorizedCount++;
              holder.accessToken = null;
              holder.refreshToken = null;
            },
          ),
        );
        try {
          await expectLater(
            dio.get<dynamic>('/v1/user/info'),
            throwsA(isA<DioException>()),
          );
          expect(unauthorizedCount, scenario.clear ? 1 : 0);
          expect(server.refreshRequestCount, scenario.status == 503 ? 2 : 1);
          expect(holder.accessToken, scenario.clear ? isNull : 'expired-token');
          expect(
            holder.refreshToken,
            scenario.clear ? isNull : 'refresh-token',
          );
        } finally {
          dio.close(force: true);
          await server.close();
        }
      });
    }

    for (final stallRefresh in [false, true]) {
      test('刷新${stallRefresh ? '超时' : '断网'}保留会话并标记不跳登录', () async {
        final server = await _TokenRefreshTestServer.start(
          initialRequestTarget: 1,
          stallRefresh: stallRefresh,
          disconnectRefresh: !stallRefresh,
        );
        final holder = TokenHolder(
          accessToken: 'expired-token',
          refreshToken: 'refresh-token',
        );
        final refreshedTokens = <String>[];
        final dio = _createDio(
          server.baseUrl,
          holder,
          TokenRefreshCoordinator(holder),
          refreshedTokens,
        );
        var unauthorizedCount = 0;
        dio.interceptors.add(
          UnauthorizedRedirectInterceptor(
            readCurrentLocation: () => '/',
            onUnauthorized: (_) => unauthorizedCount++,
          ),
        );
        try {
          await expectLater(
            dio.get<dynamic>('/v1/user/info'),
            throwsA(
              isA<DioException>().having(
                (error) =>
                    error.requestOptions.extra['skipUnauthorizedRedirect'],
                'skipUnauthorizedRedirect',
                isTrue,
              ),
            ),
          );
          expect(unauthorizedCount, 0);
          expect(holder.accessToken, 'expired-token');
          expect(holder.refreshToken, 'refresh-token');
          expect(refreshedTokens, isEmpty);
          expect(server.refreshRequestCount, 2);
        } finally {
          dio.close(force: true);
          await server.close();
        }
      });
    }

    test('收到刷新响应前断开时用同一份凭据补试并重放原请求', () async {
      final server = await _TokenRefreshTestServer.start(
        initialRequestTarget: 1,
        disconnectFirstRefresh: true,
      );
      final holder = TokenHolder(
        accessToken: 'expired-token',
        refreshToken: 'refresh-token',
      );
      final refreshed = <String>[];
      final dio = _createDio(
        server.baseUrl,
        holder,
        TokenRefreshCoordinator(holder),
        refreshed,
      );
      addTearDown(server.close);
      addTearDown(() => dio.close(force: true));

      final response = await dio.get<dynamic>('/v1/user/info');

      expect(response.statusCode, 200);
      expect(server.refreshRequestCount, 2);
      expect(
        server.refreshRequestBodies.first,
        server.refreshRequestBodies.last,
      );
      expect(holder.refreshToken, 'fresh-refresh-token');
      expect(refreshed, ['fresh-token|fresh-refresh-token']);
    });

    for (final sessionChanged in [false, true]) {
      test('刷新期间${sessionChanged ? '切换会话' : '超过补试预算'}后不补试旧凭据', () async {
        final holder = TokenHolder(
          accessToken: 'expired-token',
          refreshToken: 'refresh-token',
        );
        var now = DateTime(2026);
        final server = await _TokenRefreshTestServer.start(
          initialRequestTarget: 1,
          disconnectFirstRefresh: true,
          onFirstRefresh: () {
            if (sessionChanged) {
              holder.sessionRevision++;
            } else {
              now = now.add(const Duration(minutes: 1));
            }
          },
        );
        final dio = _createDio(
          server.baseUrl,
          holder,
          TokenRefreshCoordinator(holder, now: () => now),
          [],
        );
        addTearDown(server.close);
        addTearDown(() => dio.close(force: true));

        await expectLater(
          dio.get<dynamic>('/v1/user/info'),
          throwsA(isA<DioException>()),
        );

        expect(server.refreshRequestCount, 1);
      });
    }

    for (final status in [500, 200]) {
      test('初始 HTTP$status 含业务401不刷新或清除会话', () async {
        final server = await _TokenRefreshTestServer.start(
          protectedResponseStatus: status,
        );
        final holder = TokenHolder(
          accessToken: 'saved-token',
          refreshToken: 'saved-refresh',
        );
        final dio = _createDio(
          server.baseUrl,
          holder,
          TokenRefreshCoordinator(holder),
          [],
        );
        var unauthorizedCount = 0;
        dio.interceptors.add(
          UnauthorizedRedirectInterceptor(
            readCurrentLocation: () => '/',
            onUnauthorized: (_) => unauthorizedCount++,
          ),
        );
        try {
          if (status == 200) {
            final response = await dio.get<dynamic>('/v1/platforms');
            expect(response.data['code'], 401);
          } else {
            await expectLater(
              dio.get<dynamic>('/v1/platforms'),
              throwsA(isA<DioException>()),
            );
          }
          expect(unauthorizedCount, 0);
          expect(server.refreshRequestCount, 0);
          expect(holder.accessToken, 'saved-token');
          expect(holder.refreshToken, 'saved-refresh');
        } finally {
          dio.close(force: true);
          await server.close();
        }
      });
    }

    for (final timeout in [false, true]) {
      test('刷新成功后保留重放请求的${timeout ? '超时' : '503'}错误，不误报401', () async {
        final server = await _TokenRefreshTestServer.start(
          initialRequestTarget: 1,
          stallRetriedRequest: timeout,
          retriedResponseStatus: timeout ? 200 : 503,
        );
        addTearDown(server.close);
        final holder = TokenHolder(
          accessToken: 'expired-token',
          refreshToken: 'refresh-token',
        );
        final dio = _createDio(
          server.baseUrl,
          holder,
          TokenRefreshCoordinator(holder),
          [],
        );
        addTearDown(() => dio.close(force: true));
        var unauthorizedCount = 0;
        dio.interceptors.add(
          UnauthorizedRedirectInterceptor(
            readCurrentLocation: () => '/',
            onUnauthorized: (_) => unauthorizedCount++,
          ),
        );

        await expectLater(
          dio.get<dynamic>(
            '/v1/page/recommend',
            options: Options(receiveTimeout: const Duration(milliseconds: 100)),
          ),
          throwsA(
            isA<DioException>()
                .having(
                  (error) => error.type,
                  'type',
                  timeout
                      ? DioExceptionType.receiveTimeout
                      : DioExceptionType.badResponse,
                )
                .having(
                  (error) => error.response?.statusCode,
                  'statusCode',
                  timeout ? isNull : 503,
                ),
          ),
        );
        expect(server.refreshRequestCount, 1);
        expect(server.retriedPaths, ['/v1/page/recommend']);
        expect(holder.accessToken, 'fresh-token');
        expect(unauthorizedCount, 0);
      });
    }

    test('并发 401 应共享一次刷新并都用新 token 重试成功', () async {
      final server = await _TokenRefreshTestServer.start();
      final tokenHolder = TokenHolder(
        accessToken: 'expired-token',
        refreshToken: 'refresh-token',
      );
      final refreshedTokens = <String>[];
      final dio = Dio(
        BaseOptions(baseUrl: server.baseUrl, responseType: ResponseType.json),
      );
      dio.interceptors.add(
        AuthTokenInterceptor(() => tokenHolder.accessToken, () => 'zh'),
      );
      dio.interceptors.add(
        TokenRefreshInterceptor(
          tokenHolder: tokenHolder,
          baseUrl: server.baseUrl,
          onTokensRefreshed: (accessToken, refreshToken, _) {
            refreshedTokens.add('$accessToken|$refreshToken');
          },
          getDeviceInfo: () async => _testDeviceInfo,
        ),
      );

      try {
        final responses = await Future.wait(<Future<Response<dynamic>>>[
          dio.get('/v1/user/info'),
          dio.get('/v1/platforms'),
        ]).timeout(const Duration(seconds: 1));

        expect(responses.map((item) => item.statusCode), everyElement(200));
        expect(server.refreshRequestCount, 1);
        expect(
          server.refreshRequestBodies.single['device_info'],
          _testDeviceInfo,
        );
        expect(
          server.retriedPaths,
          containsAll(<String>['/v1/user/info', '/v1/platforms']),
        );
        expect(server.retryAuthorizations, everyElement('Bearer fresh-token'));
        expect(refreshedTokens, <String>['fresh-token|fresh-refresh-token']);
      } finally {
        dio.close(force: true);
        await server.close();
      }
    });

    test('不同 Dio 实例的并发 401 应共享一次刷新', () async {
      final server = await _TokenRefreshTestServer.start();
      final tokenHolder = TokenHolder(
        accessToken: 'expired-token',
        refreshToken: 'refresh-token',
      );
      final coordinator = TokenRefreshCoordinator(tokenHolder);
      final refreshedTokens = <String>[];
      final firstDio = _createDio(
        server.baseUrl,
        tokenHolder,
        coordinator,
        refreshedTokens,
      );
      final secondDio = _createDio(
        server.baseUrl,
        tokenHolder,
        coordinator,
        refreshedTokens,
      );

      try {
        final responses = await Future.wait(<Future<Response<dynamic>>>[
          firstDio.get('/v1/user/info'),
          secondDio.get('/v1/platforms'),
        ]).timeout(const Duration(seconds: 1));

        expect(responses.map((item) => item.statusCode), everyElement(200));
        expect(server.refreshRequestCount, 1);
        expect(server.retriedPaths, hasLength(2));
        expect(refreshedTokens, <String>['fresh-token|fresh-refresh-token']);
      } finally {
        firstDio.close(force: true);
        secondDio.close(force: true);
        await server.close();
      }
    });

    test('新 token 重放仍返回 401 时不应再次刷新', () async {
      final server = await _TokenRefreshTestServer.start(
        initialRequestTarget: 1,
        rejectFreshToken: true,
      );
      final tokenHolder = TokenHolder(
        accessToken: 'expired-token',
        refreshToken: 'refresh-token',
      );
      final dio = _createDio(
        server.baseUrl,
        tokenHolder,
        TokenRefreshCoordinator(tokenHolder),
        <String>[],
      );

      try {
        await expectLater(
          dio.get<dynamic>('/v1/user/info'),
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'statusCode',
              401,
            ),
          ),
        );
        expect(server.refreshRequestCount, 1);
        expect(server.protectedRequestCount, 2);
      } finally {
        dio.close(force: true);
        await server.close();
      }
    });

    test('设备信息加载失败时不应发送无 device_info 的刷新请求', () async {
      final server = await _TokenRefreshTestServer.start(
        initialRequestTarget: 1,
      );
      final tokenHolder = TokenHolder(
        accessToken: 'expired-token',
        refreshToken: 'refresh-token',
      );
      final dio = Dio(
        BaseOptions(baseUrl: server.baseUrl, responseType: ResponseType.json),
      );
      dio.interceptors.add(
        AuthTokenInterceptor(() => tokenHolder.accessToken, () => 'zh'),
      );
      dio.interceptors.add(
        TokenRefreshInterceptor(
          tokenHolder: tokenHolder,
          baseUrl: server.baseUrl,
          onTokensRefreshed: (_, _, _) {},
          getDeviceInfo: () async =>
              throw StateError('device info unavailable'),
        ),
      );

      var unauthorizedCount = 0;
      dio.interceptors.add(
        UnauthorizedRedirectInterceptor(
          readCurrentLocation: () => '/',
          onUnauthorized: (_) => unauthorizedCount++,
        ),
      );

      try {
        await expectLater(
          dio.get<dynamic>('/v1/user/info'),
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'statusCode',
              401,
            ),
          ),
        );
        expect(unauthorizedCount, 0);
        expect(tokenHolder.refreshToken, 'refresh-token');
        expect(server.refreshRequestCount, 0);
        expect(server.refreshRequestBodies, isEmpty);
      } finally {
        dio.close(force: true);
        await server.close();
      }
    });
  });
}

Dio _createDio(
  String baseUrl,
  TokenHolder tokenHolder,
  TokenRefreshCoordinator coordinator,
  List<String> refreshedTokens,
) {
  final dio = Dio(
    BaseOptions(baseUrl: baseUrl, responseType: ResponseType.json),
  );
  dio.interceptors.add(
    AuthTokenInterceptor(() => tokenHolder.accessToken, () => 'zh'),
  );
  dio.interceptors.add(
    TokenRefreshInterceptor(
      tokenHolder: tokenHolder,
      baseUrl: baseUrl,
      refreshCoordinator: coordinator,
      onTokensRefreshed: (accessToken, refreshToken, _) {
        refreshedTokens.add('$accessToken|$refreshToken');
      },
      getDeviceInfo: () async => _testDeviceInfo,
    ),
  );
  return dio;
}

class _TokenRefreshTestServer {
  _TokenRefreshTestServer._(
    this._server, {
    required this.initialRequestTarget,
    required this.rejectFreshToken,
    required this.refreshStatus,
    this.refreshBody,
    this.stallRefresh = false,
    this.disconnectRefresh = false,
    this.disconnectFirstRefresh = false,
    this.onFirstRefresh,
    this.protectedResponseStatus,
    this.stallRetriedRequest = false,
    this.retriedResponseStatus = 200,
  });

  final HttpServer _server;
  final int initialRequestTarget;
  final bool rejectFreshToken;
  final int refreshStatus;
  final Map<String, dynamic>? refreshBody;
  final bool stallRefresh;
  final bool disconnectRefresh;
  final bool disconnectFirstRefresh;
  final void Function()? onFirstRefresh;
  final int? protectedResponseStatus;
  final bool stallRetriedRequest;
  final int retriedResponseStatus;
  final Completer<void> _bothInitialRequestsSeen = Completer<void>();
  final List<String> retriedPaths = <String>[];
  final List<String> retryAuthorizations = <String>[];
  final List<Map<String, dynamic>> refreshRequestBodies =
      <Map<String, dynamic>>[];
  int _initialUnauthorizedCount = 0;
  int refreshRequestCount = 0;
  int protectedRequestCount = 0;

  String get baseUrl => 'http://${_server.address.host}:${_server.port}';

  static Future<_TokenRefreshTestServer> start({
    int initialRequestTarget = 2,
    bool rejectFreshToken = false,
    int refreshStatus = 200,
    Map<String, dynamic>? refreshBody,
    bool stallRefresh = false,
    bool disconnectRefresh = false,
    bool disconnectFirstRefresh = false,
    void Function()? onFirstRefresh,
    int? protectedResponseStatus,
    bool stallRetriedRequest = false,
    int retriedResponseStatus = 200,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fixture = _TokenRefreshTestServer._(
      server,
      initialRequestTarget: initialRequestTarget,
      rejectFreshToken: rejectFreshToken,
      refreshStatus: refreshStatus,
      refreshBody: refreshBody,
      stallRefresh: stallRefresh,
      disconnectRefresh: disconnectRefresh,
      disconnectFirstRefresh: disconnectFirstRefresh,
      onFirstRefresh: onFirstRefresh,
      protectedResponseStatus: protectedResponseStatus,
      stallRetriedRequest: stallRetriedRequest,
      retriedResponseStatus: retriedResponseStatus,
    );
    server.listen(fixture._handleRequest);
    return fixture;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final path = request.uri.path;
    if (path == '/v1/auth/token/refresh') {
      await _handleRefresh(request);
      return;
    }
    await _handleProtectedRequest(request);
  }

  Future<void> _handleRefresh(HttpRequest request) async {
    refreshRequestCount++;
    final body = await utf8.decoder.bind(request).join();
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      refreshRequestBodies.add(
        decoded.map((key, value) => MapEntry('$key', value)),
      );
    }
    final isFirst = refreshRequestCount == 1;
    if (isFirst) onFirstRefresh?.call();
    if (stallRefresh) return;
    if (disconnectRefresh || (isFirst && disconnectFirstRefresh)) {
      (await request.response.detachSocket()).destroy();
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _writeJson(
      request.response,
      refreshBody ??
          <String, dynamic>{
            'access_token': 'fresh-token',
            'refresh_token': 'fresh-refresh-token',
            'expires_at': 123,
          },
      statusCode: refreshStatus,
    );
  }

  Future<void> _handleProtectedRequest(HttpRequest request) async {
    protectedRequestCount++;
    if (protectedResponseStatus != null) {
      _writeJson(request.response, <String, dynamic>{
        'code': 401,
        'message': 'business failure',
      }, statusCode: protectedResponseStatus!);
      return;
    }
    final authorization = request.headers.value(
      HttpHeaders.authorizationHeader,
    );
    if (authorization == 'Bearer fresh-token' && !rejectFreshToken) {
      retriedPaths.add(request.uri.path);
      retryAuthorizations.add(authorization ?? '');
      if (stallRetriedRequest) return;
      _writeJson(request.response, <String, dynamic>{
        'ok': retriedResponseStatus == 200,
      }, statusCode: retriedResponseStatus);
      return;
    }

    _initialUnauthorizedCount++;
    if (_initialUnauthorizedCount >= initialRequestTarget &&
        !_bothInitialRequestsSeen.isCompleted) {
      _bothInitialRequestsSeen.complete();
    }
    await _bothInitialRequestsSeen.future;
    _writeJson(request.response, <String, dynamic>{
      'error': 'expired',
    }, statusCode: HttpStatus.unauthorized);
  }

  void _writeJson(
    HttpResponse response,
    Map<String, dynamic> payload, {
    int statusCode = HttpStatus.ok,
  }) {
    response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(payload));
    unawaited(response.close());
  }
}
