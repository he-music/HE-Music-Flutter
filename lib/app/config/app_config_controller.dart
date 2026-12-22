import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';

import 'app_ui_style.dart';
import 'app_lyric_auxiliary_mode.dart';
import 'app_player_wide_view.dart';
import 'app_player_appearance.dart';
import '../../core/network/token_refresh_interceptor.dart';
import '../../core/audio/cache/audio_cache_policy.dart';
import '../../core/audio/mpv_audio_platform.dart';
import '../../core/audio/mpv_equalizer_settings.dart';
import '../theme/skin/app_custom_skin_store.dart';
import 'app_config_data_source.dart';
import 'app_config_state.dart';
import 'app_custom_skin_config.dart';
import 'app_lyric_font_preset.dart';
import 'app_lyric_highlight_color.dart';
import 'app_lyric_highlight_mode.dart';
import 'app_online_audio_quality.dart';
import 'app_playback_engine.dart';
import 'app_theme_accent.dart';
import 'app_theme_mode.dart';
import '../theme/player/app_player_style_registry.dart';
import '../theme/skin/app_skin_registry.dart';

/// Changes only when an account session starts or ends, never on token refresh.
final authSessionRevisionProvider = NotifierProvider<AuthSessionRevision, int>(
  AuthSessionRevision.new,
);

class AuthSessionRevision extends Notifier<int> {
  @override
  int build() => 0;

  void advance() {
    globalTokenHolder.sessionRevision++;
    state++;
  }
}

class AppConfigController extends Notifier<AppConfigState> {
  late final Future<void> _hydrationFuture;
  Future<void> _persistenceQueue = Future<void>.value();

  @override
  AppConfigState build() {
    _hydrationFuture = _hydrate();
    return AppConfigState.initial;
  }

  /// 等待本地配置和 token 完成一次性水合。
  Future<void> waitUntilHydrated() => _hydrationFuture;

  void cycleThemeMode() {
    final next = switch (state.themeMode) {
      AppThemeMode.system => AppThemeMode.light,
      AppThemeMode.light => AppThemeMode.dark,
      AppThemeMode.dark => AppThemeMode.system,
    };
    _update(state.copyWith(themeMode: next));
  }

  void setUiStyle(AppUiStyle style) {
    _update(
      state.copyWith(
        uiStyle: style,
        uiStylePreference: style == AppUiStyle.cupertino
            ? AppUiStylePreference.cupertino
            : AppUiStylePreference.material,
      ),
    );
  }

  void setUiStylePreference(AppUiStylePreference preference) {
    _update(
      state.copyWith(
        uiStylePreference: preference,
        uiStyle: preference.resolve(defaultTargetPlatform),
      ),
    );
  }

  void setThemeMode(AppThemeMode mode) {
    _update(state.copyWith(themeMode: mode));
  }

  void setThemeAccent(AppThemeAccent accent) {
    _update(state.copyWith(themeAccent: accent));
  }

  void setSkinId(String skinId) {
    final normalized = AppSkinRegistry.withCustom(
      state.themeAccent,
      state.customSkinConfig,
    ).normalizeId(skinId);
    _update(state.copyWith(skinId: normalized));
  }

  Future<void> applyCustomSkin(AppCustomSkinConfig config) async {
    final store = ref.read(appCustomSkinStoreProvider);
    if (!await store.validateConfig(config)) {
      throw StateError('自定义皮肤资源不可用');
    }
    await _enqueuePersistence(() async {
      await ref.read(appConfigDataSourceProvider).replaceCustomSkin(config);
      if (!ref.mounted) {
        return;
      }
      state = _withLiveTokens(
        state.copyWith(
          skinId: AppSkinRegistry.customImageId,
          customSkinConfig: config,
        ),
      );
    });
    if (!ref.mounted) {
      return;
    }
    unawaited(store.cleanupOrphans(config).catchError((_) {}));
  }

