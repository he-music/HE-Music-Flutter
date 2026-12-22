import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'app_player_appearance.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'app_ui_style.dart';
import 'app_lyric_auxiliary_mode.dart';
import 'app_player_wide_view.dart';
import '../../core/audio/cache/audio_cache_policy.dart';
import '../../core/audio/mpv_equalizer_settings.dart';

import 'app_custom_skin_config.dart';
import 'app_config_state.dart';
import 'app_lyric_font_preset.dart';
import 'app_lyric_highlight_color.dart';
import 'app_lyric_highlight_mode.dart';
import 'app_online_audio_quality.dart';
import 'app_playback_engine.dart';
import 'app_theme_accent.dart';
import 'app_theme_mode.dart';
import '../theme/player/app_player_style_registry.dart';
import '../theme/skin/app_skin_registry.dart';

const _uiStyleKey = 'app_config.ui_style';
const _uiStylePreferenceKey = 'app_config.ui_style_preference';
const _themeModeKey = 'app_config.theme_mode';
const _themeAccentKey = 'app_config.theme_accent';
const _skinIdKey = 'app_config.skin_id';
const _customSkinKey = 'app_config.custom_skin';
const _skinAnimationEnabledKey = 'app_config.skin_animation_enabled';
const _showContentBackgroundKey = 'app_config.show_content_background';
const _monochromeKey = 'app_config.monochrome';
const _localeKey = 'app_config.locale';
const _legacyOnlineAudioQualityPreferenceKey =
    'app_config.online_audio_quality_preference';
const _enableReplayGainKey = 'app_config.enable_replay_gain';
const _enableAutoMixKey = 'app_config.enable_auto_mix';
const _enableSongMapKey = 'app_config.enable_song_map';
const _mixWithOtherAppsKey = 'app_config.mix_with_other_apps';
const _writeDownloadReplayGainTagsKey =
    'app_config.write_download_replay_gain_tags';
const _wifiOnlineAudioQualityPreferenceKey =
    'app_config.wifi_online_audio_quality_preference';
const _keepQueueOnListSongTapKey = 'app_config.keep_queue_on_list_song_tap';
const _playbackEngineKey = 'app_config.playback_engine';
const _mpvEqualizerKey = 'app_config.mpv_equalizer';
const _cellularOnlineAudioQualityPreferenceKey =
    'app_config.cellular_online_audio_quality_preference';
const _lastSelectedOnlineAudioQualityNameKey =
    'app_config.last_selected_online_audio_quality';
const _autoCheckUpdatesKey = 'app_config.auto_check_updates';
const _githubDownloadProxyAutoUpdateEnabledKey =
    'app_config.github_download_proxy_auto_update_enabled';
const _githubDownloadProxyIdKey = 'app_config.github_download_proxy_id';
const _playerStageIdKey = 'app_config.player_stage_id';
const _playerBackdropIdKey = 'app_config.player_backdrop_id';
const _playerLyricsIdKey = 'app_config.player_lyrics_id';
const _playerWideViewKey = 'app_config.player_wide_view';
const _playerAppearanceKey = 'app_config.player_appearance';
const _legacyPlayerStyleIdKey = 'app_config.player_style_id';
const _legacyLyricHighlightColorKey = 'app_config.lyric_highlight_color';
const _lyricHighlightModeKey = 'app_config.lyric_highlight_mode';
const _lyricHighlightPresetKey = 'app_config.lyric_highlight_preset';
const _lyricHighlightCustomColorKey = 'app_config.lyric_highlight_custom_color';
const _lyricPhotoBrightnessKey = 'app_config.lyric_photo_brightness';
const _lyricFontPresetKey = 'app_config.lyric_font_preset';
const _enableWordByWordLyricKey = 'app_config.enable_word_by_word_lyric';
const _enableDesktopLyricKey = 'app_config.enable_desktop_lyric';
const _enableDesktopLyricLockKey = 'app_config.enable_desktop_lyric_lock';
const _authTokenKey = 'app_config.auth_token';
const _refreshTokenKey = 'app_config.refresh_token';
const _tokenExpiresAtKey = 'app_config.token_expires_at';
const _authSessionKey = 'app_config.auth_session';
const _playbackAudioCacheKey = 'app_config.enable_playback_audio_cache';
const _cellularAudioCacheKey = 'app_config.enable_cellular_audio_cache';
const _audioCacheLimitKey = 'app_config.audio_cache_limit_bytes';

