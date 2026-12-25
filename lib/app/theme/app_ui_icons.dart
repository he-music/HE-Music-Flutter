import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'skin/app_skin_models.dart';

IconData cupertinoIconForSettingsItem(
  IconData materialIcon,
  AppSkinIconRole role,
) {
  return switch (role) {
    AppSkinIconRole.settingsThemeMode => CupertinoIcons.circle_lefthalf_fill,
    AppSkinIconRole.settingsThemeAccent => CupertinoIcons.paintbrush,
    AppSkinIconRole.settingsSkinAnimation => CupertinoIcons.sparkles,
    AppSkinIconRole.settingsMonochrome => CupertinoIcons.circle_righthalf_fill,
    AppSkinIconRole.settingsLyricHighlight => CupertinoIcons.pencil,
    AppSkinIconRole.settingsLyricFont => CupertinoIcons.textformat,
    AppSkinIconRole.settingsWordByWord => CupertinoIcons.text_cursor,
    AppSkinIconRole.settingsDesktopLyric => CupertinoIcons.desktopcomputer,
    AppSkinIconRole.settingsDesktopLyricLock ||
    AppSkinIconRole.settingsPassword => CupertinoIcons.lock,
    AppSkinIconRole.settingsLanguage => CupertinoIcons.globe,
    AppSkinIconRole.settingsAutoUpdate => CupertinoIcons.arrow_clockwise,
    AppSkinIconRole.settingsAbout => CupertinoIcons.info_circle,
    AppSkinIconRole.settingsAccountProfile => CupertinoIcons.person_crop_circle,
    AppSkinIconRole.settingsLogin => CupertinoIcons.square_arrow_right,
    AppSkinIconRole.settingsDevices => CupertinoIcons.device_phone_portrait,
    AppSkinIconRole.settingsLogout => CupertinoIcons.square_arrow_left,
    _ => _cupertinoIconForSettingsMaterialIcon(materialIcon),
  };
}

IconData _cupertinoIconForSettingsMaterialIcon(IconData icon) {
  return switch (icon) {
    Icons.design_services_outlined ||
    Icons.color_lens_outlined ||
    Icons.palette_outlined => CupertinoIcons.paintbrush,
    Icons.wallpaper_rounded => CupertinoIcons.photo,
    Icons.animation_rounded => CupertinoIcons.sparkles,
    Icons.layers_outlined => CupertinoIcons.square_stack_3d_up,
    Icons.contrast_rounded => CupertinoIcons.circle_righthalf_fill,
    Icons.queue_music_rounded => CupertinoIcons.music_note_list,
    Icons.high_quality_rounded => CupertinoIcons.waveform,
    Icons.equalizer_rounded => CupertinoIcons.equal,
    Icons.multitrack_audio_rounded => CupertinoIcons.tuningfork,
    Icons.network_cell_rounded => CupertinoIcons.antenna_radiowaves_left_right,
    Icons.library_music_rounded => CupertinoIcons.music_note_2,
    Icons.settings_input_component_rounded => CupertinoIcons.gear,
    Icons.terrain_rounded => CupertinoIcons.map,
    Icons.cached_rounded => CupertinoIcons.archivebox,
    Icons.cached => CupertinoIcons.arrow_clockwise,
    Icons.storage_rounded => CupertinoIcons.folder,
    Icons.delete_outline_rounded => CupertinoIcons.trash,
    Icons.brightness_1_outlined => CupertinoIcons.circle_fill,
    Icons.format_size_rounded => CupertinoIcons.textformat,
    Icons.text_fields_rounded => CupertinoIcons.text_cursor,
    Icons.restore_rounded => CupertinoIcons.arrow_clockwise,
    Icons.lyrics_outlined => CupertinoIcons.text_alignleft,
    Icons.lock_outline => CupertinoIcons.lock,
    Icons.language_rounded => CupertinoIcons.globe,
    Icons.system_update_alt_rounded => CupertinoIcons.arrow_clockwise,
    Icons.download_rounded => CupertinoIcons.arrow_down_to_line,
    Icons.speed_rounded => CupertinoIcons.speedometer,
    Icons.info_outline_rounded => CupertinoIcons.info_circle,
    Icons.badge_outlined => CupertinoIcons.person_crop_circle,
    Icons.login_rounded => CupertinoIcons.square_arrow_right,
    Icons.password_rounded => CupertinoIcons.lock,
    Icons.refresh_rounded => CupertinoIcons.arrow_clockwise,
    Icons.devices_outlined => CupertinoIcons.device_phone_portrait,
    Icons.logout_rounded => CupertinoIcons.square_arrow_left,
    _ => CupertinoIcons.gear,
  };
}