  Future<void> deleteCustomSkin() async {
    await _enqueuePersistence(() async {
      final nextSkinId = await ref
          .read(appConfigDataSourceProvider)
          .deleteCustomSkin();
      if (!ref.mounted) {
        return;
      }
      state = _withLiveTokens(
        state.copyWith(skinId: nextSkinId, clearCustomSkinConfig: true),
      );
    });
    if (!ref.mounted) {
      return;
    }
    await ref.read(appCustomSkinStoreProvider).deleteAll();
  }

  void setEnableSkinAnimation(bool value) {
    _update(state.copyWith(enableSkinAnimation: value));
  }

  void setShowContentBackground(bool value) {
    _update(state.copyWith(showContentBackground: value));
  }

  void toggleMonochrome() {
    _update(state.copyWith(isMonochrome: !state.isMonochrome));
  }

  void setLocaleCode(String localeCode) {
    if (localeCode != 'system' && localeCode != 'zh' && localeCode != 'en') {
      return;
    }
    _update(state.copyWith(localeCode: localeCode));
  }

  void setKeepQueueOnListSongTap(bool value) {
    _update(state.copyWith(keepQueueOnListSongTap: value));
  }

  void setWifiOnlineAudioQualityPreference(AppOnlineAudioQuality quality) {
    _update(state.copyWith(wifiOnlineAudioQualityPreference: quality));
  }

  Future<void> setPlaybackEnginePreference(AppPlaybackEngine engine) =>
      _enqueuePersistence(() async {
        if (!ref.mounted || state.playbackEnginePreference == engine) return;
        await ref
            .read(appConfigDataSourceProvider)
            .savePlaybackEnginePreference(engine);
        if (!ref.mounted) return;
        _update(
          state.copyWith(playbackEnginePreference: engine),
          persist: false,
        );
      });

  Future<void> setMpvEqualizer(MpvEqualizerSettings settings) async {
    await waitUntilHydrated();
    await _enqueuePersistence(() async {
      if (!ref.mounted || state.mpvEqualizer == settings) return;
      final platform = ref.read(mpvAudioPlatformProvider);
      if (platform == null)
        throw StateError('MPV audio platform is not active');
      final previous = state.mpvEqualizer;
      final dataSource = ref.read(appConfigDataSourceProvider);
      final filtersChanged =
          previous.enabled != settings.enabled ||
          !listEquals(previous.gains, settings.gains);
      if (filtersChanged) await platform.setEqualizer(settings);
      try {
        await dataSource.saveMpvEqualizer(settings);
      } catch (_) {
        if (filtersChanged) {
          try {
            await platform.setEqualizer(previous);
          } catch (error) {
            debugPrint('Could not restore MPV equalizer: $error');
          }
        }
        rethrow;
      }
      if (ref.mounted)
        _update(state.copyWith(mpvEqualizer: settings), persist: false);
    });
  }

  void setCellularOnlineAudioQualityPreference(AppOnlineAudioQuality quality) {
    _update(state.copyWith(cellularOnlineAudioQualityPreference: quality));
  }

  void setEnableReplayGain(bool value) {
    _update(state.copyWith(enableReplayGain: value));
  }

  void setEnableAutoMix(bool value) {
    _update(state.copyWith(enableAutoMix: value));
  }

  void setEnableSongMap(bool value) {
    _update(state.copyWith(enableSongMap: value));
  }

  void setMixWithOtherApps(bool value) {
    _update(state.copyWith(mixWithOtherApps: value));
  }

  void setWriteDownloadReplayGainTags(bool value) {
    _update(state.copyWith(writeDownloadReplayGainTags: value));
  }

  void setEnablePlaybackAudioCache(bool value) {
    _update(state.copyWith(enablePlaybackAudioCache: value));
  }

  void setEnableCellularAudioCache(bool value) {
    _update(state.copyWith(enableCellularAudioCache: value));
  }

