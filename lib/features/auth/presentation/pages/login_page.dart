import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_config_state.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/startup/app_startup_provider.dart';
import '../../../../app/theme/skin/app_skin_background.dart';
import '../../../../core/device/device_info_provider.dart';
import '../../../../core/network/network_error_message.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import '../../domain/entities/qr_login_state.dart';
import '../providers/qr_login_providers.dart';
import '../../../online/presentation/providers/online_providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({required this.redirectLocation, super.key});

  final String? redirectLocation;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage>
    with WidgetsBindingObserver {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;

  Timer? _authPollTimer;
  Timer? _qrPollTimer;
  bool _submitting = false;
  bool _loadingAuthProviders = true;
  bool _oauthBusy = false;
  bool _oauthPollingInFlight = false;
  bool _qrInitializedInPage = false;
  List<String> _authProviders = const <String>[];
  String? _authProviderError;
  String? _oauthProvider;
  String? _oauthState;
  String? _oauthStatusText;
  int _oauthExpiresAt = 0;
  int _oauthCheckInterval = 0;
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;
  _LoginTab _loginTab = _LoginTab.password;

  @override
  void initState() {
    super.initState();
    _lifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _usernameController = TextEditingController();
    _passwordController = TextEditingController();
    Future.microtask(_loadAuthProviders);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authPollTimer?.cancel();
    _qrPollTimer?.cancel();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    // 登录轮询只在前台运行，恢复后再补一次有效会话的状态检查。
    if (state != AppLifecycleState.resumed) {
      _authPollTimer?.cancel();
      _authPollTimer = null;
      _qrPollTimer?.cancel();
      _qrPollTimer = null;
      return;
    }
    if (_oauthBusy) {
      unawaited(_pollAuthStatus());
    }
    final qrState = ref.read(qrLoginControllerProvider);
    if (_shouldKeepPolling(qrState.status)) {
      unawaited(_pollQrLoginStatus());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(appConfigProvider.select((config) => config.localeCode));
    final config = ref.read(appConfigProvider);
    final oauthStatusText = _oauthStatusText?.trim() ?? '';
    return Scaffold(
      appBar: AppNavigationBar(
        title: Text(AppI18n.t(config, 'auth.login.title')),
        leading: AppBackButton(onPressed: _handleBack),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          AppSkinLegacyPageBackground(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    theme.colorScheme.surface,
                    theme.colorScheme.surfaceContainerLow,
                  ],
                ),
              ),
            ),
          ),
          SizedBox.expand(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(
                            alpha: 0.9,
                          ),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _LoginTabs(
                              config: config,
                              currentTab: _loginTab,
                              onTabChanged: _switchLoginTab,
                            ),
                            const SizedBox(height: 24),
                            if (_loginTab == _LoginTab.password)
                              ..._buildPasswordLoginSection(config, theme),
                            if (_loginTab == _LoginTab.qr)
                              _QrLoginSection(
                                config: config,
                                onRefresh: _refreshQrLogin,
                              ),
                          ],
                        ),
                      ),
                      if (oauthStatusText.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.88,
                            ),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      _oauthProvider == null
                                          ? AppI18n.t(
                                              config,
                                              'auth.oauth.title',
                                            )
                                          : '${AppI18n.t(config, 'auth.oauth.title')} · ${_oauthProvider!}',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                  if (_oauthBusy)
                                    const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: AppActivityIndicator(
                                        size: 16,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(oauthStatusText),
                              if (_oauthBusy) ...<Widget>[
                                const SizedBox(height: 10),
                                AppButton.text(
                                  onPressed: _cancelOAuthFlow,
                                  child: Text(
                                    AppI18n.t(config, 'auth.oauth.cancel'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadAuthProviders() async {
    try {
      final providers = await ref
          .read(onlineApiClientProvider)
          .listAuthProviders();
      if (!mounted) {
        return;
      }
      setState(() {
        _authProviders = providers;
        _loadingAuthProviders = false;
        _authProviderError = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingAuthProviders = false;
        _authProviderError =
            NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.load_failed');
      });
    }
  }

  void _switchLoginTab(_LoginTab nextTab) {
    if (_loginTab == nextTab) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loginTab = nextTab;
    });
    if (nextTab == _LoginTab.qr) {
      if (!_qrInitializedInPage) {
        _qrInitializedInPage = true;
        unawaited(_refreshQrLogin());
        return;
      }
      unawaited(_restoreQrLogin());
    }
  }

  Future<void> _restoreQrLogin() async {
    final qrState = ref.read(qrLoginControllerProvider);
    final shouldCreate =
        qrState.sessionId.trim().isEmpty &&
        qrState.qrContent.trim().isEmpty &&
        !qrState.isBusy;
    if (shouldCreate) {
      await _refreshQrLogin();
      return;
    }
    if (_shouldKeepPolling(qrState.status)) {
      await _pollQrLoginStatus();
    }
  }

  Future<void> _refreshQrLogin() async {
    _qrPollTimer?.cancel();
    try {
      await ref
          .read(qrLoginControllerProvider.notifier)
          .createDesktopSession(
            clientType: 'flutter_desktop',
            clientName: 'HE Music ${Theme.of(context).platform.name}',
            scene: 'desktop_login',
          );
      if (!mounted) {
        return;
      }
      final qrState = ref.read(qrLoginControllerProvider);
      if (_shouldKeepPolling(qrState.status)) {
        _scheduleQrPolling(qrState.checkInterval);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      AppMessageService.showError(
        NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.login.failed'),
      );
    }
  }

  void _scheduleQrPolling(int checkInterval) {
    _qrPollTimer?.cancel();
    if (_lifecycleState != AppLifecycleState.resumed) {
      _qrPollTimer = null;
      return;
    }
    final seconds = checkInterval > 0 ? checkInterval : 2;
    _qrPollTimer = Timer(Duration(seconds: seconds), () {
      unawaited(_pollQrLoginStatus());
    });
  }

  Future<void> _pollQrLoginStatus() async {
    final qrState = ref.read(qrLoginControllerProvider);
    if (_lifecycleState != AppLifecycleState.resumed ||
        qrState.isBusy ||
        qrState.sessionId.trim().isEmpty ||
        qrState.status == QrLoginWorkflowStatus.success ||
        qrState.status == QrLoginWorkflowStatus.expired ||
        qrState.status == QrLoginWorkflowStatus.cancelled) {
      return;
    }
    try {
      await ref
          .read(qrLoginControllerProvider.notifier)
          .pollDesktopSessionStatus();
      if (!mounted) {
        return;
      }
      final nextState = ref.read(qrLoginControllerProvider);
      final successToken = nextState.successToken?.trim() ?? '';
      if (successToken.isNotEmpty) {
        await ref
            .read(onlineControllerProvider.notifier)
            .loginWithToken(
              successToken,
              refreshToken: nextState.successRefreshToken,
              expiresAt: nextState.successExpiresAt,
            );
        await _finishLoginFlow();
        return;
      }
      if (_shouldKeepPolling(nextState.status)) {
        _scheduleQrPolling(nextState.checkInterval);
      }
    } catch (error) {
      if (!mounted || _lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      AppMessageService.showError(
        NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.login.failed'),
      );
    }
  }

  bool _shouldKeepPolling(QrLoginWorkflowStatus status) {
    return status == QrLoginWorkflowStatus.pending ||
        status == QrLoginWorkflowStatus.scanned ||
        status == QrLoginWorkflowStatus.confirmed;
  }

  List<Widget> _buildPasswordLoginSection(
    AppConfigState config,
    ThemeData theme,
  ) {
    return <Widget>[
      AppTextField(
        controller: _usernameController,
        textInputAction: TextInputAction.next,
        enabled: !_oauthBusy,
        canRequestFocus: !_submitting && !_oauthBusy,
        decoration: InputDecoration(
          fillColor: theme.colorScheme.surfaceContainerLow,
          labelText: AppI18n.t(config, 'auth.login.username'),
          prefixIcon: const Icon(Icons.person_outline_rounded),
        ),
      ),
      const SizedBox(height: 14),
      AppTextField(
        controller: _passwordController,
        obscureText: true,
        enabled: !_oauthBusy,
        canRequestFocus: !_submitting && !_oauthBusy,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          fillColor: theme.colorScheme.surfaceContainerLow,
          labelText: AppI18n.t(config, 'auth.login.password'),
          prefixIcon: const Icon(Icons.lock_outline_rounded),
        ),
      ),
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: AppButton.filled(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: (_submitting || _oauthBusy) ? null : _submit,
          child: _submitting
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: AppActivityIndicator(
                    size: 18,
                    strokeWidth: 2,
                    semanticsLabel: AppI18n.t(config, 'auth.login.submitting'),
                  ),
                )
              : Text(AppI18n.t(config, 'auth.login.submit')),
        ),
      ),
      if (_loadingAuthProviders ||
          _authProviders.isNotEmpty ||
          (_authProviderError?.trim().isNotEmpty ?? false)) ...<Widget>[
        const SizedBox(height: 24),
        Row(
          children: <Widget>[
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                AppI18n.t(config, 'auth.oauth.other_methods'),
                style: theme.textTheme.bodySmall,
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 16),
        if (_loadingAuthProviders)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: AppActivityIndicator(size: 18, strokeWidth: 2),
              ),
            ),
          )
        else if (_authProviders.isNotEmpty)
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: _authProviders
                  .map((provider) {
                    return AppButton.outlined(
                      onPressed: _oauthBusy
                          ? null
                          : () => _startOAuth(provider),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _AuthProviderIcon(provider: provider),
                          const SizedBox(width: 8),
                          Text(provider),
                        ],
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
          )
        else if ((_authProviderError?.trim().isNotEmpty ?? false))
          Text(
            _authProviderError!,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
      ],
    ];
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.trim().isEmpty) {
      AppMessageService.showError(
        AppI18n.t(ref.read(appConfigProvider), 'auth.login.empty'),
      );
      return;
    }
    // 登录请求可能进入验证码路由，先释放焦点，避免返回时键盘短暂弹出。
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
    });
    try {
      await ref
          .read(onlineControllerProvider.notifier)
          .login(username: username, password: password);
      await _finishLoginFlow();
    } catch (error) {
      if (!mounted || (error is DioException && CancelToken.isCancel(error))) {
        return;
      }
      AppMessageService.showError(
        NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.login.failed'),
      );
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Future<void> _startOAuth(String provider) async {
    _cancelOAuthFlow(clearStatusOnly: true);
    setState(() {
      _oauthBusy = true;
      _oauthProvider = provider;
      _oauthStatusText = AppI18n.t(
        ref.read(appConfigProvider),
        'auth.oauth.get_url',
      );
      _oauthState = null;
      _oauthExpiresAt = 0;
      _oauthCheckInterval = 0;
    });
    try {
      final deviceInfo = await ref.read(deviceInfoProvider.future);
      final result = await ref
          .read(onlineApiClientProvider)
          .getAuthCodeUrl(
            provider: provider,
            deviceInfo: deviceInfo.toApiMap(),
          );
      final authUrl = Uri.tryParse(result.url);
      if (result.url.isEmpty || result.state.isEmpty || authUrl == null) {
        throw StateError(
          AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.invalid_url'),
        );
      }
      final launched = await launchUrl(
        authUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError(
          AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.open_failed'),
        );
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _oauthState = result.state;
        _oauthExpiresAt = result.expiresAt;
        _oauthCheckInterval = result.checkInterval;
        _oauthStatusText = AppI18n.t(
          ref.read(appConfigProvider),
          'auth.oauth.opened',
        );
      });
      _scheduleAuthPolling(result.checkInterval);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _cancelOAuthFlow(
        statusText:
            NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.start_failed'),
      );
    }
  }

  void _scheduleAuthPolling(int checkInterval) {
    _authPollTimer?.cancel();
    if (_lifecycleState != AppLifecycleState.resumed) {
      _authPollTimer = null;
      return;
    }
    final seconds = checkInterval > 0 ? checkInterval : 2;
    _authPollTimer = Timer(Duration(seconds: seconds), () {
      unawaited(_pollAuthStatus());
    });
  }

  Future<void> _pollAuthStatus() async {
    final state = _oauthState?.trim() ?? '';
    if (_lifecycleState != AppLifecycleState.resumed ||
        !_oauthBusy ||
        state.isEmpty ||
        _oauthPollingInFlight) {
      return;
    }
    if (_isOAuthExpired()) {
      _cancelOAuthFlow(
        statusText: AppI18n.t(
          ref.read(appConfigProvider),
          'auth.oauth.expired',
        ),
      );
      return;
    }
    _oauthPollingInFlight = true;
    try {
      final result = await ref
          .read(onlineApiClientProvider)
          .getAuthStatus(state: state, silentErrorMessage: true);
      if (!mounted) {
        return;
      }
      if (result.expiresAt > 0) {
        _oauthExpiresAt = result.expiresAt;
      }
      if (result.checkInterval > 0) {
        _oauthCheckInterval = result.checkInterval;
      }
      final normalizedStatus = result.status.trim().toLowerCase();
      if (_isOAuthSuccessStatus(normalizedStatus)) {
        setState(() {
          _oauthStatusText = AppI18n.t(
            ref.read(appConfigProvider),
            'auth.oauth.success',
          );
        });
        final authResult = await ref
            .read(onlineApiClientProvider)
            .exchangeAuthResult(state: state);
        if (authResult.accessToken.isEmpty) {
          throw StateError(
            AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.result_invalid'),
          );
        }
        await ref
            .read(onlineControllerProvider.notifier)
            .loginWithToken(
              authResult.accessToken,
              refreshToken: authResult.refreshToken,
              expiresAt: authResult.expiresAt,
            );
        if (!mounted) {
          return;
        }
        _cancelOAuthFlow(clearStatusOnly: true);
        await _finishLoginFlow();
        return;
      }
      if (_isOAuthFailedStatus(normalizedStatus)) {
        final message = result.error.trim().isNotEmpty
            ? result.error.trim()
            : AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.failed');
        _cancelOAuthFlow(statusText: message);
        return;
      }
      if (_isOAuthExpiredStatus(normalizedStatus)) {
        _cancelOAuthFlow(
          statusText: AppI18n.t(
            ref.read(appConfigProvider),
            'auth.oauth.expired',
          ),
        );
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _oauthStatusText = AppI18n.t(
          ref.read(appConfigProvider),
          'auth.oauth.waiting',
        );
      });
      _scheduleAuthPolling(
        result.checkInterval > 0 ? result.checkInterval : _oauthCheckInterval,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _cancelOAuthFlow(
        statusText:
            NetworkErrorMessage.resolve(error) ??
            AppI18n.t(ref.read(appConfigProvider), 'auth.oauth.status_failed'),
      );
    } finally {
      _oauthPollingInFlight = false;
    }
  }

  bool _isOAuthSuccessStatus(String status) {
    return status == 'success';
  }

  bool _isOAuthFailedStatus(String status) {
    return status == 'failed';
  }

  bool _isOAuthExpiredStatus(String status) {
    return status == 'expired';
  }

  bool _isOAuthExpired() {
    final expiresAt = _oauthExpiresAt;
    if (expiresAt <= 0) {
      return false;
    }
    return DateTime.now().isAfter(
      DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000),
    );
  }

  void _cancelOAuthFlow({String? statusText, bool clearStatusOnly = false}) {
    _authPollTimer?.cancel();
    _authPollTimer = null;
    _oauthPollingInFlight = false;
    if (!mounted) {
      return;
    }
    setState(() {
      _oauthBusy = false;
      _oauthState = null;
      _oauthExpiresAt = 0;
      _oauthCheckInterval = 0;
      if (clearStatusOnly) {
        _oauthStatusText = null;
        _oauthProvider = null;
      } else {
        _oauthStatusText = statusText;
      }
    });
  }

  Future<void> _finishLoginFlow() async {
    await _reloadPlatformsIfNeeded();
    if (!mounted) {
      return;
    }
    final redirect = widget.redirectLocation?.trim() ?? '';
    if (redirect.isNotEmpty && !redirect.startsWith(AppRoutes.login)) {
      context.go(redirect);
      return;
    }
    context.go(AppRoutes.home);
  }

  Future<void> _reloadPlatformsIfNeeded() async {
    final platformsAsync = ref.read(onlinePlatformsProvider);
    final shouldReload =
        platformsAsync.hasError || (platformsAsync.value?.isEmpty ?? true);
    if (shouldReload) {
      await ref.read(onlinePlatformsProvider.notifier).refresh();
    }
    ref.invalidate(appStartupProvider);
  }

  void _handleBack() {
    _authPollTimer?.cancel();
    _qrPollTimer?.cancel();
    final redirect = widget.redirectLocation?.trim() ?? '';
    if (redirect.isNotEmpty && !redirect.startsWith(AppRoutes.login)) {
      context.go(redirect);
      return;
    }
    context.go(AppRoutes.home);
  }
}

