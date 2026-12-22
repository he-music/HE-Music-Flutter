import 'package:flutter/foundation.dart';
import 'app_ui_style.dart';
import 'app_lyric_auxiliary_mode.dart';
import 'app_environment.dart';
import 'app_player_wide_view.dart';
import '../../core/audio/cache/audio_cache_policy.dart';
import '../../core/audio/mpv_equalizer_settings.dart';
import 'app_custom_skin_config.dart';
import 'app_lyric_font_preset.dart';
import 'app_lyric_highlight_color.dart';
import 'app_lyric_highlight_mode.dart';
import 'app_online_audio_quality.dart';
import 'app_playback_engine.dart';
import 'app_theme_accent.dart';
import 'app_theme_mode.dart';
import '../theme/player/app_player_style_registry.dart';
import 'app_player_appearance.dart';

class AppConfigState {
  const AppConfigState({
    required this.apiBaseUrl,
    this.uiStylePreference = AppUiStylePreference.platform,
    this.uiStyle = AppUiStyle.material,
    required this.themeMode,
    required this.themeAccent,
    required this.skinId,
    this.customSkinConfig,
    required this.enableSkinAnimation,
    required this.showContentBackground,
    required this.isMonochrome,
    required this.localeCode,
    this.keepQueueOnListSongTap = false,
    this.playbackEnginePreference,
    this.mpvEqualizer = MpvEqualizerSettings.off,
    required this.wifiOnlineAudioQualityPreference,
    required this.cellularOnlineAudioQualityPreference,
    required this.autoCheckUpdates,
    required this.githubDownloadProxyAutoUpdateEnabled,
    required this.playerStageId,
    required this.playerBackdropId,
    required this.playerLyricsId,
    this.playerWideView = AppPlayerWideView.split,
    this.playerAppearance = const AppPlayerAppearance(),
    required this.lyricHighlightMode,
    required this.lyricHighlightPreset,
    this.lyricHighlightCustomColor,
    required this.lyricFontPreset,
    required this.enableWordByWordLyric,
    required this.enableDesktopLyric,
    required this.enableDesktopLyricLock,
    this.lastSelectedOnlineAudioQualityName,
    this.githubDownloadProxyId,
    this.authToken,
    this.refreshToken,
    this.tokenExpiresAt,
    this.lyricPhotoBrightness = 1.0,
    this.lyricAuxiliaryMode = AppLyricAuxiliaryMode.translation,
    this.enableReplayGain = false,
    this.enableAutoMix = false,
    this.enableSongMap = false,
    this.mixWithOtherApps = false,
    this.writeDownloadReplayGainTags = false,
    this.enablePlaybackAudioCache = true,
    this.enableCellularAudioCache = false,
    this.audioCacheLimitBytes = AudioCachePolicy.defaultLimitBytes,
  });

  final String apiBaseUrl;
  final AppUiStylePreference uiStylePreference;
  final AppUiStyle uiStyle;
  final AppThemeMode themeMode;
  final AppThemeAccent themeAccent;
  final String skinId;
  final AppCustomSkinConfig? customSkinConfig;
  final bool enableSkinAnimation;
  final bool showContentBackground;
  final bool isMonochrome;
  final String localeCode;
  final bool keepQueueOnListSongTap;
  final AppPlaybackEngine? playbackEnginePreference;
  final MpvEqualizerSettings mpvEqualizer;

  AppPlaybackEngine get playbackEngine => AppPlaybackEngine.resolve(
    playbackEnginePreference,
    platform: defaultTargetPlatform,
    isWeb: kIsWeb,
  );

  final AppOnlineAudioQuality wifiOnlineAudioQualityPreference;
  final AppOnlineAudioQuality cellularOnlineAudioQualityPreference;
  final bool autoCheckUpdates;
  final bool githubDownloadProxyAutoUpdateEnabled;
  final String playerStageId;
  final String playerBackdropId;
  final String playerLyricsId;
  final AppPlayerWideView playerWideView;
  final AppPlayerAppearance playerAppearance;
  final AppLyricHighlightMode lyricHighlightMode;
  final AppLyricHighlightColor lyricHighlightPreset;
  final int? lyricHighlightCustomColor;
  final AppLyricFontPreset lyricFontPreset;
  final bool enableWordByWordLyric;
  final bool enableDesktopLyric;
  final bool enableDesktopLyricLock;
  final String? lastSelectedOnlineAudioQualityName;
  final String? githubDownloadProxyId;
  final String? authToken;
  final String? refreshToken;
  final int? tokenExpiresAt;