  void setAudioCacheLimitBytes(int value) {
    if (!AudioCachePolicy.limits.contains(value)) return;
    _update(state.copyWith(audioCacheLimitBytes: value));
  }

  void setAutoCheckUpdates(bool value) {
    _update(state.copyWith(autoCheckUpdates: value));
  }

  void setGitHubDownloadProxyAutoUpdateEnabled(bool value) {
    _update(state.copyWith(githubDownloadProxyAutoUpdateEnabled: value));
  }

  void setGitHubDownloadProxyId(String? proxyId) {
    final normalized = proxyId?.trim() ?? '';
    _update(
      state.copyWith(
        githubDownloadProxyId: normalized.isEmpty ? null : normalized,
        clearGitHubDownloadProxyId: normalized.isEmpty,
      ),
    );
  }

  void setPlayerStageId(String stageId) {
    final normalized = AppPlayerStageRegistry.instance.normalizeId(stageId);
    _update(state.copyWith(playerStageId: normalized));
  }

  void setPlayerBackdropId(String backdropId) {
    final normalized = AppPlayerBackdropRegistry.instance.normalizeId(
      backdropId,
    );
    _update(state.copyWith(playerBackdropId: normalized));
  }

  void setPlayerLyricsId(String lyricsId) {
    final normalized = AppPlayerLyricsRegistry.instance.normalizeId(lyricsId);
    _update(state.copyWith(playerLyricsId: normalized));
  }

  void setPlayerWideView(AppPlayerWideView view) {
    _update(state.copyWith(playerWideView: view));
  }

  void setPlayerAppearance(AppPlayerAppearance appearance) {
    _update(state.copyWith(playerAppearance: appearance));
  }

  void setLyricHighlightMode(AppLyricHighlightMode mode) {
    _update(state.copyWith(lyricHighlightMode: mode));
  }

  void setLyricHighlightPreset(AppLyricHighlightColor color) {
    _update(
      state.copyWith(
        lyricHighlightMode: AppLyricHighlightMode.preset,
        lyricHighlightPreset: color,
      ),
    );
  }

  void setLyricHighlightCustomColor(int colorValue) {
    _update(
      state.copyWith(
        lyricHighlightMode: AppLyricHighlightMode.custom,
        lyricHighlightCustomColor: colorValue,
      ),
    );
  }

  void setLyricAuxiliaryMode(AppLyricAuxiliaryMode mode) {
    _update(state.copyWith(lyricAuxiliaryMode: mode));
  }

  void setLyricPhotoBrightness(double brightness, {bool persist = true}) {
    final next = state.copyWith(
      lyricPhotoBrightness: brightness.isFinite
          ? brightness.clamp(0.0, 1.0)
          : 1.0,
    );
    if (persist) {
      _update(next);
    } else {
      state = next;
    }
  }

  void setLyricFontPreset(AppLyricFontPreset preset) {
    _update(state.copyWith(lyricFontPreset: preset));
  }

  void setEnableWordByWordLyric(bool value) {
    _update(state.copyWith(enableWordByWordLyric: value));
  }

  void setEnableDesktopLyric(bool value) {
    _update(state.copyWith(enableDesktopLyric: value));
  }

  void setEnableDesktopLyricLock(bool value) {
    _update(state.copyWith(enableDesktopLyricLock: value));
  }

  void setLastSelectedOnlineAudioQualityName(String qualityName) {
    final normalized = qualityName.trim();
    if (normalized.isEmpty) {
      return;
    }
    _update(state.copyWith(lastSelectedOnlineAudioQualityName: normalized));
  }

  void setAuthToken(String token) {
    _replaceSession(token.trim(), null, null);
  }

  /// 一次性设置 access_token、refresh_token 和过期时间。
  void setTokens(String accessToken, String refreshToken, int expiresAt) {
    _replaceSession(accessToken.trim(), refreshToken.trim(), expiresAt);
  }

