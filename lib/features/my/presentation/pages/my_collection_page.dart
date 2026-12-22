import '../../../../shared/widgets/app_alert_dialog.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../app/config/app_config_state.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../shared/utils/playlist_song_count_text.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_panel.dart';
import '../../../../shared/widgets/app_list_tile.dart';
import '../../../../shared/widgets/app_loading_indicator.dart';
import '../../../../shared/widgets/app_network_image.dart';
import '../../../../shared/widgets/detail_page_shell.dart';
import '../../../../shared/song/widgets/song_list_component.dart';
import '../../../../shared/widgets/scroll_to_top_overlay.dart';
import '../../../../shared/widgets/underline_tab.dart';
import '../../../online/presentation/widgets/search_playlist_list_item.dart';
import '../../domain/entities/my_favorite_item.dart';
import '../../domain/entities/my_favorite_type.dart';
import '../providers/my_collection_providers.dart';

class MyCollectionPage extends ConsumerStatefulWidget {
  const MyCollectionPage({super.key});

  @override
  ConsumerState<MyCollectionPage> createState() => _MyCollectionPageState();
}

class _MyCollectionPageState extends ConsumerState<MyCollectionPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(myCollectionControllerProvider.notifier).refreshAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final state = ref.watch(myCollectionControllerProvider);
    return DetailPageShell(
      child: Scaffold(
        appBar: AppNavigationBar(
          leading: const AppBackButton(),
          title: Text(AppI18n.t(config, 'my.collection')),
          actions: <Widget>[
            AppIconButton(
              onPressed: ref
                  .read(myCollectionControllerProvider.notifier)
                  .refreshAll,
              icon: const AppSkinIcon(
                role: AppSkinIconRole.myCollectionRefresh,
              ),
              tooltip: AppI18n.t(config, 'my.refresh'),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            const SizedBox(height: 8),
            _TypeTabs(
              config: config,
              selectedType: state.selectedType,
              onTypeSelected: ref
                  .read(myCollectionControllerProvider.notifier)
                  .selectType,
            ),
            if (state.loading && state.selectedItems.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: AppLoadingIndicator(
                  label: AppI18n.t(config, 'home.loading'),
                ),
              ),
            if (state.errorMessage != null)
              _ErrorPanel(
                message: state.errorMessage!,
                retryLabel: AppI18n.t(config, 'my.retry'),
                onRetry: ref
                    .read(myCollectionControllerProvider.notifier)
                    .refreshAll,
              ),
            Expanded(
              child: _CollectionList(
                config: config,
                selectedType: state.selectedType,
                items: state.selectedItems,
                initialLoading: state.loading && state.selectedItems.isEmpty,
                emptyText: AppI18n.t(config, 'my.collection.empty'),
                onRemove: (item) => _confirmRemove(context, config, item),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    AppConfigState config,
    MyFavoriteItem item,
  ) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AppAlertDialog(
          title: Text(AppI18n.t(config, 'my.collection.remove')),
          content: Text(AppI18n.t(config, 'my.collection.remove_confirm')),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(AppI18n.t(config, 'my.collection.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(AppI18n.t(config, 'my.collection.confirm')),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    await ref
        .read(myCollectionControllerProvider.notifier)
        .removeFavorite(item);
  }
}

class _TypeTabs extends StatelessWidget {
  const _TypeTabs({
    required this.config,
    required this.selectedType,
    required this.onTypeSelected,
  });

  final AppConfigState config;
  final MyFavoriteType selectedType;
  final ValueChanged<MyFavoriteType> onTypeSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          UnderlineTab(
            label: AppI18n.t(config, 'my.collection.tab.playlists'),
            selected: selectedType == MyFavoriteType.playlists,
            enabled: true,
            onTap: () => onTypeSelected(MyFavoriteType.playlists),
          ),
          const SizedBox(width: 12),
          UnderlineTab(
            label: AppI18n.t(config, 'my.collection.tab.artists'),
            selected: selectedType == MyFavoriteType.artists,
            enabled: true,
            onTap: () => onTypeSelected(MyFavoriteType.artists),
          ),
          const SizedBox(width: 12),
          UnderlineTab(
            label: AppI18n.t(config, 'my.collection.tab.albums'),
            selected: selectedType == MyFavoriteType.albums,
            enabled: true,
            onTap: () => onTypeSelected(MyFavoriteType.albums),
          ),
        ],
      ),
    );
  }
}

class _CollectionList extends ConsumerStatefulWidget {
  const _CollectionList({
    required this.config,
    required this.selectedType,
    required this.items,
    required this.initialLoading,
    required this.emptyText,
    required this.onRemove,
  });

  final AppConfigState config;
  final MyFavoriteType selectedType;
  final List<MyFavoriteItem> items;
  final bool initialLoading;
  final String emptyText;
  final ValueChanged<MyFavoriteItem> onRemove;

  @override
  ConsumerState<_CollectionList> createState() => _CollectionListState();
}

class _CollectionListState extends ConsumerState<_CollectionList> {
  final _scrollController = ScrollController();

  AppConfigState get config => widget.config;
  MyFavoriteType get selectedType => widget.selectedType;
  List<MyFavoriteItem> get items => widget.items;
  bool get initialLoading => widget.initialLoading;
  String get emptyText => widget.emptyText;
  ValueChanged<MyFavoriteItem> get onRemove => widget.onRemove;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && !initialLoading) {
      return Center(child: Text(emptyText));
    }
    return ScrollToTopOverlay(
      controller: _scrollController,
      child: SongListComponent(
        itemCount: items.length,
        controller: _scrollController,
        initialLoading: initialLoading,
        enablePaging: false,
        itemBuilder: (context, index) {
          final item = items[index];
          if (selectedType == MyFavoriteType.playlists) {
            return SearchPlaylistListItem(
              title: item.title,
              subtitle: item.subtitle,
              coverUrl: item.coverUrl,
              songCountText: buildPlaylistSongCountText(
                count: item.songCount,
                localeCode: config.localeCode,
              ),
              onTap: () {
                context.push(
                  Uri(
                    path: AppRoutes.playlistDetail,
                    queryParameters: <String, String>{
                      'id': item.id,
                      'platform': item.platform,
                      'title': item.title,
                    },
                  ).toString(),
                );
              },
            );
          }
          return AppListTile(
            onTap: switch (selectedType) {
              MyFavoriteType.artists => () {
                context.push(
                  Uri(
                    path: AppRoutes.artistDetail,
                    queryParameters: <String, String>{
                      'id': item.id,
                      'platform': item.platform,
                      'title': item.title,
                    },
                  ).toString(),
                );
              },
              MyFavoriteType.albums => () {
                context.push(
                  Uri(
                    path: AppRoutes.albumDetail,
                    queryParameters: <String, String>{
                      'id': item.id,
                      'platform': item.platform,
                      'title': item.title,
                    },
                  ).toString(),
                );
              },
              _ => null,
            },
            leading: _CoverAvatar(coverUrl: item.coverUrl),
            title: Text(item.title),
            subtitle: Text(item.subtitle),
            trailing: AppIconButton(
              onPressed: () => onRemove(item),
              icon: const AppSkinIcon(role: AppSkinIconRole.myCollectionRemove),
              color: Theme.of(context).colorScheme.error,
              tooltip: AppI18n.t(config, 'my.collection.remove'),
            ),
          );
        },
      ),
    );
  }
}

class _CoverAvatar extends StatelessWidget {
  const _CoverAvatar({required this.coverUrl});

  final String coverUrl;

  @override
  Widget build(BuildContext context) {
    if (coverUrl.startsWith('http://') || coverUrl.startsWith('https://')) {
      return AppNetworkAvatar(
        imageUrl: coverUrl,
        radius: 20,
        fallbackIcon: Icons.music_note_rounded,
      );
    }
    return const CircleAvatar(child: Icon(Icons.music_note_rounded));
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 8),
          AppButton.filled(onPressed: onRetry, child: Text(retryLabel)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: AppUiTheme.usesCupertino(context)
          ? AppPanel(child: content)
          : Card(child: content),
    );
  }
}