bool _defaultPlaybackAudioCacheEnabled() {
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => false,
    _ => true,
  };
}

class AppConfigDataSource {
  const AppConfigDataSource();

  // 前台和后台音频可能使用不同的数据源实例，但必须按同一顺序写凭据。
  static Future<void> _tokenWrites = Future<void>.value();

  Future<AppConfigState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final (authToken, refreshToken, tokenExpiresAt) = _readTokens(prefs);
    await _migrateAudioQualityPreferences(prefs);
    final lyricHighlightMode = _readLyricHighlightMode(prefs);
    final storedCustomSkin = prefs.getString(_customSkinKey);
    final customSkin = AppCustomSkinConfig.tryDecode(storedCustomSkin);
    if (prefs.containsKey(_customSkinKey) && customSkin == null) {
      await prefs.remove(_customSkinKey);
    }
    final skinId = _readSkinId(
      prefs.getString(_skinIdKey),
      hasCustomSkin: customSkin != null,
    );
    final legacyStyleId = prefs.getString(_legacyPlayerStyleIdKey);
    final (
      playerStageId,
      playerBackdropId,
      playerLyricsId,
    ) = legacyStyleId != null
        ? _migrateLegacyStyleId(legacyStyleId)
        : (
            AppPlayerStageRegistry.instance.normalizeId(
              prefs.getString(_playerStageIdKey),
            ),
            AppPlayerBackdropRegistry.instance.normalizeId(
              prefs.getString(_playerBackdropIdKey),
            ),
            AppPlayerLyricsRegistry.instance.normalizeId(
              prefs.getString(_playerLyricsIdKey),
            ),
          );
    await prefs.remove(_legacyPlayerStyleIdKey);
    await prefs.setString(_playerStageIdKey, playerStageId);
    await prefs.setString(_playerBackdropIdKey, playerBackdropId);
    await prefs.setString(_playerLyricsIdKey, playerLyricsId);
    if (prefs.containsKey(_skinIdKey) &&
        prefs.getString(_skinIdKey) != skinId) {
      await prefs.setString(_skinIdKey, skinId);
    }
    final storedUiStyle = prefs.getString(_uiStyleKey);
    final uiStylePreference = prefs.containsKey(_uiStylePreferenceKey)
        ? AppUiStylePreference.parse(prefs.getString(_uiStylePreferenceKey))
        : storedUiStyle == null
        ? AppUiStylePreference.platform
        : AppUiStylePreference.parse(storedUiStyle);
    final uiStyle = uiStylePreference.resolve(defaultTargetPlatform);
    return AppConfigState.initial.copyWith(
      enablePlaybackAudioCache: switch (prefs.get(_playbackAudioCacheKey)) {
        bool value => value,
        _ => _defaultPlaybackAudioCacheEnabled(),
      },
      enableCellularAudioCache: switch (prefs.get(_cellularAudioCacheKey)) {
        bool value => value,
        _ => false,
      },
      audioCacheLimitBytes: _readAudioCacheLimit(
        prefs.get(_audioCacheLimitKey),
      ),
      uiStylePreference: uiStylePreference,
      uiStyle: uiStyle,
      themeMode: _readThemeMode(prefs.getString(_themeModeKey)),
      themeAccent: AppThemeAccent.fromValue(prefs.getString(_themeAccentKey)),
      skinId: skinId,
      customSkinConfig: customSkin,
      enableSkinAnimation:
          prefs.getBool(_skinAnimationEnabledKey) ??
          AppConfigState.initial.enableSkinAnimation,
      showContentBackground:
          prefs.getBool(_showContentBackgroundKey) ??
          AppConfigState.initial.showContentBackground,
      isMonochrome: prefs.getBool(_monochromeKey) ?? false,
      localeCode: _readLocaleCode(prefs.getString(_localeKey)),
      enableReplayGain:
          prefs.getBool(_enableReplayGainKey) ??
          AppConfigState.initial.enableReplayGain,
      enableAutoMix:
          prefs.getBool(_enableAutoMixKey) ??
          AppConfigState.initial.enableAutoMix,
      enableSongMap:
          prefs.getBool(_enableSongMapKey) ??
          AppConfigState.initial.enableSongMap,
      mixWithOtherApps:
          prefs.getBool(_mixWithOtherAppsKey) ??
          AppConfigState.initial.mixWithOtherApps,
      writeDownloadReplayGainTags:
          prefs.getBool(_writeDownloadReplayGainTagsKey) ??
          AppConfigState.initial.writeDownloadReplayGainTags,
      keepQueueOnListSongTap:
          prefs.getBool(_keepQueueOnListSongTapKey) ??
          AppConfigState.initial.keepQueueOnListSongTap,
      playbackEnginePreference: AppPlaybackEngine.fromPreference(
        prefs.getString(_playbackEngineKey),
      ),
      mpvEqualizer: MpvEqualizerSettings.decode(switch (prefs.get(
        _mpvEqualizerKey,
      )) {
        String value => value,
        _ => null,
      }),
      wifiOnlineAudioQualityPreference: _readNetworkAudioQuality(
        prefs,
        _wifiOnlineAudioQualityPreferenceKey,
        fallback: AppConfigState.initial.wifiOnlineAudioQualityPreference,
      ),
      cellularOnlineAudioQualityPreference: _readNetworkAudioQuality(
        prefs,
        _cellularOnlineAudioQualityPreferenceKey,
        fallback: AppConfigState.initial.cellularOnlineAudioQualityPreference,
      ),
      autoCheckUpdates: prefs.getBool(_autoCheckUpdatesKey) ?? true,
      githubDownloadProxyAutoUpdateEnabled:
          prefs.getBool(_githubDownloadProxyAutoUpdateEnabledKey) ?? true,
      playerStageId: playerStageId,
      playerBackdropId: playerBackdropId,
      playerLyricsId: playerLyricsId,
      playerWideView: AppPlayerWideView.parse(
        prefs.getString(_playerWideViewKey),
      ),
      playerAppearance: AppPlayerAppearance.decode(
        prefs.getString(_playerAppearanceKey),
      ),
      lyricHighlightMode: lyricHighlightMode,
      lyricHighlightPreset: _readLyricHighlightPreset(prefs),
      lyricHighlightCustomColor: _readLyricHighlightCustomColor(prefs),
      clearLyricHighlightCustomColor:
          _readLyricHighlightCustomColor(prefs) == null,
      lyricAuxiliaryMode: AppLyricAuxiliaryMode.fromValue(
        prefs.getString('app_config.lyric_auxiliary_mode'),
      ),
      lyricPhotoBrightness: _readLyricPhotoBrightness(
        prefs.get(_lyricPhotoBrightnessKey),
      ),
      lyricFontPreset: AppLyricFontPreset.fromValue(
        prefs.getString(_lyricFontPresetKey),
      ),
      enableWordByWordLyric:
          prefs.getBool(_enableWordByWordLyricKey) ??
          AppConfigState.initial.enableWordByWordLyric,
      enableDesktopLyric: prefs.getBool(_enableDesktopLyricKey) ?? false,
      enableDesktopLyricLock:
          prefs.getBool(_enableDesktopLyricLockKey) ?? false,
      lastSelectedOnlineAudioQualityName:
          _readLastSelectedOnlineAudioQualityName(
            prefs.getString(_lastSelectedOnlineAudioQualityNameKey),
          ),
      githubDownloadProxyId: _readNullableString(
        prefs.getString(_githubDownloadProxyIdKey),
      ),
      authToken: authToken,
      clearToken: authToken == null,
      refreshToken: refreshToken,
      clearRefreshToken: refreshToken == null,
      tokenExpiresAt: tokenExpiresAt,
    );
  }

  static int _readAudioCacheLimit(Object? value) =>
      value is int && AudioCachePolicy.limits.contains(value)
      ? value
      : AudioCachePolicy.defaultLimitBytes;

  Future<void> save(AppConfigState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_playbackAudioCacheKey, state.enablePlaybackAudioCache);
    await prefs.setBool(_cellularAudioCacheKey, state.enableCellularAudioCache);
    await prefs.setInt(
      _audioCacheLimitKey,
      _readAudioCacheLimit(state.audioCacheLimitBytes),
    );
    await prefs.setString(_uiStyleKey, state.uiStyle.name);
    await prefs.setString(_uiStylePreferenceKey, state.uiStylePreference.name);
    await prefs.remove('app_config.glass_mode');
    await prefs.setString(_themeModeKey, state.themeMode.name);
    await prefs.setString(_themeAccentKey, state.themeAccent.value);
    await prefs.setString(_skinIdKey, state.skinId);
    final customSkin = state.customSkinConfig;
    if (customSkin == null) {
      await prefs.remove(_customSkinKey);
    } else {
      await prefs.setString(_customSkinKey, customSkin.encode());
    }
    await prefs.setBool(_skinAnimationEnabledKey, state.enableSkinAnimation);
    await prefs.setBool(
      _keepQueueOnListSongTapKey,
      state.keepQueueOnListSongTap,
    );
    await _writePlaybackEnginePreference(prefs, state.playbackEnginePreference);
    await _writeMpvEqualizer(prefs, state.mpvEqualizer);
    await prefs.setBool(_showContentBackgroundKey, state.showContentBackground);
    await prefs.setBool(_monochromeKey, state.isMonochrome);
    await prefs.setString(_localeKey, state.localeCode);
    await prefs.setString(
      _wifiOnlineAudioQualityPreferenceKey,
      state.wifiOnlineAudioQualityPreference.value,
    );
    await prefs.setString(
      _cellularOnlineAudioQualityPreferenceKey,
      state.cellularOnlineAudioQualityPreference.value,
    );
    await prefs.remove(_legacyOnlineAudioQualityPreferenceKey);
    await prefs.setBool(_enableReplayGainKey, state.enableReplayGain);
    await prefs.setBool(_enableAutoMixKey, state.enableAutoMix);
    await prefs.setBool(_enableSongMapKey, state.enableSongMap);
    await prefs.setBool(_mixWithOtherAppsKey, state.mixWithOtherApps);
    await prefs.setBool(
      _writeDownloadReplayGainTagsKey,
      state.writeDownloadReplayGainTags,
    );
    await prefs.setBool(_autoCheckUpdatesKey, state.autoCheckUpdates);
    await prefs.setBool(
      _githubDownloadProxyAutoUpdateEnabledKey,
      state.githubDownloadProxyAutoUpdateEnabled,
    );
    await prefs.setString(
      _playerStageIdKey,
      AppPlayerStageRegistry.instance.normalizeId(state.playerStageId),
    );
    await prefs.setString(
      _playerBackdropIdKey,
      AppPlayerBackdropRegistry.instance.normalizeId(state.playerBackdropId),
    );
    await prefs.setString(
      _playerLyricsIdKey,
      AppPlayerLyricsRegistry.instance.normalizeId(state.playerLyricsId),
    );
    await prefs.setString(_playerWideViewKey, state.playerWideView.name);
    await prefs.setString(
      _playerAppearanceKey,
      state.playerAppearance.encode(),
    );
    await prefs.setString(
      _lyricHighlightModeKey,
      state.lyricHighlightMode.value,
    );
    await prefs.setString(
      _lyricHighlightPresetKey,
      state.lyricHighlightPreset.value,
    );
    final lyricHighlightCustomColor = state.lyricHighlightCustomColor;
    if (lyricHighlightCustomColor == null) {
      await prefs.remove(_lyricHighlightCustomColorKey);
    } else {
      await prefs.setString(
        _lyricHighlightCustomColorKey,
        lyricHighlightCustomColor.toString(),
      );
    }
    await prefs.setString(
      'app_config.lyric_auxiliary_mode',
      state.lyricAuxiliaryMode.name,
    );
    await prefs.setDouble(
      _lyricPhotoBrightnessKey,
      _readLyricPhotoBrightness(state.lyricPhotoBrightness),
    );
    await prefs.setString(_lyricFontPresetKey, state.lyricFontPreset.value);
    await prefs.setBool(_enableWordByWordLyricKey, state.enableWordByWordLyric);
    await prefs.setBool(_enableDesktopLyricKey, state.enableDesktopLyric);
    await prefs.setBool(
      _enableDesktopLyricLockKey,
      state.enableDesktopLyricLock,
    );
    final lastSelected = state.lastSelectedOnlineAudioQualityName?.trim();
    if (lastSelected == null || lastSelected.isEmpty) {
      await prefs.remove(_lastSelectedOnlineAudioQualityNameKey);
    } else {
      await prefs.setString(
        _lastSelectedOnlineAudioQualityNameKey,
        lastSelected,
      );
    }
    final githubDownloadProxyId = state.githubDownloadProxyId?.trim() ?? '';
    if (githubDownloadProxyId.isEmpty) {
      await prefs.remove(_githubDownloadProxyIdKey);
    } else {
      await prefs.setString(_githubDownloadProxyIdKey, githubDownloadProxyId);
    }
  }

  Future<void> savePlaybackEnginePreference(AppPlaybackEngine engine) async {
    final prefs = await SharedPreferences.getInstance();
    await _writePlaybackEnginePreference(prefs, engine);
  }

  Future<void> saveMpvEqualizer(MpvEqualizerSettings settings) async {
    await _writeMpvEqualizer(await SharedPreferences.getInstance(), settings);
  }

  Future<void> _writeMpvEqualizer(
    SharedPreferences prefs,
    MpvEqualizerSettings settings,
  ) async {
    final saved = settings == MpvEqualizerSettings.off
        ? await prefs.remove(_mpvEqualizerKey)
        : await prefs.setString(_mpvEqualizerKey, settings.encode());
    if (!saved) throw StateError('Could not save MPV equalizer');
  }

  Future<void> _writePlaybackEnginePreference(
    SharedPreferences prefs,
    AppPlaybackEngine? engine,
  ) async {
    final saved = engine == null
        ? await prefs.remove(_playbackEngineKey)
        : await prefs.setString(_playbackEngineKey, engine.name);
    if (!saved) throw StateError('Could not save playback engine preference');
  }

  /// 刷新、登录、登出集中写入一份凭据，普通设置保存不触碰它。
  Future<void> saveTokens(
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  ) {
    final access = _readNullableString(accessToken);
    final refresh = _readNullableString(refreshToken);
    // 登出也写入快照，不能回退到遗留 key 恢复旧会话。
    final encoded = jsonEncode({
      'access_token': ?access,
      if (access != null && refresh != null) 'refresh_token': refresh,
      if (access != null && refresh != null && expiresAt != null)
        'expires_at': expiresAt,
    });
    final write = _tokenWrites.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_authSessionKey, encoded)) {
        throw StateError('Failed to save auth session');
      }
      for (final key in [_authTokenKey, _refreshTokenKey, _tokenExpiresAtKey]) {
        if (prefs.containsKey(key)) {
          await prefs.remove(key);
        }
      }
    });
    _tokenWrites = write.then<void>((_) {}, onError: (_, _) {});
    return write;
  }

  /// 自定义皮肤配置与当前皮肤 ID 使用可回滚的独立提交边界。
  Future<void> replaceCustomSkin(AppCustomSkinConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    final previousCustom = prefs.getString(_customSkinKey);
    final previousSkin = prefs.getString(_skinIdKey);
    try {
      if (!await prefs.setString(_customSkinKey, config.encode())) {
        throw StateError('保存自定义皮肤配置失败');
      }
      if (!await prefs.setString(_skinIdKey, AppSkinRegistry.customImageId)) {
        throw StateError('应用自定义皮肤失败');
      }
    } catch (error) {
      final restoredCustom = previousCustom == null
          ? await prefs.remove(_customSkinKey)
          : await prefs.setString(_customSkinKey, previousCustom);
      final restoredSkin = previousSkin == null
          ? await prefs.remove(_skinIdKey)
          : await prefs.setString(_skinIdKey, previousSkin);
      if (!restoredCustom || !restoredSkin) {
        throw StateError('自定义皮肤保存失败且旧配置恢复失败');
      }
      throw StateError('自定义皮肤保存失败: $error');
    }
  }

  /// 返回删除后应继续使用的皮肤 ID。
  Future<String> deleteCustomSkin() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getString(_skinIdKey);
    final normalized = AppSkinRegistry.builtInIds.contains(current)
        ? current!
        : AppSkinRegistry.classicId;
    final fallbackToClassic = current == AppSkinRegistry.customImageId;
    if (fallbackToClassic &&
        !await prefs.setString(_skinIdKey, AppSkinRegistry.classicId)) {
      throw StateError('回退经典皮肤失败');
    }
    if (!await prefs.remove(_customSkinKey)) {
      if (fallbackToClassic &&
          !await prefs.setString(_skinIdKey, AppSkinRegistry.customImageId)) {
        throw StateError('删除自定义皮肤失败且旧皮肤恢复失败');
      }
      throw StateError('删除自定义皮肤配置失败');
    }
    return fallbackToClassic ? AppSkinRegistry.classicId : normalized;
  }

  Future<void> clearInvalidCustomSkin({required bool fallbackToClassic}) async {
    final prefs = await SharedPreferences.getInstance();
    if (fallbackToClassic &&
        !await prefs.setString(_skinIdKey, AppSkinRegistry.classicId)) {
      throw StateError('回退经典皮肤失败');
    }
    if (!await prefs.remove(_customSkinKey)) {
      throw StateError('清理损坏的自定义皮肤配置失败');
    }
  }

  String? _readLastSelectedOnlineAudioQualityName(String? value) {
    return _readNullableString(value);
  }

  AppOnlineAudioQuality _readNetworkAudioQuality(
    SharedPreferences prefs,
    String key, {
    required AppOnlineAudioQuality fallback,
  }) {
    final value = prefs.getString(key);
    if (value != null) {
      return AppOnlineAudioQuality.fromValue(value);
    }
    final legacyValue = prefs.getString(_legacyOnlineAudioQualityPreferenceKey);
    return legacyValue == null
        ? fallback
        : AppOnlineAudioQuality.fromValue(legacyValue);
  }

  Future<void> _migrateAudioQualityPreferences(SharedPreferences prefs) async {
    final legacy = prefs.getString(_legacyOnlineAudioQualityPreferenceKey);
    if (legacy == null) {
      return;
    }
    final normalized = AppOnlineAudioQuality.fromValue(legacy).value;
    if (!prefs.containsKey(_wifiOnlineAudioQualityPreferenceKey)) {
      await prefs.setString(_wifiOnlineAudioQualityPreferenceKey, normalized);
    }
    if (!prefs.containsKey(_cellularOnlineAudioQualityPreferenceKey)) {
      await prefs.setString(
        _cellularOnlineAudioQualityPreferenceKey,
        normalized,
      );
    }
    await prefs.remove(_legacyOnlineAudioQualityPreferenceKey);
  }

  String? _readNullableString(String? value) {
    final normalized = value?.trim() ?? '';
    return normalized.isEmpty ? null : normalized;
  }

  (String?, String?, int?) _readTokens(SharedPreferences prefs) {
    final session = prefs.get(_authSessionKey);
    if (session == null) {
      return (
        _readNullableString(prefs.getString(_authTokenKey)),
        _readNullableString(prefs.getString(_refreshTokenKey)),
        prefs.getInt(_tokenExpiresAtKey),
      );
    }
    if (session is String) {
      try {
        final data = jsonDecode(session);
        if (data case {'access_token': final String access}) {
          final refresh = data['refresh_token'];
          final expiresAt = data['expires_at'];
          return (
            _readNullableString(access),
            refresh is String ? _readNullableString(refresh) : null,
            expiresAt is int ? expiresAt : null,
          );
        }
      } on FormatException {
        // 损坏的快照也不能回退到旧会话。
      }
    }
    return (null, null, null);
  }

  AppThemeMode _readThemeMode(String? value) {
    for (final item in AppThemeMode.values) {
      if (item.name == value) {
        return item;
      }
    }
    return AppConfigState.initial.themeMode;
  }

  String _readSkinId(String? value, {required bool hasCustomSkin}) {
    if (AppSkinRegistry.builtInIds.contains(value)) {
      return value!;
    }
    if (hasCustomSkin && value == AppSkinRegistry.customImageId) {
      return value!;
    }
    return AppSkinRegistry.classicId;
  }

  String _readLocaleCode(String? value) {
    if (value == 'system' || value == 'zh' || value == 'en') {
      return value!;
    }
    return AppConfigState.initial.localeCode;
  }

  AppLyricHighlightMode _readLyricHighlightMode(SharedPreferences prefs) {
    final stored = prefs.getString(_lyricHighlightModeKey);
    if (stored != null) {
      return AppLyricHighlightMode.fromValue(stored);
    }
    if (prefs.containsKey(_legacyLyricHighlightColorKey)) {
      return AppLyricHighlightMode.preset;
    }
    return AppConfigState.initial.lyricHighlightMode;
  }

  AppLyricHighlightColor _readLyricHighlightPreset(SharedPreferences prefs) {
    final stored = prefs.getString(_lyricHighlightPresetKey);
    if (stored != null) {
      return AppLyricHighlightColor.fromValue(stored);
    }
    return AppLyricHighlightColor.fromValue(
      prefs.getString(_legacyLyricHighlightColorKey),
    );
  }

  double _readLyricPhotoBrightness(Object? value) {
    if (value is! num || !value.isFinite) return 1.0;
    return value.toDouble().clamp(0.0, 1.0);
  }

  int? _readLyricHighlightCustomColor(SharedPreferences prefs) {
    final stored = prefs.getString(_lyricHighlightCustomColorKey)?.trim() ?? '';
    if (stored.isEmpty) {
      return null;
    }
    final colorValue = int.tryParse(stored);
    if (colorValue == null) {
      return null;
    }
    return Color(colorValue).toARGB32();
  }
}