  void clearAuthToken() {
    _replaceSession(null, null, null);
  }

  void _replaceSession(
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  ) {
    final write = _storeSessionTokens(accessToken, refreshToken, expiresAt);
    ref.read(authSessionRevisionProvider.notifier).advance();
    unawaited(
      write.catchError((Object _) {
        debugPrint('Failed to persist auth session');
      }),
    );
  }

  /// refresh 后同步内存状态并定向持久化，不触发 apiDioProvider 重建。
  Future<void> persistTokens(
    String accessToken,
    String refreshToken,
    int expiresAt,
  ) => _storeSessionTokens(accessToken.trim(), refreshToken.trim(), expiresAt);

  Future<void> _storeSessionTokens(
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  ) {
    final write = ref
        .read(appConfigDataSourceProvider)
        .saveTokens(accessToken, refreshToken, expiresAt);
    globalTokenHolder
      ..accessToken = accessToken
      ..refreshToken = refreshToken
      ..expiresAt = expiresAt;
    state = _withLiveTokens(state);
    return write;
  }

  void _update(AppConfigState next, {bool persist = true}) {
    final effective = _withLiveTokens(next);
    state = effective;
    if (!persist) {
      return;
    }
    _persist();
  }

  Future<void> _hydrate() async {
    final loaded = await (ref.read(bootstrapAppConfigProvider) == null
        ? ref.read(appConfigDataSourceProvider).load()
        : Future.value(ref.read(bootstrapAppConfigProvider)!));
    if (!ref.mounted) return;
    var customSkin = loaded.customSkinConfig;
    var skinId = loaded.skinId;
    final store = ref.read(appCustomSkinStoreProvider);
    if (customSkin != null && !await store.validateConfig(customSkin)) {
      final fallbackToClassic = skinId == AppSkinRegistry.customImageId;
      try {
        await ref
            .read(appConfigDataSourceProvider)
            .clearInvalidCustomSkin(fallbackToClassic: fallbackToClassic);
      } catch (_) {
        // 损坏配置不能阻断启动，内存状态仍回退到可用皮肤。
      }
      customSkin = null;
      if (fallbackToClassic) {
        skinId = AppSkinRegistry.classicId;
      }
    }
    if (!ref.mounted) {
      return;
    }
    globalTokenHolder.restoreStoredSession(
      loaded.authToken,
      loaded.refreshToken,
      loaded.tokenExpiresAt,
    );
    final accessToken = globalTokenHolder.accessToken;
    final refreshToken = globalTokenHolder.refreshToken;
    state = state.copyWith(
      uiStylePreference: loaded.uiStylePreference,
      uiStyle: loaded.uiStyle,
      themeMode: loaded.themeMode,
      themeAccent: loaded.themeAccent,
      skinId: skinId,
      customSkinConfig: customSkin,
      clearCustomSkinConfig: customSkin == null,
      enableSkinAnimation: loaded.enableSkinAnimation,
      showContentBackground: loaded.showContentBackground,
      isMonochrome: loaded.isMonochrome,
      localeCode: loaded.localeCode,
      keepQueueOnListSongTap: loaded.keepQueueOnListSongTap,
      playbackEnginePreference: loaded.playbackEnginePreference,
      clearPlaybackEnginePreference: loaded.playbackEnginePreference == null,
      mpvEqualizer: loaded.mpvEqualizer,
      wifiOnlineAudioQualityPreference: loaded.wifiOnlineAudioQualityPreference,
      cellularOnlineAudioQualityPreference:
          loaded.cellularOnlineAudioQualityPreference,
      enableReplayGain: loaded.enableReplayGain,
      enableAutoMix: loaded.enableAutoMix,
      enableSongMap: loaded.enableSongMap,
      mixWithOtherApps: loaded.mixWithOtherApps,
      writeDownloadReplayGainTags: loaded.writeDownloadReplayGainTags,
      enablePlaybackAudioCache: loaded.enablePlaybackAudioCache,
      enableCellularAudioCache: loaded.enableCellularAudioCache,
      audioCacheLimitBytes: loaded.audioCacheLimitBytes,
      autoCheckUpdates: loaded.autoCheckUpdates,
      githubDownloadProxyAutoUpdateEnabled:
          loaded.githubDownloadProxyAutoUpdateEnabled,
      playerStageId: loaded.playerStageId,
      playerBackdropId: loaded.playerBackdropId,
      playerLyricsId: loaded.playerLyricsId,
      playerWideView: loaded.playerWideView,
      playerAppearance: loaded.playerAppearance,
      lyricHighlightMode: loaded.lyricHighlightMode,
      lyricHighlightPreset: loaded.lyricHighlightPreset,
      lyricHighlightCustomColor: loaded.lyricHighlightCustomColor,
      clearLyricHighlightCustomColor: loaded.lyricHighlightCustomColor == null,
      lyricPhotoBrightness: loaded.lyricPhotoBrightness,
      lyricAuxiliaryMode: loaded.lyricAuxiliaryMode,
      lyricFontPreset: loaded.lyricFontPreset,
      enableWordByWordLyric: loaded.enableWordByWordLyric,
      enableDesktopLyric: loaded.enableDesktopLyric,
      enableDesktopLyricLock: loaded.enableDesktopLyricLock,
      lastSelectedOnlineAudioQualityName:
          loaded.lastSelectedOnlineAudioQualityName,
      githubDownloadProxyId: loaded.githubDownloadProxyId,
      clearGitHubDownloadProxyId: loaded.githubDownloadProxyId == null,
      authToken: accessToken,
      clearToken: accessToken == null,
      refreshToken: refreshToken,
      clearRefreshToken: refreshToken == null,
      tokenExpiresAt: globalTokenHolder.expiresAt,
    );
    try {
      await store.cleanupOrphans(customSkin);
    } catch (_) {
      // 孤儿资源留待下次启动重试，不影响配置水合。
    }
  }

