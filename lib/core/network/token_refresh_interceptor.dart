import 'dart:async';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import 'client_instance_interceptor.dart';

/// 可变的 token 引用持有者。
/// TokenRefreshInterceptor 和 apiDioProvider 共享同一个实例，
/// 保证闭包读到的始终是最新值。
class TokenHolder {
  TokenHolder({this.accessToken, this.refreshToken, this.expiresAt});

  String? accessToken;
  String? refreshToken;
  int? expiresAt;
  int sessionRevision = 0;

  /// 启动快照不能覆盖实时凭据，显式登出后的 null 也是实时值。
  void restoreStoredSession(String? access, String? refresh, int? expires) {
    if (sessionRevision != 0 || accessToken != null || access == null) return;
    accessToken = access;
    refreshToken = refresh;
    expiresAt = expires;
  }
}

typedef TokensRefreshedCallback =
    FutureOr<void> Function(
      String accessToken,
      String refreshToken,
      int expiresAt,
    );

typedef DeviceInfoGetter = FutureOr<Map<String, dynamic>> Function();

class TokenRefreshResult {
  const TokenRefreshResult({
    this.accessToken,
    this.invalidRefreshToken = false,
  });

  final String? accessToken;
  final bool invalidRefreshToken;
}

/// 负责跨 Dio 实例合并并发 refresh，并同步最新 token。
class TokenRefreshCoordinator {
  TokenRefreshCoordinator(this.tokenHolder, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final TokenHolder tokenHolder;
  final DateTime Function() _now;
  ({int revision, Future<TokenRefreshResult> future})? _ongoingRefresh;

  // 后端只在轮换后 60 秒内接受上一枚 token；预留传输和计时误差。
  static const _refreshBudget = Duration(seconds: 40);
  static const _retryDelay = Duration(seconds: 1);

  Future<TokenRefreshResult> refresh({
    required String baseUrl,
    required TokensRefreshedCallback onTokensRefreshed,
    required DeviceInfoGetter getDeviceInfo,
  }) {
    final revision = tokenHolder.sessionRevision;
    final ongoing = _ongoingRefresh;
    if (ongoing != null && ongoing.revision == revision) {
      return ongoing.future;
    }

    final refreshToken = tokenHolder.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return Future<TokenRefreshResult>.value(const TokenRefreshResult());
    }

    final refreshFuture = _doRefresh(
      baseUrl: baseUrl,
      refreshToken: refreshToken,
      revision: revision,
      onTokensRefreshed: onTokensRefreshed,
      getDeviceInfo: getDeviceInfo,
    );
    _ongoingRefresh = (revision: revision, future: refreshFuture);
    unawaited(
      refreshFuture.whenComplete(() {
        if (identical(_ongoingRefresh?.future, refreshFuture)) {
          _ongoingRefresh = null;
        }
      }),
    );
    return refreshFuture;
  }

  Future<TokenRefreshResult> _doRefresh({
    required String baseUrl,
    required String refreshToken,
    required int revision,
    required TokensRefreshedCallback onTokensRefreshed,
    required DeviceInfoGetter getDeviceInfo,
  }) async {
    final refreshDio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        responseType: ResponseType.json,
      ),
    );

    refreshDio.interceptors.add(ClientInstanceInterceptor(baseUrl: baseUrl));
    bool isCurrentSession() =>
        tokenHolder.sessionRevision == revision &&
        tokenHolder.refreshToken == refreshToken;
    try {
      final deviceInfo = await getDeviceInfo();
      final requestData = <String, dynamic>{
        'refresh_token': refreshToken,
        'device_info': deviceInfo,
      };

      final response = await _postRefresh(
        refreshDio,
        requestData,
        isCurrentSession,
      );
      final data = response?.data;
      if (data is! Map) {
        return const TokenRefreshResult();
      }

      final newAccessToken = '${data['access_token'] ?? ''}'.trim();
      final newRefreshToken = '${data['refresh_token'] ?? ''}'.trim();
      final expiresAt = data['expires_at'];
      if (newAccessToken.isEmpty) {
        return const TokenRefreshResult();
      }

      final effectiveRefresh = newRefreshToken.isNotEmpty
          ? newRefreshToken
          : refreshToken;
      final effectiveExpiresAt = expiresAt is int ? expiresAt : 0;
      // 登出或重新登录会替换 refresh token，旧请求不得恢复已经失效的会话。
      if (!isCurrentSession()) {
        return const TokenRefreshResult();
      }
      tokenHolder.accessToken = newAccessToken;
      tokenHolder.refreshToken = effectiveRefresh;
      tokenHolder.expiresAt = effectiveExpiresAt;
      try {
        await onTokensRefreshed(
          newAccessToken,
          effectiveRefresh,
          effectiveExpiresAt,
        );
      } catch (_) {
        // 服务端已轮换，不能因为磁盘写入失败继续使用旧 token。
        developer.log('Failed to persist refreshed auth session');
      }
      return TokenRefreshResult(accessToken: newAccessToken);
    } on DioException catch (error) {
      final invalidRefreshToken =
          isCurrentSession() &&
          error.response?.statusCode == 401 &&
          _isInvalidRefreshTokenError(error.response?.data);
      return TokenRefreshResult(invalidRefreshToken: invalidRefreshToken);
    } catch (_) {
      return const TokenRefreshResult();
    } finally {
      refreshDio.close(force: true);
    }
  }

  Future<Response<dynamic>?> _postRefresh(
    Dio dio,
    Map<String, dynamic> data,
    bool Function() isCurrentSession,
  ) async {
    final startedAt = _now();
    final stopwatch = Stopwatch()..start();
    for (var attempt = 0; attempt < 2; attempt++) {
      // 墙钟覆盖手机休眠；单调计时防止系统时间被拨回时延长窗口。
      final wallElapsed = _now().difference(startedAt);
      final monotonicElapsed = stopwatch.elapsed;
      final remaining =
          _refreshBudget -
          (wallElapsed > monotonicElapsed ? wallElapsed : monotonicElapsed);
      if (!isCurrentSession() || remaining <= Duration.zero) return null;

      final cancel = CancelToken();
      try {
        return await dio
            .post<dynamic>(
              '/v1/auth/token/refresh',
              data: data,
              cancelToken: cancel,
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw TimeoutException(
                  'Refresh attempt exceeded its time budget',
                );
              },
            );
      } on DioException catch (error) {
        if (attempt != 0 || !_canRetryRefresh(error)) rethrow;
        await Future<void>.delayed(_retryDelay);
      }
    }
    return null;
  }

  bool _canRetryRefresh(DioException error) => switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.connectionError => true,
    DioExceptionType.badResponse => switch (error.response?.statusCode) {
      502 || 503 || 504 => true,
      _ => false,
    },
    // 如原生连接在响应头到达前被对端关闭，Dio 会报告 unknown。
    DioExceptionType.unknown => error.response == null,
    _ => false,
  };

  bool _isInvalidRefreshTokenError(Object? data) {
    return data is Map && data['reason'] == 'INVALID_REFRESH_TOKEN';
  }
}