/// 将旧的单一 `player_style_id` 值映射到三轴，未知值回退默认组合。
/// 返回 `(stageId, backdropId, lyricsId)`。
(String, String, String) _migrateLegacyStyleId(String legacyId) {
  const cover = AppPlayerBackdropRegistry.coverGradientId;
  switch (legacyId) {
    case 'classic':
      return ('classic', cover, AppPlayerLyricsRegistry.legacyId);
    case 'fluid':
      return (
        'classic',
        AppPlayerBackdropRegistry.fluidId,
        AppPlayerLyricsRegistry.legacyId,
      );
    case 'vinyl':
      return ('vinyl', cover, AppPlayerLyricsRegistry.legacyId);
    case 'cassette':
      return ('cassette', cover, AppPlayerLyricsRegistry.legacyId);
    case 'artist_photo':
      return (
        'classic',
        AppPlayerBackdropRegistry.artistPhotoId,
        AppPlayerLyricsRegistry.legacyId,
      );
    case 'radial_spectrum':
      return ('radial_spectrum', cover, AppPlayerLyricsRegistry.legacyId);
    case 'monet_lyrics':
      return ('classic', cover, AppPlayerLyricsRegistry.monetId);
    case 'partita_lyrics':
      return ('classic', cover, AppPlayerLyricsRegistry.partitaId);
    case 'cadenza_lyrics':
      return ('classic', cover, AppPlayerLyricsRegistry.cadenzaId);
    default:
      return (
        AppPlayerStageRegistry.classicId,
        cover,
        AppPlayerLyricsRegistry.legacyId,
      );
  }
}