  AppConfigState _withLiveTokens(AppConfigState next) {
    final accessToken = globalTokenHolder.accessToken;
    final refreshToken = globalTokenHolder.refreshToken;
    return next.copyWith(
      authToken: accessToken,
      clearToken: accessToken == null,
      refreshToken: refreshToken,
      tokenExpiresAt: globalTokenHolder.expiresAt,
      clearRefreshToken: refreshToken == null,
    );
  }

  Future<T> _enqueuePersistence<T>(Future<T> Function() operation) {
    final result = _persistenceQueue.then((_) => operation());
    _persistenceQueue = result.then<void>((_) {}, onError: (_, _) {});
    return result;
  }

  void _persist() {
    unawaited(
      _enqueuePersistence(() async {
        if (!ref.mounted) {
          return;
        }
        await ref.read(appConfigDataSourceProvider).save(state);
      }).catchError((_) {}),
    );
  }
}

/// Bootstrap has already read persistence before constructing the audio service.
final bootstrapAppConfigProvider = Provider<AppConfigState?>((ref) => null);

/// An engine is installed once, before AudioService creates the player.
final activePlaybackEngineProvider = Provider<AppPlaybackEngine>((ref) {
  return (ref.watch(bootstrapAppConfigProvider) ?? AppConfigState.initial)
      .playbackEngine;
});

final mpvAudioPlatformProvider = Provider<MpvAudioPlatform?>((ref) => null);

final appConfigDataSourceProvider = Provider<AppConfigDataSource>((ref) {
  return const AppConfigDataSource();
});

final appCustomSkinStoreProvider = Provider<AppCustomSkinStore>((ref) {
  return AppCustomSkinStore();
});

final appConfigProvider = NotifierProvider<AppConfigController, AppConfigState>(
  AppConfigController.new,
);