/// 普通 API 与后台音频请求共享同一份实时 token 和 refresh Future。
final globalTokenHolder = TokenHolder();
final globalTokenRefreshCoordinator = TokenRefreshCoordinator(
  globalTokenHolder,
);

/// 拦截 401 响应，自动使用 refresh_token 换取新的 token 对。
/// 只有后端明确拒绝 refresh token 时才交给下游处理登出；临时失败保留会话。
class TokenRefreshInterceptor extends Interceptor {
  TokenRefreshInterceptor({
    required this.tokenHolder,
    required this.baseUrl,
    required this.onTokensRefreshed,
    required this.getDeviceInfo,
    TokenRefreshCoordinator? refreshCoordinator,
  }) : assert(
         refreshCoordinator == null ||
             identical(refreshCoordinator.tokenHolder, tokenHolder),
       ),
       _refreshCoordinator =
           refreshCoordinator ?? TokenRefreshCoordinator(tokenHolder);

  final TokenHolder tokenHolder;
  final String baseUrl;
  final TokensRefreshedCallback onTokensRefreshed;
  final TokenRefreshCoordinator _refreshCoordinator;

  /// 返回当前设备信息 Map（对应 proto DeviceInfo）；刷新请求必须携带该字段。
  final DeviceInfoGetter getDeviceInfo;

  /// 不需要尝试刷新的接口路径。
  static final _excludedPaths = RegExp(
    r'/(login|token/refresh|auth/result|auth/qr/result|auth/logout)\b',
  );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra['authSessionRevision'] = tokenHolder.sessionRevision;
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode != 401) {
      return handler.next(err);
    }

    final path = err.requestOptions.path;
    if (_excludedPaths.hasMatch(path)) {
      return handler.next(err);
    }

    // 已经重试过一次，不再刷新。
    if (err.requestOptions.extra['tokenRefreshed'] == true) {
      return handler.next(err);
    }

    // An anonymous or superseded request must never refresh the new session.
    final requestToken = err.requestOptions.headers['Authorization'];
    final revision = err.requestOptions.extra['authSessionRevision'];
    if ((revision != null && revision != tokenHolder.sessionRevision) ||
        (requestToken != null &&
            requestToken != 'Bearer ${tokenHolder.accessToken}') ||
        (requestToken == null && tokenHolder.accessToken?.isNotEmpty == true)) {
      err.requestOptions.extra['skipUnauthorizedRedirect'] = true;
      return handler.next(err);
    }
    if (requestToken == null) return handler.next(err);
    if (tokenHolder.refreshToken?.isNotEmpty != true) {
      return handler.next(err);
    }

    _refreshCoordinator
        .refresh(
          baseUrl: baseUrl,
          onTokensRefreshed: onTokensRefreshed,
          getDeviceInfo: getDeviceInfo,
        )
        .then((result) {
          if (revision != tokenHolder.sessionRevision) {
            err.requestOptions.extra['skipUnauthorizedRedirect'] = true;
            handler.next(err);
            return;
          }
          final newToken = result.accessToken;
          if (newToken == null || newToken.isEmpty) {
            err.requestOptions.extra['skipUnauthorizedRedirect'] =
                !result.invalidRefreshToken;
            handler.next(err);
            return;
          }
          if (newToken != tokenHolder.accessToken) {
            err.requestOptions.extra['skipUnauthorizedRedirect'] = true;
            handler.next(err);
            return;
          }
          _retryWithToken(err.requestOptions, newToken)
              .then((response) {
                handler.resolve(response);
              })
              .catchError((Object retryError) {
                // 重放失败应保留实际异常，让页面正确区分超时、服务端错误和最终 401。
                handler.next(retryError is DioException ? retryError : err);
              });
        })
        .catchError((Object _) {
          err.requestOptions.extra['skipUnauthorizedRedirect'] = true;
          handler.next(err);
        });
  }

  Future<Response<dynamic>> _retryWithToken(
    RequestOptions original,
    String newToken,
  ) async {
    final retryDio = Dio(
      BaseOptions(
        baseUrl: original.baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        responseType: ResponseType.json,
      ),
    );
    try {
      original.headers['Authorization'] = 'Bearer $newToken';
      original.extra['tokenRefreshed'] = true;
      return await retryDio.fetch<dynamic>(original);
    } finally {
      retryDio.close(force: true);
    }
  }
}