enum _LoginTab { password, qr }

class _LoginTabs extends StatelessWidget {
  const _LoginTabs({
    required this.config,
    required this.currentTab,
    required this.onTabChanged,
  });

  final AppConfigState config;
  final _LoginTab currentTab;
  final ValueChanged<_LoginTab> onTabChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedColor = theme.colorScheme.surface;
    const unselectedColor = Colors.transparent;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _LoginTabButton(
              label: AppI18n.t(config, 'auth.tab.password'),
              selected: currentTab == _LoginTab.password,
              selectedColor: selectedColor,
              unselectedColor: unselectedColor,
              onTap: () => onTabChanged(_LoginTab.password),
            ),
          ),
          Expanded(
            child: _LoginTabButton(
              label: AppI18n.t(config, 'auth.tab.qr'),
              selected: currentTab == _LoginTab.qr,
              selectedColor: selectedColor,
              unselectedColor: unselectedColor,
              onTap: () => onTabChanged(_LoginTab.qr),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginTabButton extends StatelessWidget {
  const _LoginTabButton({
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.unselectedColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color selectedColor;
  final Color unselectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? selectedColor : unselectedColor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QrLoginSection extends ConsumerWidget {
  const _QrLoginSection({required this.config, required this.onRefresh});

  final AppConfigState config;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final (qrContent, overlayText, showRefresh) = ref.watch(
      qrLoginControllerProvider.select(
        (state) => (
          state.qrContent,
          _resolveOverlayText(state),
          _shouldShowRefreshButton(state),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Center(
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: qrContent.trim().isEmpty
                      ? const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: AppActivityIndicator(
                              size: 22,
                              strokeWidth: 2,
                            ),
                          ),
                        )
                      : QrImageView(
                          data: qrContent,
                          backgroundColor: Colors.white,
                        ),
                ),
                if (overlayText != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.58),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text(
                          overlayText,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            AppI18n.t(config, 'auth.qr.login_hint'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (showRefresh) ...<Widget>[
          const SizedBox(height: 12),
          Center(
            child: AppButton.text(
              onPressed: onRefresh,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.refresh_rounded),
                  const SizedBox(width: 8),
                  Flexible(child: Text(AppI18n.t(config, 'auth.qr.refresh'))),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  bool _shouldShowRefreshButton(QrLoginState state) {
    return state.status == QrLoginWorkflowStatus.expired ||
        state.status == QrLoginWorkflowStatus.cancelled ||
        state.status == QrLoginWorkflowStatus.failure;
  }

  String? _resolveOverlayText(QrLoginState state) {
    switch (state.status) {
      case QrLoginWorkflowStatus.scanned:
      case QrLoginWorkflowStatus.confirmed:
        return state.userHint.trim().isEmpty
            ? AppI18n.t(config, 'auth.qr.subtitle')
            : state.userHint;
      case QrLoginWorkflowStatus.expired:
        return AppI18n.t(config, 'auth.qr.expired');
      case QrLoginWorkflowStatus.cancelled:
        return AppI18n.t(config, 'auth.qr.cancelled');
      case QrLoginWorkflowStatus.failure:
        return state.errorMessage?.trim().isNotEmpty ?? false
            ? state.errorMessage
            : AppI18n.t(config, 'auth.qr.load_failed');
      case QrLoginWorkflowStatus.pending:
      case QrLoginWorkflowStatus.success:
      case QrLoginWorkflowStatus.idle:
      case QrLoginWorkflowStatus.creating:
        return null;
    }
  }
}

class _AuthProviderIcon extends StatelessWidget {
  const _AuthProviderIcon({required this.provider});

  final String provider;

  @override
  Widget build(BuildContext context) {
    final assetPath = _providerAssetPath(provider);
    if (assetPath == null) {
      return Icon(
        Icons.public_rounded,
        size: 18,
        color: Theme.of(context).colorScheme.primary,
      );
    }
    return SvgPicture.asset(
      assetPath,
      width: 18,
      height: 18,
      fit: BoxFit.contain,
      placeholderBuilder: (context) => Icon(
        Icons.public_rounded,
        size: 18,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  String? _providerAssetPath(String rawProvider) {
    final normalized = rawProvider.trim().toLowerCase();
    return switch (normalized) {
      'linuxdo' => 'assets/icons/auth/linuxdo.svg',
      _ => null,
    };
  }
}
