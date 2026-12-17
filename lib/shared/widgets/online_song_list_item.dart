import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config_controller.dart';
import '../../app/i18n/app_i18n.dart';
import '../models/he_music_models.dart';
import 'song_list_item.dart';

class OnlineSongListItem extends ConsumerWidget {
  const OnlineSongListItem({
    required this.song,
    this.coverUrl,
    this.coverBytes,
    this.isLiked = false,
    this.isCurrent = false,
    this.selectable = false,
    this.selected = false,
    this.showActions = true,
    this.artistAlbumText,
    this.subtitleText = '',
    this.titleSpans,
    this.artistAlbumSpans,
    this.subtitleSpans,
    this.tags,
    this.additionalTags = const <String>[],
    this.showMoreVersionButton = false,
    this.onTap,
    this.onSelectTap,
    this.onLikeTap,
    this.onMoreTap,
    this.onMoreVersionTap,
    this.contentAfterSubtitle,
    this.footer,
    super.key,
  });

  final SongInfo song;
  final String? coverUrl;
  final Uint8List? coverBytes;
  final bool isLiked;
  final bool isCurrent;
  final bool selectable;
  final bool selected;
  final bool showActions;
  final String? artistAlbumText;
  final String subtitleText;
  final List<InlineSpan>? titleSpans;
  final List<InlineSpan>? artistAlbumSpans;
  final List<InlineSpan>? subtitleSpans;
  final List<String>? tags;
  final List<String> additionalTags;
  final bool showMoreVersionButton;
  final VoidCallback? onTap;
  final VoidCallback? onSelectTap;
  final VoidCallback? onLikeTap;
  final VoidCallback? onMoreTap;
  final VoidCallback? onMoreVersionTap;
  final Widget? contentAfterSubtitle;
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    return SongListItem(
      data: SongListItemData.fromSongInfo(
        song: song,
        artistAlbumText: artistAlbumText,
        subtitleText: subtitleText,
        titleSpans: titleSpans,
        artistAlbumSpans: artistAlbumSpans,
        subtitleSpans: subtitleSpans,
        coverUrl: coverUrl,
        coverBytes: coverBytes,
        tags: tags,
        additionalTags: additionalTags,
        isCurrent: isCurrent,
        showMoreVersionButton: showMoreVersionButton,
      ),
      isLiked: isLiked,
      selectable: selectable,
      selected: selected,
      showActions: showActions,
      onTap: onTap,
      onSelectTap: onSelectTap,
      onLikeTap: onLikeTap,
      onMoreTap: onMoreTap,
      onMoreVersionTap: onMoreVersionTap,
      contentAfterSubtitle: contentAfterSubtitle,
      footer: footer,
      moreVersionLabel: AppI18n.tByLocaleCode(localeCode, 'song.more_versions'),
    );
  }
}
