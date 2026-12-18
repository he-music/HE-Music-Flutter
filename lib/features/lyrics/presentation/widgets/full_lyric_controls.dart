import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_lyric_auxiliary_mode.dart';
import '../../../../app/config/app_lyric_highlight_color.dart';
import '../../../../app/config/app_lyric_highlight_mode.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/player/app_player_style_registry.dart';
import '../../../../app/theme/player/app_player_style_bottom_sheet.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../shared/widgets/app_sheet_header.dart';
import '../../../player/presentation/widgets/player_sheet_section.dart';
import '../../../player/domain/entities/player_track.dart';
import '../../../player/presentation/providers/player_providers.dart';
import '../../../settings/presentation/pages/settings_item_presentation_registry.dart';
import '../../../settings/presentation/widgets/settings_single_choice_sheet.dart';
import '../../../settings/presentation/widgets/lyric_appearance_settings_sheet.dart';
import '../../domain/entities/lyric_document.dart';
import '../../domain/entities/lyric_request.dart';
import 'lyric_photo_brightness_control.dart';
import 'lyric_card_sheet.dart';
import 'lyric_offset_control.dart';
import 'lyric_search_empty.dart';
import '../providers/lyrics_providers.dart';

import '../../../../shared/widgets/app_list_tile.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';

sealed class _LyricOptionsAction {
  const _LyricOptionsAction();
}

class _SearchLyrics extends _LyricOptionsAction {
  const _SearchLyrics();
}

class _OffsetLyrics extends _LyricOptionsAction {
  const _OffsetLyrics();
}

class _CreateLyricCard extends _LyricOptionsAction {
  const _CreateLyricCard(this.document, this.position);

  final LyricDocument document;
  final Duration position;
}

/// A fixed sibling of the scrollable full lyric content, never a progress owner.
class FullLyricControls extends ConsumerWidget {
  const FullLyricControls({super.key, this.showPlaybackControl = true});

  static const _buttonSize = 48.0;
  static const _verticalPadding = 4.0;
  static const barHeight = _buttonSize + 2 * _verticalPadding;

  final bool showPlaybackControl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appConfigProvider.select((state) => state.localeCode),
    );
    final track = ref.watch(
      playerControllerProvider.select((state) => state.currentTrack),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: _verticalPadding,
        ),
        child: Row(
          children: [
            _OutlinedLyricButton(
              controlId: 'options',
              glyph: AppI18n.tByLocaleCode(locale, 'player.lyric.glyph'),
              tooltip: AppI18n.tByLocaleCode(locale, 'player.lyric.options'),
              onPressed: track == null
                  ? null
                  : () => _openOptions(context, ref, track),
            ),
            const _AuxiliaryButton(),
            const Spacer(),
            if (showPlaybackControl) const _LyricPlayButton(),
          ],
        ),
      ),
    );
  }

  Future<void> _openOptions(
    BuildContext context,
    WidgetRef ref,
    PlayerTrack track,
  ) async {
    ModalRoute<_LyricOptionsAction>? optionsRoute;
    final action = await showPlayerStyledBottomSheet<_LyricOptionsAction>(
      context: context,
      showDragHandle: true,
      useAppAccent: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        optionsRoute = ModalRoute.of<_LyricOptionsAction>(sheetContext);
        return _LyricOptions(target: track);
      },
    );
    // Wait for the outgoing surface to leave the overlay before opening another.
    await optionsRoute?.completed;
    if (!context.mounted) return;
    switch (action) {
      case _SearchLyrics():
        await openLyricSearch(context, ref, track);
      case _OffsetLyrics():
        await showLyricOffsetSheet(
          context,
          LyricRequest(
            trackId: track.id,
            platform: track.platform,
            localPath: track.path,
          ),
        );
      case _CreateLyricCard(:final document, :final position):
        await showLyricCardSheet(
          context,
          track: track,
          document: document,
          position: position,
        );
      case null:
        break;
    }
  }
}

