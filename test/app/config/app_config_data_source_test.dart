import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/config/app_config_data_source.dart';
import 'package:he_music_flutter/app/config/app_player_appearance.dart';
import 'package:he_music_flutter/app/config/app_custom_skin_config.dart';
import 'package:he_music_flutter/app/config/app_lyric_font_preset.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_color.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_mode.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_player_wide_view.dart';
import 'package:he_music_flutter/app/config/app_online_audio_quality.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/config/app_theme_mode.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_registry.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('mixing with other apps defaults off and persists changes', () async {
    const source = AppConfigDataSource();
    final initial = await source.load();
    expect(initial.mixWithOtherApps, isFalse);

    await source.save(initial.copyWith(mixWithOtherApps: true));
    final enabled = await source.load();
    expect(enabled.mixWithOtherApps, isTrue);

    await source.save(enabled.copyWith(mixWithOtherApps: false));
    expect((await source.load()).mixWithOtherApps, isFalse);
  });

  test(
    'MPV equalizer gains persist when switched off or using native audio',
    () async {
      const source = AppConfigDataSource();
      final initial = await source.load();
      expect(initial.mpvEqualizer, MpvEqualizerSettings.off);
      final custom = initial.mpvEqualizer.withEnabled(true).withGain(1, 7);
      await source.saveMpvEqualizer(custom);
      expect((await source.load()).mpvEqualizer, custom);

      await source.save(
        initial.copyWith(
          playbackEnginePreference: AppPlaybackEngine.native,
          mpvEqualizer: custom.withEnabled(false),
        ),
      );
      final restored = await source.load();
      expect(restored.mpvEqualizer.enabled, isFalse);
      expect(restored.mpvEqualizer.gains, custom.gains);
    },
  );

  test('malformed saved equalizer data falls back to bypass', () async {
    SharedPreferences.setMockInitialValues({
      'app_config.mpv_equalizer': '{"enabled":true,"gains":[9]}',
    });
    expect(
      (await const AppConfigDataSource().load()).mpvEqualizer,
      MpvEqualizerSettings.off,
    );
  });

  test('only an explicit playback engine choice is persisted', () async {
    const source = AppConfigDataSource();
    final initial = await source.load();
    expect(initial.playbackEnginePreference, isNull);
    await source.save(initial);
    expect((await source.load()).playbackEnginePreference, isNull);

    for (final engine in AppPlaybackEngine.values) {
      await source.save(initial.copyWith(playbackEnginePreference: engine));
      expect((await source.load()).playbackEnginePreference, engine);
    }
  });

  test('saving only the playback engine preserves other preferences', () async {
    const source = AppConfigDataSource();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_config.locale_code', 'en');
    await source.savePlaybackEnginePreference(AppPlaybackEngine.mpv);
    await prefs.reload();

    expect(
      (await source.load()).playbackEnginePreference,
      AppPlaybackEngine.mpv,
    );
    expect(prefs.getString('app_config.locale_code'), 'en');
  });

  test('unknown stored playback engine uses the platform default', () async {
    SharedPreferences.setMockInitialValues({
      'app_config.playback_engine': 'unknown',
    });
    final config = await const AppConfigDataSource().load();
    expect(config.playbackEnginePreference, isNull);
    expect(config.playbackEngine, AppConfigState.initial.playbackEngine);
  });

  test(
    'list song playback defaults to the list and persists the choice',
    () async {
      const source = AppConfigDataSource();
      final initial = await source.load();
      expect(initial.keepQueueOnListSongTap, isFalse);
      await source.save(initial.copyWith(keepQueueOnListSongTap: true));
      final updated = await source.load();
      expect(updated.keepQueueOnListSongTap, isTrue);
      await source.save(updated.copyWith(keepQueueOnListSongTap: false));
      expect((await source.load()).keepQueueOnListSongTap, isFalse);
    },
  );

  test(
    'download ReplayGain tag writing is opt-in and independent of playback',
    () async {
      const source = AppConfigDataSource();
      final initial = await source.load();
      expect(initial.writeDownloadReplayGainTags, isFalse);
      await source.save(initial.copyWith(enableReplayGain: true));
      expect((await source.load()).writeDownloadReplayGainTags, isFalse);
      await source.save(initial.copyWith(writeDownloadReplayGainTags: true));
      final loaded = await source.load();
      expect(loaded.writeDownloadReplayGainTags, isTrue);
      expect(loaded.enableReplayGain, isFalse);
    },
  );

  test('ReplayGain defaults off and persists changes', () async {
    const source = AppConfigDataSource();
    final initial = await source.load();
    expect(initial.enableReplayGain, isFalse);
    await source.save(initial.copyWith(enableReplayGain: true));
    final enabled = await source.load();
    expect(enabled.enableReplayGain, isTrue);
    await source.save(enabled.copyWith(enableReplayGain: false));
    expect((await source.load()).enableReplayGain, isFalse);
  });

  test('AutoMix defaults off and persists changes', () async {
    const source = AppConfigDataSource();
    final initial = await source.load();
    expect(initial.enableAutoMix, isFalse);
    await source.save(initial.copyWith(enableAutoMix: true));
    final enabled = await source.load();
    expect(enabled.enableAutoMix, isTrue);
    await source.save(enabled.copyWith(enableAutoMix: false));
    expect((await source.load()).enableAutoMix, isFalse);
  });

  test('Song Map defaults off and persists changes', () async {
    const source = AppConfigDataSource();
    final initial = await source.load();
    expect(initial.enableSongMap, isFalse);
    await source.save(initial.copyWith(enableSongMap: true));
    final enabled = await source.load();
    expect(enabled.enableSongMap, isTrue);
    await source.save(enabled.copyWith(enableSongMap: false));
    expect((await source.load()).enableSongMap, isFalse);
  });

  test(
    'player colors persist independently and restore one automatic channel',
    () async {
      const source = AppConfigDataSource();
      final custom = const AppPlayerAppearance(
        mood: AppPlayerColorMood.dark,
        backgroundColor: 0xffab7149,
        accentColor: 0xffedc968,
        animateCover: false,
      );
      await source.save(
        AppConfigState.initial.copyWith(playerAppearance: custom),
      );
      final loaded = await source.load();
      expect(loaded.playerAppearance, custom);
      await source.save(
        loaded.copyWith(
          playerAppearance: custom.copyWith(autoBackground: true),
        ),
      );
      final restored = (await source.load()).playerAppearance;
      expect(restored.backgroundColor, isNull);
      expect(restored.accentColor, custom.accentColor);
      expect(restored.animateCover, isFalse);
      expect(restored.mood, AppPlayerColorMood.dark);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('app_config.player_appearance', '{broken');
      expect(
        (await source.load()).playerAppearance,
        const AppPlayerAppearance(),
      );
    },
  );
  test('Apple blue persists independently of interface style', () async {
    const source = AppConfigDataSource();
    await source.save(
      AppConfigState.initial.copyWith(
        uiStyle: AppUiStyle.cupertino,
        themeAccent: AppThemeAccent.appleBlue,
      ),
    );
    final loaded = await source.load();
    expect(loaded.themeAccent, AppThemeAccent.appleBlue);
    await source.save(loaded.copyWith(uiStyle: AppUiStyle.material));
    expect((await source.load()).themeAccent, AppThemeAccent.appleBlue);
    expect(AppThemeAccent.fromValue('unknown'), AppThemeAccent.forest);
  });
  test(
    'UI style round trips and unknown values fall back to Material',
    () async {
      const source = AppConfigDataSource();
      expect((await source.load()).uiStyle, AppUiStyle.material);
      for (final style in AppUiStyle.values) {
        await source.save(AppConfigState.initial.copyWith(uiStyle: style));
        expect((await source.load()).uiStyle, style);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('app_config.ui_style', 'future-style');
      await prefs.remove('app_config.ui_style_preference');
      expect((await source.load()).uiStyle, AppUiStyle.material);
    },
  );

  test('retired glass preferences do not select a UI style', () async {
    SharedPreferences.setMockInitialValues({'app_config.glass_mode': 'high'});
    const source = AppConfigDataSource();
    final loaded = await source.load();
    expect(loaded.uiStyle, AppUiStyle.material);
    await source.save(loaded.copyWith(uiStyle: AppUiStyle.cupertino));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('app_config.glass_mode'), isFalse);
    expect((await source.load()).uiStyle, AppUiStyle.cupertino);
  });

  test(
    'wide player view round trips independently of stage and lyrics',
    () async {
      const source = AppConfigDataSource();
      expect((await source.load()).playerWideView, AppPlayerWideView.split);
      for (final view in AppPlayerWideView.values) {
        await source.save(
          AppConfigState.initial.copyWith(
            playerWideView: view,
            playerStageId: AppPlayerStageRegistry.cassetteId,
            playerLyricsId: AppPlayerLyricsRegistry.cinemaId,
          ),
        );
        final loaded = await source.load();
        expect(loaded.playerWideView, view);
        expect(loaded.playerStageId, AppPlayerStageRegistry.cassetteId);
        expect(loaded.playerLyricsId, AppPlayerLyricsRegistry.cinemaId);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('app_config.player_wide_view', 'future-view');
      expect((await source.load()).playerWideView, AppPlayerWideView.split);
    },
  );

  test('load should return saved config values', () async {
    const dataSource = AppConfigDataSource();
    await dataSource.save(
      AppConfigState.initial.copyWith(
        themeMode: AppThemeMode.dark,
        themeAccent: AppThemeAccent.ocean,
        skinId: AppSkinRegistry.citySoundCreatorId,
        enableSkinAnimation: false,
        showContentBackground: true,
        isMonochrome: true,
        localeCode: 'en',
        wifiOnlineAudioQualityPreference: AppOnlineAudioQuality.flac,
        cellularOnlineAudioQualityPreference: AppOnlineAudioQuality.mp3192,
        lastSelectedOnlineAudioQualityName: 'sq',
        autoCheckUpdates: true,
        githubDownloadProxyAutoUpdateEnabled: false,
        githubDownloadProxyId: 'proxy-1',
        playerLyricsId: AppPlayerLyricsRegistry.partitaId,
        lyricHighlightMode: AppLyricHighlightMode.custom,
        lyricHighlightPreset: AppLyricHighlightColor.sky,
        lyricHighlightCustomColor: 0xFF123456,
        lyricFontPreset: AppLyricFontPreset.large,
        enableWordByWordLyric: true,
      ),
    );

    final state = await dataSource.load();

    expect(state.themeMode, AppThemeMode.dark);
    expect(state.themeAccent, AppThemeAccent.ocean);
    expect(state.skinId, AppSkinRegistry.citySoundCreatorId);
    expect(state.enableSkinAnimation, isFalse);
    expect(state.showContentBackground, isTrue);
    expect(state.isMonochrome, isTrue);
    expect(state.localeCode, 'en');
    expect(state.wifiOnlineAudioQualityPreference, AppOnlineAudioQuality.flac);
    expect(
      state.cellularOnlineAudioQualityPreference,
      AppOnlineAudioQuality.mp3192,
    );
    expect(state.lastSelectedOnlineAudioQualityName, 'sq');
    expect(state.autoCheckUpdates, isTrue);
    expect(state.githubDownloadProxyAutoUpdateEnabled, isFalse);
    expect(state.githubDownloadProxyId, 'proxy-1');
    expect(state.playerLyricsId, AppPlayerLyricsRegistry.partitaId);
    expect(state.lyricHighlightMode, AppLyricHighlightMode.custom);
    expect(state.lyricHighlightPreset, AppLyricHighlightColor.sky);
    expect(state.lyricHighlightCustomColor, 0xFF123456);
    expect(state.lyricFontPreset, AppLyricFontPreset.large);
    expect(state.enableWordByWordLyric, isTrue);
  });

  test(
    'Claddagh selection round trips while preserving existing lyric ids',
    () async {
      const source = AppConfigDataSource();
      for (final id in AppPlayerLyricsRegistry.builtInIds) {
        await source.save(AppConfigState.initial.copyWith(playerLyricsId: id));
        expect((await source.load()).playerLyricsId, id);
      }
    },
  );

  for (final removedId in ['tide_lyrics', 'refraction_lyrics']) {
    test('load migrates and persists $removedId to cinema', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_config.player_lyrics_id': removedId,
        'app_config.player_stage_id': AppPlayerStageRegistry.vinylId,
        'app_config.player_backdrop_id': AppPlayerBackdropRegistry.fluidId,
      });
      const source = AppConfigDataSource();

      final state = await source.load();
      final prefs = await SharedPreferences.getInstance();

      expect(state.playerLyricsId, AppPlayerLyricsRegistry.cinemaId);
      expect(state.playerStageId, AppPlayerStageRegistry.vinylId);
      expect(state.playerBackdropId, AppPlayerBackdropRegistry.fluidId);
      expect(
        prefs.getString('app_config.player_lyrics_id'),
        AppPlayerLyricsRegistry.cinemaId,
      );
      expect(
        (await source.load()).playerLyricsId,
        AppPlayerLyricsRegistry.cinemaId,
      );
    });
  }

  test('load should keep system locale preference', () async {
    const dataSource = AppConfigDataSource();
    await dataSource.save(
      AppConfigState.initial.copyWith(localeCode: 'system'),
    );

    final state = await dataSource.load();

    expect(state.localeCode, 'system');
  });

  test(
    'load should read legacy lyric highlight color as preset mode',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_config.lyric_highlight_color': 'amber',
      });
      const dataSource = AppConfigDataSource();

      final state = await dataSource.load();

      expect(state.lyricHighlightMode, AppLyricHighlightMode.preset);
      expect(state.lyricHighlightPreset, AppLyricHighlightColor.amber);
      expect(state.lyricHighlightCustomColor, isNull);
    },
  );

  test('load should enable default toggles by default', () async {
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();

    expect(state.autoCheckUpdates, isTrue);
    expect(state.githubDownloadProxyAutoUpdateEnabled, isTrue);
    expect(state.githubDownloadProxyId, isNull);
    expect(state.lyricHighlightMode, AppConfigState.initial.lyricHighlightMode);
    expect(
      state.lyricHighlightPreset,
      AppConfigState.initial.lyricHighlightPreset,
    );
    expect(state.lyricFontPreset, AppConfigState.initial.lyricFontPreset);
    expect(state.playerStageId, AppPlayerStageRegistry.classicId);
    expect(state.enableWordByWordLyric, isTrue);
    expect(state.skinId, AppSkinRegistry.classicId);
    expect(state.enableSkinAnimation, isTrue);
    expect(state.showContentBackground, isFalse);
  });

  test('load should normalize and persist an unknown skin id', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app_config.skin_id': 'removed_skin',
      'app_config.theme_accent': AppThemeAccent.rose.value,
    });
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();
    final prefs = await SharedPreferences.getInstance();

    expect(state.skinId, AppSkinRegistry.classicId);
    expect(state.themeAccent, AppThemeAccent.rose);
    expect(prefs.getString('app_config.skin_id'), AppSkinRegistry.classicId);
  });

  test('skin round trip preserves the manual theme accent', () async {
    const dataSource = AppConfigDataSource();
    await dataSource.save(
      AppConfigState.initial.copyWith(
        skinId: AppSkinRegistry.citySoundCreatorId,
        themeAccent: AppThemeAccent.amber,
      ),
    );

    final immersive = await dataSource.load();
    await dataSource.save(
      immersive.copyWith(skinId: AppSkinRegistry.classicId),
    );
    final classic = await dataSource.load();

    expect(classic.skinId, AppSkinRegistry.classicId);
    expect(classic.themeAccent, AppThemeAccent.amber);
  });

  for (final skinId in AppSkinRegistry.builtInIds) {
    test('load preserves the $skinId skin id', () async {
      const dataSource = AppConfigDataSource();
      await dataSource.save(AppConfigState.initial.copyWith(skinId: skinId));

      final state = await dataSource.load();

      expect(state.skinId, skinId);
    });
  }

  test(
    'custom skin config and id round trip without changing accent',
    () async {
      const dataSource = AppConfigDataSource();
      final custom = _customConfig();
      await dataSource.save(
        AppConfigState.initial.copyWith(
          skinId: AppSkinRegistry.customImageId,
          customSkinConfig: custom,
          themeAccent: AppThemeAccent.amber,
        ),
      );

      final state = await dataSource.load();

      expect(state.skinId, AppSkinRegistry.customImageId);
      expect(state.customSkinConfig, custom);
      expect(state.themeAccent, AppThemeAccent.amber);
    },
  );

  test(
    'damaged custom config is cleared without replacing a built-in skin',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_config.skin_id': AppSkinRegistry.citySoundCreatorId,
        'app_config.custom_skin': '{invalid',
      });
      const dataSource = AppConfigDataSource();

      final state = await dataSource.load();
      final prefs = await SharedPreferences.getInstance();

      expect(state.skinId, AppSkinRegistry.citySoundCreatorId);
      expect(state.customSkinConfig, isNull);
      expect(prefs.containsKey('app_config.custom_skin'), isFalse);
    },
  );

  test('legacy player background does not migrate to a player stage', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app_config.player_background_style': 'artist_photo',
    });
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();
    final prefs = await SharedPreferences.getInstance();

    expect(state.playerStageId, AppPlayerStageRegistry.classicId);
    expect(
      prefs.getString('app_config.player_stage_id'),
      AppPlayerStageRegistry.classicId,
    );
    expect(
      prefs.getString('app_config.player_background_style'),
      'artist_photo',
    );
  });

  test('legacy player style id migrates to three-axis ids', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app_config.player_style_id': 'fluid',
    });
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();
    final prefs = await SharedPreferences.getInstance();

    expect(state.playerStageId, AppPlayerStageRegistry.classicId);
    expect(state.playerBackdropId, AppPlayerBackdropRegistry.fluidId);
    expect(state.playerLyricsId, AppPlayerLyricsRegistry.legacyId);
    expect(prefs.containsKey('app_config.player_style_id'), isFalse);
    expect(
      prefs.getString('app_config.player_stage_id'),
      AppPlayerStageRegistry.classicId,
    );
    expect(
      prefs.getString('app_config.player_backdrop_id'),
      AppPlayerBackdropRegistry.fluidId,
    );
    expect(
      prefs.getString('app_config.player_lyrics_id'),
      AppPlayerLyricsRegistry.legacyId,
    );
  });

  test('load normalizes and persists an unknown player stage id', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app_config.player_stage_id': 'removed_style',
    });
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();
    final prefs = await SharedPreferences.getInstance();

    expect(state.playerStageId, AppPlayerStageRegistry.classicId);
    expect(
      prefs.getString('app_config.player_stage_id'),
      AppPlayerStageRegistry.classicId,
    );
  });

  test(
    'settings saved from a stale snapshot cannot overwrite rotated tokens',
    () async {
      SharedPreferences.setMockInitialValues({
        'app_config.auth_token': 'expired-token',
        'app_config.refresh_token': 'old-refresh-token',
        'app_config.token_expires_at': 1,
      });
      const dataSource = AppConfigDataSource();
      final stale = await dataSource.load();
      expect(stale.authToken, 'expired-token');
      expect(stale.refreshToken, 'old-refresh-token');
      expect(stale.tokenExpiresAt, 1);

      await dataSource.saveTokens('fresh-token', 'fresh-refresh-token', 123);
      await dataSource.save(stale.copyWith(themeMode: AppThemeMode.dark));
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final state = await dataSource.load();

      expect(state.themeMode, AppThemeMode.dark);
      expect(state.authToken, 'fresh-token');
      expect(state.refreshToken, 'fresh-refresh-token');
      expect(state.tokenExpiresAt, 123);
      expect(prefs.containsKey('app_config.auth_token'), isFalse);
      expect(prefs.containsKey('app_config.refresh_token'), isFalse);
      expect(prefs.containsKey('app_config.token_expires_at'), isFalse);
    },
  );

  test('queued logout wins over refresh from another data source', () async {
    final playerSource = AppConfigDataSource();
    final uiSource = AppConfigDataSource();
    await Future.wait([
      playerSource.saveTokens('fresh-token', 'fresh-refresh-token', 123),
      uiSource.saveTokens(null, null, null),
    ]);
    final prefs = await SharedPreferences.getInstance();
    // Even if legacy keys reappear, never restore them after explicit logout.
    await prefs.setString('app_config.auth_token', 'old-token');
    await prefs.setString('app_config.refresh_token', 'old-refresh-token');
    await prefs.reload();

    final state = await uiSource.load();
    expect(state.authToken, isNull);
    expect(state.refreshToken, isNull);
    expect(state.tokenExpiresAt, isNull);
  });

  test('new installs use separate Wi-Fi and cellular defaults', () async {
    final state = await const AppConfigDataSource().load();

    expect(state.wifiOnlineAudioQualityPreference, AppOnlineAudioQuality.auto);
    expect(
      state.cellularOnlineAudioQualityPreference,
      AppOnlineAudioQuality.mp3320,
    );
  });

  test('legacy audio quality migrates to both network preferences', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'app_config.online_audio_quality_preference': 'flac',
    });
    const dataSource = AppConfigDataSource();

    final state = await dataSource.load();
    final prefs = await SharedPreferences.getInstance();

    expect(state.wifiOnlineAudioQualityPreference, AppOnlineAudioQuality.flac);
    expect(
      state.cellularOnlineAudioQualityPreference,
      AppOnlineAudioQuality.flac,
    );
    expect(
      prefs.getString('app_config.wifi_online_audio_quality_preference'),
      'flac',
    );
    expect(
      prefs.getString('app_config.cellular_online_audio_quality_preference'),
      'flac',
    );
    expect(
      prefs.containsKey('app_config.online_audio_quality_preference'),
      isFalse,
    );
  });
}

AppCustomSkinConfig _customConfig() {
  return AppCustomSkinConfig(
    revision: 'revision_1',
    lightAssetPath: 'skins/custom_image/revision_1/wallpaper_light.jpg',
    darkAssetPath: 'skins/custom_image/revision_1/wallpaper_dark.jpg',
    candidateColors: const <int>[0xFF123456, 0xFF654321],
    seedColor: 0xFF123456,
    focalX: 0,
    focalY: 0,
    sourceWidth: 1200,
    sourceHeight: 1600,
  );
}
