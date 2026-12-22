import '../../../../app/config/app_config_state.dart';
import '../../../../app/config/app_lyric_font_preset.dart';
import '../../../../app/config/app_lyric_highlight_color.dart';
import '../../../../app/config/app_lyric_highlight_mode.dart';
import '../../../../app/config/app_online_audio_quality.dart';
import '../../../../app/config/app_theme_accent.dart';
import '../../../../app/config/app_theme_mode.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../app/theme/skin/app_skin_registry.dart';
import '../../domain/settings_catalog.dart';

typedef SettingsItemSubtitleBuilder = String Function(AppConfigState config);

class SettingsItemPresentation {
  const SettingsItemPresentation({required this.subtitleBuilder});

  final SettingsItemSubtitleBuilder subtitleBuilder;
}

final Map<String, SettingsItemPresentation> settingsItemPresentations =
    <String, SettingsItemPresentation>{
      SettingsItemIds.uiStyle: SettingsItemPresentation(
        subtitleBuilder: (config) => AppI18n.t(
          config,
          'settings.ui_style.${config.uiStylePreference.name}.desc',
        ),
      ),
      SettingsItemIds.themeMode: SettingsItemPresentation(
        subtitleBuilder: (config) => _themeModeLabel(config.themeMode, config),
      ),
      SettingsItemIds.themeAccent: SettingsItemPresentation(
        subtitleBuilder: (config) {
          final skin = AppSkinRegistry.withCustom(
            config.themeAccent,
            config.customSkinConfig,
          ).resolve(config.skinId);
          if (!skin.metadata.allowsManualAccent) {
            return AppI18n.t(config, 'settings.theme_accent.follows_skin');
          }
          return AppI18n.format(
            config,
            'settings.theme_accent.current',
            <String, String>{
              'value': settingsThemeAccentLabel(config.themeAccent, config),
            },
          );
        },
      ),
      SettingsItemIds.skin: SettingsItemPresentation(
        subtitleBuilder: (config) => AppI18n.t(
          config,
          AppSkinRegistry.withCustom(
            config.themeAccent,
            config.customSkinConfig,
          ).resolve(config.skinId).metadata.descriptionKey,
        ),
      ),
      SettingsItemIds.skinAnimation: SettingsItemPresentation(
        subtitleBuilder: (config) {
          final skin = AppSkinRegistry.withCustom(
            config.themeAccent,
            config.customSkinConfig,
          ).resolve(config.skinId);
          final supportsAnimation =
              skin.light.background.animation.supportsAnimation ||
              skin.dark.background.animation.supportsAnimation;
          return AppI18n.t(
            config,
            supportsAnimation
                ? 'settings.skin.animation.desc'
                : 'settings.skin.animation.static',
          );
        },
      ),
      SettingsItemIds.contentBackground: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.skin.content_background.desc'),
      ),
      SettingsItemIds.monochrome: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.monochrome.desc'),
      ),
      SettingsItemIds.writeDownloadReplayGainTags: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.download.replay_gain_tags.desc'),
      ),
      SettingsItemIds.replayGain: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.replay_gain.desc'),
      ),
      SettingsItemIds.autoMix: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.auto_mix.desc'),
      ),
      SettingsItemIds.songMap: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.song_map.desc'),
      ),
      SettingsItemIds.mixWithOtherApps: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.mix_with_other_apps.desc'),
      ),
      SettingsItemIds.wifiOnlineAudioQuality: SettingsItemPresentation(
        subtitleBuilder: (config) => settingsOnlineAudioQualityDescription(
          config.wifiOnlineAudioQualityPreference,
          config,
        ),
      ),
      SettingsItemIds.cellularOnlineAudioQuality: SettingsItemPresentation(
        subtitleBuilder: (config) => settingsOnlineAudioQualityDescription(
          config.cellularOnlineAudioQualityPreference,
          config,
        ),
      ),
      SettingsItemIds.lyricHighlightColor: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.lyric_highlight_color.desc'),
      ),
      SettingsItemIds.lyricFontPreset: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.lyric_font_preset.desc'),
      ),
      SettingsItemIds.wordByWordLyric: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.enable_word_by_word_lyric.desc'),
      ),
      SettingsItemIds.desktopLyric: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.desktop_lyric.desc'),
      ),
      SettingsItemIds.desktopLyricLock: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.desktop_lyric_lock.desc'),
      ),
      SettingsItemIds.language: SettingsItemPresentation(
        subtitleBuilder: (config) => _languageLabel(config.localeCode, config),
      ),
      SettingsItemIds.autoCheckUpdates: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.auto_check_updates.desc'),
      ),
      SettingsItemIds.githubDownloadAcceleration: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.github_download_acceleration.desc'),
      ),
      SettingsItemIds.about: SettingsItemPresentation(
        subtitleBuilder: (config) => AppI18n.t(config, 'settings.about.desc'),
      ),
      SettingsItemIds.accountProfile: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.account.profile.desc'),
      ),
      SettingsItemIds.accountPassword: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.account.password.desc'),
      ),
      SettingsItemIds.resetRecommendationIdentity: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.recommendation_identity.reset.desc'),
      ),
      SettingsItemIds.accountLogin: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.account.login.desc'),
      ),
      SettingsItemIds.deviceManagement: SettingsItemPresentation(
        subtitleBuilder: (config) =>
            AppI18n.t(config, 'settings.device_management.desc'),
      ),
      SettingsItemIds.accountLogout: SettingsItemPresentation(
        subtitleBuilder: (config) => AppI18n.t(config, 'settings.logout.desc'),
      ),
    };