/// SDK icon equivalents for the classic skin; authored skin artwork wins.
IconData cupertinoIconForRole(AppSkinIconRole role) => switch (role) {
  AppSkinIconRole.navigationHome => CupertinoIcons.house,
  AppSkinIconRole.navigationHomeSelected => CupertinoIcons.house_fill,
  AppSkinIconRole.navigationLibrary => CupertinoIcons.music_albums,
  AppSkinIconRole.navigationLibrarySelected => CupertinoIcons.music_albums_fill,
  AppSkinIconRole.navigationMy => CupertinoIcons.person_crop_circle,
  AppSkinIconRole.navigationMySelected =>
    CupertinoIcons.person_crop_circle_fill,
  AppSkinIconRole.homeRanking => CupertinoIcons.chart_bar,
  AppSkinIconRole.homePlaylist ||
  AppSkinIconRole.myPlaylist => CupertinoIcons.music_albums,
  AppSkinIconRole.homeArtist ||
  AppSkinIconRole.songArtist => CupertinoIcons.person_2,
  AppSkinIconRole.homeVideo ||
  AppSkinIconRole.songWatchVideo => CupertinoIcons.play_rectangle,
  AppSkinIconRole.homeRadio => CupertinoIcons.antenna_radiowaves_left_right,
  AppSkinIconRole.search ||
  AppSkinIconRole.songSearchSameName => CupertinoIcons.search,
  AppSkinIconRole.searchSubmit => CupertinoIcons.arrow_right,
  AppSkinIconRole.back => CupertinoIcons.chevron_back,
  AppSkinIconRole.forward => CupertinoIcons.chevron_forward,
  AppSkinIconRole.more => CupertinoIcons.ellipsis,
  AppSkinIconRole.close => CupertinoIcons.xmark,
  AppSkinIconRole.scan ||
  AppSkinIconRole.localLibraryScan => CupertinoIcons.viewfinder,
  AppSkinIconRole.settings ||
  AppSkinIconRole.settingsGeneral => CupertinoIcons.gear,
  AppSkinIconRole.miniPlayerPlay ||
  AppSkinIconRole.songPlay ||
  AppSkinIconRole.batchPlay => CupertinoIcons.play_fill,
  AppSkinIconRole.miniPlayerPause => CupertinoIcons.pause_fill,
  AppSkinIconRole.miniPlayerQueue => CupertinoIcons.music_note_list,
  AppSkinIconRole.searchHistoryClear ||
  AppSkinIconRole.queueClear ||
  AppSkinIconRole.songDelete ||
  AppSkinIconRole.localLibraryClear => CupertinoIcons.trash,
  AppSkinIconRole.songFavorite => CupertinoIcons.heart,
  AppSkinIconRole.songUnfavorite => CupertinoIcons.heart_fill,
  AppSkinIconRole.songPlayNext => CupertinoIcons.text_insert,
  AppSkinIconRole.songAddToQueue ||
  AppSkinIconRole.batchAddToQueue => CupertinoIcons.text_badge_plus,
  AppSkinIconRole.songDownload ||
  AppSkinIconRole.batchDownload ||
  AppSkinIconRole.myDownloads => CupertinoIcons.arrow_down_to_line,
  AppSkinIconRole.songShare => CupertinoIcons.share,
  AppSkinIconRole.songDetails ||
  AppSkinIconRole.settingsAbout => CupertinoIcons.info_circle,
  AppSkinIconRole.songAddToPlaylist ||
  AppSkinIconRole.batchAddToPlaylist ||
  AppSkinIconRole.myPlaylistCreate => CupertinoIcons.add_circled,
  AppSkinIconRole.songRemove ||
  AppSkinIconRole.myCollectionRemove => CupertinoIcons.minus_circle,
  AppSkinIconRole.songComments => CupertinoIcons.chat_bubble,
  AppSkinIconRole.songAlbum => CupertinoIcons.square_stack,
  AppSkinIconRole.songCopyName ||
  AppSkinIconRole.songCopyId => CupertinoIcons.doc_on_doc,
  AppSkinIconRole.batchSelectAll => CupertinoIcons.checkmark_circle_fill,
  AppSkinIconRole.batchDeselectAll => CupertinoIcons.circle,
  AppSkinIconRole.myHistory => CupertinoIcons.clock,
  AppSkinIconRole.myLocalMusic => CupertinoIcons.folder,
  AppSkinIconRole.myCollection => CupertinoIcons.heart,
  AppSkinIconRole.myCollectionRefresh ||
  AppSkinIconRole.settingsAutoUpdate => CupertinoIcons.arrow_clockwise,
  AppSkinIconRole.settingsAppearance ||
  AppSkinIconRole.settingsThemeAccent => CupertinoIcons.paintbrush,
  AppSkinIconRole.settingsPlayback => CupertinoIcons.play_circle,
  AppSkinIconRole.settingsLyrics => CupertinoIcons.text_alignleft,
  AppSkinIconRole.settingsAccount ||
  AppSkinIconRole.settingsAccountProfile => CupertinoIcons.person_crop_circle,
  AppSkinIconRole.settingsThemeMode => CupertinoIcons.circle_lefthalf_fill,
  AppSkinIconRole.settingsSkin ||
  AppSkinIconRole.settingsPlayerBackground => CupertinoIcons.photo,
  AppSkinIconRole.settingsSkinAnimation => CupertinoIcons.sparkles,
  AppSkinIconRole.settingsMonochrome => CupertinoIcons.circle_righthalf_fill,
  AppSkinIconRole.settingsAudioQuality => CupertinoIcons.waveform,
  AppSkinIconRole.settingsLyricHighlight => CupertinoIcons.pencil,
  AppSkinIconRole.settingsLyricFont => CupertinoIcons.textformat,
  AppSkinIconRole.settingsWordByWord => CupertinoIcons.text_cursor,
  AppSkinIconRole.settingsDesktopLyric => CupertinoIcons.desktopcomputer,
  AppSkinIconRole.settingsDesktopLyricLock ||
  AppSkinIconRole.settingsPassword => CupertinoIcons.lock,
  AppSkinIconRole.settingsLanguage => CupertinoIcons.globe,
  AppSkinIconRole.settingsLogin => CupertinoIcons.square_arrow_right,
  AppSkinIconRole.settingsDevices => CupertinoIcons.device_phone_portrait,
  AppSkinIconRole.settingsLogout => CupertinoIcons.square_arrow_left,
};