  /// 图片歌词背景亮度（写真和专辑封面共用）：0 最暗，1 原图（无遮罩）。
  final double lyricPhotoBrightness;
  final AppLyricAuxiliaryMode lyricAuxiliaryMode;
  final bool enableReplayGain;
  final bool enableAutoMix;
  final bool enableSongMap;
  final bool mixWithOtherApps;
  final bool writeDownloadReplayGainTags;
  final bool enablePlaybackAudioCache;
  final bool enableCellularAudioCache;
  final int audioCacheLimitBytes;
  AppUiStyle get effectiveUiStyle =>
      uiStylePreference.resolve(defaultTargetPlatform);

  AudioCachePolicy get audioCachePolicy => AudioCachePolicy(
    enabled: enablePlaybackAudioCache,
    allowCellular: enableCellularAudioCache,
    limitBytes: audioCacheLimitBytes,
  );

  AppConfigState copyWith({
    String? apiBaseUrl,
    AppUiStylePreference? uiStylePreference,
    AppUiStyle? uiStyle,
    AppThemeMode? themeMode,
    AppThemeAccent? themeAccent,
    String? skinId,
    AppCustomSkinConfig? customSkinConfig,
    bool clearCustomSkinConfig = false,
    bool? enableSkinAnimation,
    bool? showContentBackground,
    bool? isMonochrome,
    String? localeCode,
    bool? keepQueueOnListSongTap,
    AppPlaybackEngine? playbackEnginePreference,
    bool clearPlaybackEnginePreference = false,
    MpvEqualizerSettings? mpvEqualizer,
    AppOnlineAudioQuality? wifiOnlineAudioQualityPreference,
    AppOnlineAudioQuality? cellularOnlineAudioQualityPreference,
    bool? autoCheckUpdates,
    bool? githubDownloadProxyAutoUpdateEnabled,
    String? playerStageId,
    String? playerBackdropId,
    String? playerLyricsId,
    AppPlayerWideView? playerWideView,
    AppPlayerAppearance? playerAppearance,
    AppLyricHighlightMode? lyricHighlightMode,
    AppLyricHighlightColor? lyricHighlightPreset,
    int? lyricHighlightCustomColor,
    bool clearLyricHighlightCustomColor = false,
    AppLyricFontPreset? lyricFontPreset,
    bool? enableWordByWordLyric,
    bool? enableDesktopLyric,
    bool? enableDesktopLyricLock,
    String? lastSelectedOnlineAudioQualityName,
    bool clearLastSelectedOnlineAudioQuality = false,
    String? githubDownloadProxyId,
    bool clearGitHubDownloadProxyId = false,
    String? authToken,
    bool clearToken = false,
    String? refreshToken,
    int? tokenExpiresAt,
    bool clearRefreshToken = false,
    double? lyricPhotoBrightness,
    AppLyricAuxiliaryMode? lyricAuxiliaryMode,
    bool? enableReplayGain,
    bool? enableAutoMix,
    bool? enableSongMap,
    bool? mixWithOtherApps,
    bool? writeDownloadReplayGainTags,
    bool? enablePlaybackAudioCache,
    bool? enableCellularAudioCache,
    int? audioCacheLimitBytes,
  }) {
    return AppConfigState(
      lyricPhotoBrightness: lyricPhotoBrightness ?? this.lyricPhotoBrightness,
      lyricAuxiliaryMode: lyricAuxiliaryMode ?? this.lyricAuxiliaryMode,
      enableReplayGain: enableReplayGain ?? this.enableReplayGain,
      enableAutoMix: enableAutoMix ?? this.enableAutoMix,
      enableSongMap: enableSongMap ?? this.enableSongMap,
      mixWithOtherApps: mixWithOtherApps ?? this.mixWithOtherApps,
      writeDownloadReplayGainTags:
          writeDownloadReplayGainTags ?? this.writeDownloadReplayGainTags,
      enablePlaybackAudioCache:
          enablePlaybackAudioCache ?? this.enablePlaybackAudioCache,
      enableCellularAudioCache:
          enableCellularAudioCache ?? this.enableCellularAudioCache,
      audioCacheLimitBytes: audioCacheLimitBytes ?? this.audioCacheLimitBytes,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      uiStylePreference:
          uiStylePreference ??
          (uiStyle == null
              ? this.uiStylePreference
              : uiStyle == AppUiStyle.cupertino
              ? AppUiStylePreference.cupertino
              : AppUiStylePreference.material),
      uiStyle: uiStyle ?? this.uiStyle,
      themeMode: themeMode ?? this.themeMode,
      themeAccent: themeAccent ?? this.themeAccent,
      skinId: skinId ?? this.skinId,
      customSkinConfig: clearCustomSkinConfig
          ? null
          : customSkinConfig ?? this.customSkinConfig,
      enableSkinAnimation: enableSkinAnimation ?? this.enableSkinAnimation,
      showContentBackground:
          showContentBackground ?? this.showContentBackground,
      isMonochrome: isMonochrome ?? this.isMonochrome,
      localeCode: localeCode ?? this.localeCode,
      keepQueueOnListSongTap:
          keepQueueOnListSongTap ?? this.keepQueueOnListSongTap,
      playbackEnginePreference: clearPlaybackEnginePreference
          ? null
          : playbackEnginePreference ?? this.playbackEnginePreference,
      mpvEqualizer: mpvEqualizer ?? this.mpvEqualizer,
      wifiOnlineAudioQualityPreference:
          wifiOnlineAudioQualityPreference ??
          this.wifiOnlineAudioQualityPreference,
      cellularOnlineAudioQualityPreference:
          cellularOnlineAudioQualityPreference ??
          this.cellularOnlineAudioQualityPreference,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      githubDownloadProxyAutoUpdateEnabled:
          githubDownloadProxyAutoUpdateEnabled ??
          this.githubDownloadProxyAutoUpdateEnabled,
      playerStageId: playerStageId ?? this.playerStageId,
      playerBackdropId: playerBackdropId ?? this.playerBackdropId,
      playerLyricsId: playerLyricsId ?? this.playerLyricsId,
      playerWideView: playerWideView ?? this.playerWideView,
      playerAppearance: playerAppearance ?? this.playerAppearance,
      lyricHighlightMode: lyricHighlightMode ?? this.lyricHighlightMode,
      lyricHighlightPreset: lyricHighlightPreset ?? this.lyricHighlightPreset,
      lyricHighlightCustomColor: clearLyricHighlightCustomColor
          ? null
          : lyricHighlightCustomColor ?? this.lyricHighlightCustomColor,
      lyricFontPreset: lyricFontPreset ?? this.lyricFontPreset,
      enableWordByWordLyric:
          enableWordByWordLyric ?? this.enableWordByWordLyric,
      enableDesktopLyric: enableDesktopLyric ?? this.enableDesktopLyric,
      enableDesktopLyricLock:
          enableDesktopLyricLock ?? this.enableDesktopLyricLock,
      lastSelectedOnlineAudioQualityName: clearLastSelectedOnlineAudioQuality
          ? null
          : lastSelectedOnlineAudioQualityName ??
                this.lastSelectedOnlineAudioQualityName,
      githubDownloadProxyId: clearGitHubDownloadProxyId
          ? null
          : githubDownloadProxyId ?? this.githubDownloadProxyId,
      authToken: clearToken ? null : authToken ?? this.authToken,
      refreshToken: clearToken || clearRefreshToken
          ? null
          : refreshToken ?? this.refreshToken,
      tokenExpiresAt: clearToken || clearRefreshToken
          ? null
          : tokenExpiresAt ?? this.tokenExpiresAt,
    );
  }

  static final initial = AppConfigState(
    themeMode: AppThemeMode.system,
    themeAccent: AppThemeAccent.forest,
    skinId: 'classic',
    enableSkinAnimation: true,
    showContentBackground: false,
    isMonochrome: false,
    localeCode: 'zh',
    wifiOnlineAudioQualityPreference: AppOnlineAudioQuality.auto,
    cellularOnlineAudioQualityPreference: AppOnlineAudioQuality.mp3320,
    autoCheckUpdates: true,
    githubDownloadProxyAutoUpdateEnabled: true,
    playerStageId: AppPlayerStageRegistry.classicId,
    playerBackdropId: AppPlayerBackdropRegistry.coverGradientId,
    playerLyricsId: AppPlayerLyricsRegistry.legacyId,
    lyricHighlightMode: AppLyricHighlightMode.preset,
    lyricHighlightPreset: AppLyricHighlightColor.sky,
    lyricFontPreset: AppLyricFontPreset.medium,
    enableWordByWordLyric: true,
    enableDesktopLyric: false,
    enableDesktopLyricLock: false,
    apiBaseUrl: AppEnvironment.apiBaseUrl,
  );
}