String settingsItemSubtitle(String itemId, AppConfigState config) {
  final presentation = settingsItemPresentations[itemId];
  if (presentation == null) {
    return '';
  }
  return presentation.subtitleBuilder(config);
}

AppSkinIconRole settingsSectionIconRole(String sectionId) {
  return switch (sectionId) {
    SettingsSectionIds.appearance => AppSkinIconRole.settingsAppearance,
    SettingsSectionIds.playback => AppSkinIconRole.settingsPlayback,
    SettingsSectionIds.lyrics => AppSkinIconRole.settingsLyrics,
    SettingsSectionIds.general => AppSkinIconRole.settingsGeneral,
    SettingsSectionIds.account => AppSkinIconRole.settingsAccount,
    _ => AppSkinIconRole.settingsGeneral,
  };
}

AppSkinIconRole settingsItemIconRole(String itemId) {
  return switch (itemId) {
    SettingsItemIds.themeMode => AppSkinIconRole.settingsThemeMode,
    SettingsItemIds.themeAccent => AppSkinIconRole.settingsThemeAccent,
    SettingsItemIds.skin => AppSkinIconRole.settingsSkin,
    SettingsItemIds.skinAnimation => AppSkinIconRole.settingsSkinAnimation,
    SettingsItemIds.contentBackground => AppSkinIconRole.settingsSkin,
    SettingsItemIds.monochrome => AppSkinIconRole.settingsMonochrome,
    SettingsItemIds.replayGain ||
    SettingsItemIds.autoMix ||
    SettingsItemIds.mixWithOtherApps ||
    SettingsItemIds.playbackEngine ||
    SettingsItemIds.wifiOnlineAudioQuality ||
    SettingsItemIds.cellularOnlineAudioQuality =>
      AppSkinIconRole.settingsAudioQuality,
    SettingsItemIds.lyricHighlightColor =>
      AppSkinIconRole.settingsLyricHighlight,
    SettingsItemIds.lyricFontPreset => AppSkinIconRole.settingsLyricFont,
    SettingsItemIds.wordByWordLyric => AppSkinIconRole.settingsWordByWord,
    SettingsItemIds.desktopLyric => AppSkinIconRole.settingsDesktopLyric,
    SettingsItemIds.desktopLyricLock =>
      AppSkinIconRole.settingsDesktopLyricLock,
    SettingsItemIds.language => AppSkinIconRole.settingsLanguage,
    SettingsItemIds.autoCheckUpdates => AppSkinIconRole.settingsAutoUpdate,
    SettingsItemIds.githubDownloadAcceleration =>
      AppSkinIconRole.settingsAutoUpdate,
    SettingsItemIds.about => AppSkinIconRole.settingsAbout,
    SettingsItemIds.accountProfile => AppSkinIconRole.settingsAccountProfile,
    SettingsItemIds.accountLogin => AppSkinIconRole.settingsLogin,
    SettingsItemIds.accountPassword => AppSkinIconRole.settingsPassword,
    SettingsItemIds.resetRecommendationIdentity =>
      AppSkinIconRole.settingsGeneral,
    SettingsItemIds.deviceManagement => AppSkinIconRole.settingsDevices,
    SettingsItemIds.accountLogout => AppSkinIconRole.settingsLogout,
    _ => AppSkinIconRole.settingsGeneral,
  };
}

