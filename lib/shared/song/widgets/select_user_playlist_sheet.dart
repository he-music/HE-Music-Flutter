import 'package:material_ui/material_ui.dart';
import '../../widgets/app_activity_indicator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config_controller.dart';
import '../../../app/app_navigation_service.dart';
import '../../../app/router/app_router.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/i18n/app_i18n.dart';
import '../../../app/theme/skin/app_skin_bottom_sheet.dart';
import '../../constants/layout_tokens.dart';
import '../../../app/theme/player/app_player_style_bottom_sheet.dart';
import '../../../app/theme/player/app_player_style_theme.dart';
import '../../../features/my/domain/entities/my_favorite_item.dart';
import '../../../features/my/presentation/providers/my_playlist_shelf_providers.dart';
import '../../utils/playlist_song_count_text.dart';
import '../../../features/online/presentation/widgets/search_playlist_list_item.dart';

import '../../widgets/app_button.dart';
import '../../widgets/app_list_tile.dart';
import '../../../app/theme/app_ui_theme.dart';
import '../../widgets/app_sheet_header.dart';

class SelectedUserPlaylist {
  const SelectedUserPlaylist({required this.id, required this.isDefault});

  final String id;
  final bool isDefault;
}

Future<SelectedUserPlaylist?> showSelectUserPlaylistSheet(
  BuildContext context, {
  String? excludedPlaylistId,
  Future<SelectedUserPlaylist?> Function()? onCreatePlaylist,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(appConfigProvider).authToken?.isNotEmpty != true) {
    final router = container.read(appRouterProvider);
    final location = router.state.uri.toString();
    if (Uri.parse(location).path != AppRoutes.login) {
      router.push<void>(buildLoginLocation(location));
    }
    return Future<SelectedUserPlaylist?>.value();
  }
  Widget buildSheet(BuildContext sheetContext) {
    return SelectUserPlaylistSheet(
      excludedPlaylistId: excludedPlaylistId,
      onCreatePlaylist: onCreatePlaylist,
    );
  }

  // 播放器主体固定深色，选择弹层需要改用跟随系统亮度的播放器弹层主题。
  if (Theme.of(context).extension<AppPlayerStyleTheme>() != null) {
    return showPlayerStyledBottomSheet<SelectedUserPlaylist>(
      context: context,
      fitContent: true,
      heightFactor: LayoutTokens.selectionSheetMaxHeightFactor,
      isScrollControlled: true,
      builder: buildSheet,
    );
  }
  return showAppThemedBottomSheet<SelectedUserPlaylist>(
    context: context,
    fitContent: true,
    heightFactor: LayoutTokens.selectionSheetMaxHeightFactor,
    isScrollControlled: true,
    builder: buildSheet,
  );
}

class SelectUserPlaylistSheet extends ConsumerWidget {
  const SelectUserPlaylistSheet({
    this.excludedPlaylistId,
    this.onCreatePlaylist,
    super.key,
  });

  final String? excludedPlaylistId;
  final Future<SelectedUserPlaylist?> Function()? onCreatePlaylist;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeCode = Localizations.localeOf(context).languageCode;
    final asyncValue = ref.watch(myCreatedPlaylistsProvider);
    final content = asyncValue.when(
      data: (items) => _PlaylistListView(
        items: items,
        excludedPlaylistId: excludedPlaylistId,
        localeCode: localeCode,
        onCreatePlaylist: onCreatePlaylist,
      ),
      loading: () => const SizedBox(
        height: 96,
        child: Center(child: AppActivityIndicator(size: 36, strokeWidth: 4)),
      ),
      error: (error, stackTrace) => _SheetHint(
        title: AppI18n.tByLocaleCode(
          localeCode,
          'detail.batch.playlist_load_failed',
        ),
        actionLabel: AppI18n.tByLocaleCode(localeCode, 'common.retry'),
        onAction: () => ref.invalidate(myCreatedPlaylistsProvider),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: AppUiTheme.usesCupertino(context)
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppSheetHeader(
                    title: AppI18n.tByLocaleCode(
                      localeCode,
                      'detail.batch.select_playlist',
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  Flexible(child: content),
                ],
              )
            : content,
      ),
    );
  }
}

class _PlaylistListView extends StatelessWidget {
  const _PlaylistListView({
    required this.items,
    required this.excludedPlaylistId,
    required this.localeCode,
    this.onCreatePlaylist,
  });

  final List<MyFavoriteItem> items;
  final String? excludedPlaylistId;
  final String localeCode;
  final Future<SelectedUserPlaylist?> Function()? onCreatePlaylist;

  @override
  Widget build(BuildContext context) {
    final visibleItems = items
        .where((item) => item.id.trim() != (excludedPlaylistId ?? '').trim())
        .toList(growable: false);
    if (visibleItems.isEmpty && onCreatePlaylist == null) {
      return _SheetHint(
        title: AppI18n.tByLocaleCode(localeCode, 'detail.batch.playlist_empty'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (!AppUiTheme.usesCupertino(context))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              AppI18n.tByLocaleCode(localeCode, 'detail.batch.select_playlist'),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: visibleItems.length + (onCreatePlaylist == null ? 0 : 1),
            separatorBuilder: (context, index) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              if (onCreatePlaylist != null && index == 0) {
                return AppListTile(
                  leading: const Icon(Icons.add_rounded),
                  title: Text(
                    AppI18n.tByLocaleCode(
                      localeCode,
                      'my.playlist.create.title',
                    ),
                  ),
                  onTap: () async {
                    final created = await onCreatePlaylist!();
                    if (created != null && context.mounted) {
                      Navigator.of(context).pop(created);
                    }
                  },
                );
              }
              final item =
                  visibleItems[index - (onCreatePlaylist == null ? 0 : 1)];
              return SearchPlaylistListItem(
                title: item.title,
                subtitle: item.subtitle,
                coverUrl: item.coverUrl,
                songCountText: buildPlaylistSongCountText(
                  count: item.songCount,
                  localeCode: localeCode,
                ),
                onTap: () {
                  Navigator.of(context).pop(
                    SelectedUserPlaylist(
                      id: item.id.trim(),
                      isDefault: item.isDefault,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SheetHint extends StatelessWidget {
  const _SheetHint({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(title, textAlign: TextAlign.center),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: 12),
            AppButton.outlined(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