class _AuxiliaryButton extends ConsumerWidget {
  const _AuxiliaryButton();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appConfigProvider.select((state) => state.localeCode),
    );
    final document =
        ref.watch(currentLyricDocumentProvider).value ??
        const LyricDocument.empty();
    final preference = ref.watch(
      appConfigProvider.select((config) => config.lyricAuxiliaryMode),
    );
    final hasAuxiliary = document.lines.any(
      (line) =>
          line.translation.trim().isNotEmpty ||
          line.romanization.trim().isNotEmpty,
    );
    if (!hasAuxiliary) return const SizedBox.shrink();
    final effective = preference.effective(document);
    return _OutlinedLyricButton(
      controlId: 'auxiliary',
      glyph: switch (effective) {
        AppLyricAuxiliaryMode.translation => AppI18n.tByLocaleCode(
          locale,
          'player.lyric.translation_glyph',
        ),
        AppLyricAuxiliaryMode.romanization => AppI18n.tByLocaleCode(
          locale,
          'player.lyric.romanization_glyph',
        ),
        AppLyricAuxiliaryMode.off => AppI18n.tByLocaleCode(
          locale,
          'player.lyric.original_glyph',
        ),
      },
      tooltip: AppI18n.tByLocaleCode(locale, switch (effective) {
        AppLyricAuxiliaryMode.translation => 'player.lyric.translation',
        AppLyricAuxiliaryMode.romanization => 'player.lyric.romanization',
        AppLyricAuxiliaryMode.off => 'player.lyric.original',
      }),
      muted: effective == AppLyricAuxiliaryMode.off,
      onPressed: () => ref
          .read(appConfigProvider.notifier)
          .setLyricAuxiliaryMode(preference.next(document)),
    );
  }
}

class _LyricPlayButton extends ConsumerWidget {
  const _LyricPlayButton();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appConfigProvider.select((state) => state.localeCode),
    );
    final playing = ref.watch(
      playerControllerProvider.select((state) => state.isPlaying),
    );
    void onPressed() =>
        ref.read(playerControllerProvider.notifier).togglePlayPause();
    final label = AppI18n.tByLocaleCode(
      locale,
      playing ? 'player.pause' : 'player.play',
    );
    if (AppUiTheme.usesCupertino(context)) {
      return SizedBox.square(
        key: const ValueKey('lyric-play-control'),
        dimension: 52,
        child: Tooltip(
          message: label,
          child: Semantics(
            label: label,
            button: true,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              onPressed: onPressed,
              child: Icon(
                playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                size: 30,
                color: const Color(0xff182532),
              ),
            ),
          ),
        ),
      );
    }
    return SizedBox.square(
      key: const ValueKey('lyric-play-control'),
      dimension: 52,
      child: IconButton.filled(
        tooltip: AppI18n.tByLocaleCode(
          locale,
          playing ? 'player.pause' : 'player.play',
        ),
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xff182532),
        ),
        iconSize: 30,
        onPressed: () =>
            ref.read(playerControllerProvider.notifier).togglePlayPause(),
        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
      ),
    );
  }
}

class _OutlinedLyricButton extends StatelessWidget {
  const _OutlinedLyricButton({
    required this.controlId,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.muted = false,
  });
  final String controlId;
  final String glyph;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = muted || onPressed == null ? Colors.white54 : Colors.white;
    final content = Center(
      child: Container(
        key: ValueKey('lyric-$controlId-outline'),
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color, width: 1.2),
        ),
        child: Text(
          glyph,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: 14, color: color, height: 1),
        ),
      ),
    );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        child: SizedBox.square(
          key: ValueKey('lyric-$controlId-control'),
          dimension: FullLyricControls._buttonSize,
          child: AppUiTheme.usesCupertino(context)
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onPressed,
                  child: content,
                )
              : InkResponse(onTap: onPressed, radius: 24, child: content),
        ),
      ),
    );
  }
}

class _LyricOptions extends ConsumerStatefulWidget {
  const _LyricOptions({required this.target});
  final PlayerTrack target;
  @override
  ConsumerState<_LyricOptions> createState() => _LyricOptionsState();
}