String settingsThemeAccentLabel(AppThemeAccent accent, AppConfigState config) {
  return AppI18n.t(config, 'settings.theme_accent.option.${accent.value}');
}

String settingsOnlineAudioQualityLabel(
  AppOnlineAudioQuality quality,
  AppConfigState config,
) {
  return AppI18n.t(config, 'settings.audio_quality.option.${quality.value}');
}

String settingsOnlineAudioQualityDescription(
  AppOnlineAudioQuality quality,
  AppConfigState config,
) {
  if (!quality.isAuto) {
    return AppI18n.t(config, 'settings.audio_quality.tip.${quality.value}');
  }
  final fallback = AppOnlineAudioQuality.autoFallbackOrder
      .map((item) => settingsOnlineAudioQualityLabel(item, config))
      .join(' > ');
  final lastSelected = config.lastSelectedOnlineAudioQualityName?.trim() ?? '';
  if (lastSelected.isEmpty) {
    return AppI18n.format(
      config,
      'settings.audio_quality.auto_priority',
      <String, String>{'fallback': fallback},
    );
  }
  return AppI18n.format(
    config,
    'settings.audio_quality.auto_last_selected',
    <String, String>{'selected': lastSelected, 'fallback': fallback},
  );
}

String settingsLyricHighlightSummary(AppConfigState config) =>
    switch (config.lyricHighlightMode) {
      AppLyricHighlightMode.auto => AppI18n.t(config, 'settings.choice.auto'),
      AppLyricHighlightMode.custom => AppI18n.t(
        config,
        'settings.choice.custom',
      ),
      AppLyricHighlightMode.preset => settingsLyricHighlightColorLabel(
        config.lyricHighlightPreset,
        config,
      ),
    };

String settingsLyricHighlightColorLabel(
  AppLyricHighlightColor color,
  AppConfigState config,
) {
  return AppI18n.t(
    config,
    'settings.lyric_highlight_color.option.${color.value}',
  );
}

String settingsLyricFontPresetLabel(
  AppLyricFontPreset preset,
  AppConfigState config,
) {
  return AppI18n.t(config, 'settings.lyric_font_preset.option.${preset.value}');
}

String _themeModeLabel(AppThemeMode mode, AppConfigState config) {
  return switch (mode) {
    AppThemeMode.system => AppI18n.t(config, 'my.theme.system'),
    AppThemeMode.light => AppI18n.t(config, 'my.theme.light'),
    AppThemeMode.dark => AppI18n.t(config, 'my.theme.dark'),
  };
}

String _languageLabel(String localeCode, AppConfigState config) {
  return switch (localeCode) {
    'system' => AppI18n.t(config, 'settings.lang.system'),
    'en' => AppI18n.t(config, 'settings.lang.en'),
    _ => AppI18n.t(config, 'settings.lang.zh_cn'),
  };
}