class _LyricOptionsState extends ConsumerState<_LyricOptions> {
  late final _request = LyricRequest(
    trackId: widget.target.id,
    platform: widget.target.platform,
    localPath: widget.target.path,
  );
  late final _hasManual = ref.read(lyricStoreProvider).hasManual(_request);
  bool _restoring = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(
      appConfigProvider.select(
        (config) => (
          config.localeCode,
          config.playerLyricsId,
          config.playerBackdropId,
          config.lyricFontPreset,
          config.lyricHighlightMode,
          config.lyricHighlightPreset,
          config.enableWordByWordLyric,
        ),
      ),
    );
    final config = ref.read(appConfigProvider);
    final controller = ref.read(appConfigProvider.notifier);
    final currentRequest = ref.watch(currentLyricRequestProvider);
    final document = ref.watch(currentLyricDocumentProvider);
    final targetDocument = currentRequest == _request ? document.value : null;
    final source = targetDocument?.source;
    final cupertino = AppUiTheme.usesCupertino(context);
    final lyricsRegistry = AppPlayerLyricsRegistry.instance;
    final lyricStyle = lyricsRegistry.resolve(config.playerLyricsId);
    Widget section(String title, List<Widget> children) => cupertino
        ? PlayerSheetSection(title: title, children: children)
        : Column(children: children);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cupertino)
              AppSheetHeader(
                title: AppI18n.t(config, 'player.lyric.options'),
                actionLabel: AppI18n.t(config, 'common.done'),
              ),
            Flexible(
              child: ListView(
                key: const ValueKey('lyric-options-list'),
                padding: cupertino
                    ? const EdgeInsets.symmetric(horizontal: 16)
                    : EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  AppListTile(
                    title: Text(
                      widget.target.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      source == null
                          ? AppI18n.t(config, 'player.lyrics')
                          : AppI18n.t(
                              config,
                              'player.lyric.source.${source.name}',
                            ),
                    ),
                  ),
                  if (targetDocument != null &&
                      targetDocument.lines.any(
                        (line) => line.text.trim().isNotEmpty,
                      ))
                    AppListTile(
                      leading: Icon(
                        cupertino ? CupertinoIcons.photo : Icons.photo_outlined,
                      ),
                      title: Text(AppI18n.t(config, 'player.lyric.card.title')),
                      showChevron: true,
                      onTap: () => Navigator.pop(
                        context,
                        _CreateLyricCard(
                          targetDocument,
                          ref.read(playerControllerProvider).position,
                        ),
                      ),
                    ),
                  FutureBuilder<bool>(
                    future: _hasManual,
                    builder: (context, snapshot) => section(
                      AppI18n.t(config, 'player.lyric.source_group'),
                      [
                        AppListTile(
                          leading: Icon(
                            cupertino ? CupertinoIcons.search : Icons.search,
                          ),
                          title: Text(
                            AppI18n.t(
                              config,
                              snapshot.data == true
                                  ? 'player.lyric.replace'
                                  : 'player.lyric.search',
                            ),
                          ),
                          showChevron: true,
                          onTap: _restoring
                              ? null
                              : () => Navigator.pop(
                                  context,
                                  const _SearchLyrics(),
                                ),
                        ),
                        if (snapshot.data == false &&
                            (source == LyricSource.cache ||
                                source == LyricSource.online))
                          AppListTile(
                            leading: Icon(
                              cupertino
                                  ? CupertinoIcons.refresh
                                  : Icons.refresh,
                            ),
                            title: Text(
                              AppI18n.t(config, 'player.lyric.refresh'),
                            ),
                            subtitle: Text(
                              AppI18n.t(config, 'player.lyric.cache_hint'),
                            ),
                            trailing: _restoring
                                ? const SizedBox.square(
                                    dimension: 24,
                                    child: AppActivityIndicator(strokeWidth: 2),
                                  )
                                : null,
                            onTap: _restoring
                                ? null
                                : () async {
                                    setState(() => _restoring = true);
                                    try {
                                      await ref
                                          .read(lyricStoreProvider)
                                          .refreshAutomatic(_request);
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    } catch (_) {
                                      AppMessageService.showError(
                                        AppI18n.t(
                                          config,
                                          'player.lyric.refresh_failed',
                                        ),
                                      );
                                      if (mounted) {
                                        setState(() => _restoring = false);
                                      }
                                    }
                                  },
                          ),
                        if (snapshot.data == true)
                          AppListTile(
                            leading: Icon(
                              cupertino
                                  ? CupertinoIcons.arrow_counterclockwise
                                  : Icons.restore,
                            ),
                            title: Text(
                              AppI18n.t(config, 'player.lyric.restore'),
                            ),
                            trailing: _restoring
                                ? const SizedBox.square(
                                    dimension: 24,
                                    child: AppActivityIndicator(strokeWidth: 2),
                                  )
                                : null,
                            onTap: _restoring
                                ? null
                                : () async {
                                    setState(() => _restoring = true);
                                    try {
                                      await ref
                                          .read(lyricStoreProvider)
                                          .restoreDefault(_request);
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    } catch (_) {
                                      AppMessageService.showError(
                                        AppI18n.t(
                                          config,
                                          'player.lyric.restore_failed',
                                        ),
                                      );
                                      if (mounted) {
                                        setState(() => _restoring = false);
                                      }
                                    }
                                  },
                          ),
                      ],
                    ),
                  ),
                  if (!cupertino) const Divider(),
                  section(AppI18n.t(config, 'player.lyric.display_group'), [
                    if (targetDocument?.isEmpty == false)
                      LyricOffsetTile(
                        request: _request,
                        manual: source == LyricSource.manual,
                        onTap: () =>
                            Navigator.pop(context, const _OffsetLyrics()),
                      ),
                    AppListTile(
                      showChevron: true,
                      leading: Icon(
                        cupertino
                            ? CupertinoIcons.textformat
                            : Icons.style_outlined,
                      ),
                      title: Text(AppI18n.t(config, 'player.lyric.style')),
                      subtitle: Text(
                        AppI18n.t(config, lyricStyle.metadata.labelKey),
                      ),
                      onTap: () => showSettingsSingleChoiceSheet<String>(
                        context: context,
                        playerStyled: true,
                        title: AppI18n.t(config, 'player.lyric.style'),
                        currentValue: lyricStyle.metadata.id,
                        options: [
                          for (final option in lyricsRegistry.options)
                            SettingsChoiceOption(
                              value: option.metadata.id,
                              title: AppI18n.t(
                                config,
                                option.metadata.labelKey,
                              ),
                            ),
                        ],
                        onSelected: controller.setPlayerLyricsId,
                      ),
                    ),
                    if (AppPlayerBackdropRegistry.instance
                        .resolve(config.playerBackdropId)
                        .backdropKind
                        .supportsLyricBrightness)
                      const LyricPhotoBrightnessTile(),
                    AppListTile(
                      showChevron: true,
                      leading: Icon(
                        cupertino
                            ? CupertinoIcons.textformat_size
                            : Icons.text_fields,
                      ),
                      title: Text(
                        AppI18n.t(config, 'settings.lyric_font_preset'),
                      ),
                      subtitle: Text(
                        settingsLyricFontPresetLabel(
                          config.lyricFontPreset,
                          config,
                        ),
                      ),
                      onTap: () => showLyricFontPresetSettingsSheet(
                        context: context,
                        config: config,
                        playerStyled: true,
                        onSelected: controller.setLyricFontPreset,
                      ),
                    ),
                    AppListTile(
                      showChevron: true,
                      leading: Icon(
                        cupertino
                            ? CupertinoIcons.color_filter
                            : Icons.palette_outlined,
                      ),
                      title: Text(
                        AppI18n.t(config, 'settings.lyric_highlight_color'),
                      ),
                      subtitle: Text(settingsLyricHighlightSummary(config)),
                      onTap: () => showSettingsSingleChoiceSheet<String>(
                        context: context,
                        playerStyled: true,
                        title: AppI18n.t(
                          config,
                          'settings.lyric_highlight_color',
                        ),
                        currentValue:
                            config.lyricHighlightMode ==
                                AppLyricHighlightMode.preset
                            ? config.lyricHighlightPreset.value
                            : config.lyricHighlightMode.value,
                        options: [
                          SettingsChoiceOption(
                            value: 'auto',
                            title: AppI18n.t(config, 'settings.choice.auto'),
                            leading: const Icon(Icons.auto_awesome_rounded),
                          ),
                          for (final color in AppLyricHighlightColor.values)
                            SettingsChoiceOption(
                              value: color.value,
                              title: settingsLyricHighlightColorLabel(
                                color,
                                config,
                              ),
                              leading: Icon(Icons.circle, color: color.color),
                            ),
                        ],
                        onSelected: (value) {
                          if (value == 'auto') {
                            controller.setLyricHighlightMode(
                              AppLyricHighlightMode.auto,
                            );
                          } else {
                            controller.setLyricHighlightPreset(
                              AppLyricHighlightColor.fromValue(value),
                            );
                          }
                        },
                      ),
                    ),
                    AppSwitchListTile(
                      secondary: Icon(
                        cupertino
                            ? CupertinoIcons.music_note_list
                            : Icons.lyrics_outlined,
                      ),
                      title: Text(
                        AppI18n.t(config, 'settings.enable_word_by_word_lyric'),
                      ),
                      value: config.enableWordByWordLyric,
                      onChanged: controller.setEnableWordByWordLyric,
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
