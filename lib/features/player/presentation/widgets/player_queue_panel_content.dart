import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../domain/entities/player_queue_source.dart';
import '../../domain/entities/player_playback_state.dart';
import '../../domain/entities/player_queue_snapshot.dart';
import '../../domain/entities/player_track.dart';
import '../providers/player_providers.dart';
import 'player_queue_list.dart';

import 'package:cupertino_ui/cupertino_ui.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/app_sheet_close_button.dart';

class PlayerQueuePanelContent extends ConsumerStatefulWidget {
  const PlayerQueuePanelContent({this.onRequestDismiss, super.key});

  final VoidCallback? onRequestDismiss;

  @override
  ConsumerState<PlayerQueuePanelContent> createState() =>
      _PlayerQueuePanelContentState();
}

class _PlayerQueuePanelContentState
    extends ConsumerState<PlayerQueuePanelContent>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: 0);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appConfigProvider.select((config) => config.localeCode));
    final config = ref.read(appConfigProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final queueState = ref.watch(
      playerControllerProvider.select(_QueuePanelSelection.fromState),
    );
    final queue = queueState.queue;
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final titleStyle = theme.textTheme.titleSmall;
    final countStyle = theme.textTheme.labelMedium;
    final tabHeight = math.max(
      34.0,
      math.max(
            textScaler.scale(titleStyle?.fontSize ?? 14) *
                (titleStyle?.height ?? 1.5),
            textScaler.scale(countStyle?.fontSize ?? 12) *
                    (countStyle?.height ?? 1.5) +
                6,
          ) +
          8,
    );
    final currentIndex = queueState.currentIndex;
    final previousSnapshot = queueState.previousSnapshot;
    final tabs = <Widget>[
      _QueueTabLabel(
        height: tabHeight,
        title: AppI18n.t(config, 'player.queue.current'),
        count: queue.length,
        source: queueState.source,
        onOpenSource: queueState.source?.isValid == true
            ? () => _openSource(context, queueState.source!)
            : null,
      ),
      _QueueTabLabel(
        height: tabHeight,
        title: AppI18n.t(config, 'player.queue.previous'),
        count: previousSnapshot?.queue.length ?? 0,
        source: previousSnapshot?.source,
        onOpenSource: previousSnapshot?.source?.isValid == true
            ? () => _openSource(context, previousSnapshot!.source!)
            : null,
      ),
    ];
    // Estimate the two text lines and controls; the lists remain lazy and use
    // their existing prototype item instead of measuring every queue entry.
    final itemHeight = math.max(
      64.0,
      textScaler.scale(theme.textTheme.titleSmall?.fontSize ?? 14) * 1.5 +
          textScaler.scale(theme.textTheme.bodySmall?.fontSize ?? 12) * 1.5 +
          16,
    );
    double listHeight(int count) =>
        count == 0 ? math.max(80.0, itemHeight) : count * itemHeight;
    final headerHeight = math.max(48.0, tabHeight + 16) + 14;
    final searchHeight = queue.isEmpty
        ? 0.0
        : AppSearchField.heightFor(context) + 8;
    // Reserve room for both tabs so switching never resizes the sheet.
    final contentHeight =
        headerHeight +
        math.max(
          searchHeight + listHeight(queue.length),
          listHeight(previousSnapshot?.queue.length ?? 0),
        ) +
        12;
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: constraints.constrainHeight(contentHeight),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AppUiTheme.usesCupertino(context)
                        ? _buildCupertinoTabs(tabs)
                        : TabBar(
                            controller: _tabController,
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            dividerColor: Colors.transparent,
                            splashFactory: NoSplash.splashFactory,
                            overlayColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            labelStyle: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            unselectedLabelStyle: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w500),
                            tabs: tabs,
                          ),
                  ),
                  AppIconButton(
                    onPressed: queue.isEmpty ? null : controller.clearQueue,
                    tooltip: AppI18n.t(config, 'player.queue.clear'),
                    icon: const AppSkinIcon(
                      role: AppSkinIconRole.queueClear,
                      size: 22,
                    ),
                  ),
                  if (widget.onRequestDismiss != null)
                    AppSheetCloseButton(onPressed: widget.onRequestDismiss),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: PlayerQueueList(
                      config: config,
                      queue: queue,
                      currentIndex: currentIndex,
                      enableSearch: true,
                      onPlayAt: controller.playAt,
                      onRemoveAt: controller.removeTrackAt,
                      onReorder: controller.reorderQueue,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: PlayerQueueList(
                      config: config,
                      queue: previousSnapshot?.queue ?? const [],
                      currentIndex: previousSnapshot?.currentIndex ?? 0,
                      editable: false,
                      highlightCurrent: false,
                      emptyText: AppI18n.t(
                        config,
                        'player.queue.previous.empty',
                      ),
                      onPlayAt: (index) {
                        widget.onRequestDismiss?.call();
                        controller.swapToPreviousQueue(startIndex: index);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCupertinoTabs(List<Widget> tabs) => AnimatedBuilder(
    animation: Listenable.merge([_tabController, _tabController.animation!]),
    builder: (context, _) {
      final control = CupertinoSlidingSegmentedControl<int>(
        // Taps select immediately; swipes select when crossing the midpoint.
        groupValue: _tabController.indexIsChanging
            ? _tabController.index
            : _tabController.animation!.value.round(),
        proportionalWidth: true,
        children: {
          for (var index = 0; index < tabs.length; index++)
            index: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: tabs[index],
            ),
        },
        onValueChanged: (index) {
          if (index != null) {
            _tabController.animateTo(
              index,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : null,
            );
          }
        },
      );
      if (MediaQuery.textScalerOf(context).scale(17) > 25.5) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: control,
        );
      }
      return SizedBox(width: double.infinity, child: control);
    },
  );
  void _openSource(BuildContext context, PlayerQueueSource source) {
    widget.onRequestDismiss?.call();
    final uri = Uri(
      path: source.routePath,
      queryParameters: source.queryParameters,
    );
    context.push(uri.toString());
  }
}

// 队列 UI 不展示时长；相等性覆盖所有可见字段、索引和来源。
class _QueuePanelSelection {
  const _QueuePanelSelection({
    required this.queue,
    required this.currentIndex,
    required this.requestId,
    required this.source,
    required this.previousSnapshot,
  });

  factory _QueuePanelSelection.fromState(PlayerPlaybackState state) {
    return _QueuePanelSelection(
      queue: state.queue,
      currentIndex: state.requestedTrackIndex ?? state.currentIndex,
      requestId: state.requestedTransitionId,
      source: state.queueSource,
      previousSnapshot: state.previousQueueSnapshot,
    );
  }

  final List<PlayerTrack> queue;
  final int currentIndex;
  final int? requestId;
  final PlayerQueueSource? source;
  final PlayerQueueSnapshot? previousSnapshot;

  @override
  bool operator ==(Object other) {
    return other is _QueuePanelSelection &&
        _sameQueuePresentation(queue, other.queue) &&
        currentIndex == other.currentIndex &&
        requestId == other.requestId &&
        source == other.source &&
        _sameSnapshotPresentation(previousSnapshot, other.previousSnapshot);
  }

  @override
  int get hashCode => Object.hash(
    _queuePresentationHash(queue),
    currentIndex,
    requestId,
    source,
    _snapshotPresentationHash(previousSnapshot),
  );
}

bool _sameSnapshotPresentation(
  PlayerQueueSnapshot? first,
  PlayerQueueSnapshot? second,
) {
  if (identical(first, second)) {
    return true;
  }
  return first != null &&
      second != null &&
      first.currentIndex == second.currentIndex &&
      first.source == second.source &&
      _sameQueuePresentation(first.queue, second.queue);
}

bool _sameQueuePresentation(List<PlayerTrack> first, List<PlayerTrack> second) {
  if (identical(first, second)) {
    return true;
  }
  if (first.length != second.length) {
    return false;
  }
  for (var index = 0; index < first.length; index += 1) {
    final firstTrack = first[index];
    final secondTrack = second[index];
    if (firstTrack.id != secondTrack.id ||
        firstTrack.platform != secondTrack.platform ||
        firstTrack.path != secondTrack.path ||
        firstTrack.title != secondTrack.title ||
        firstTrack.artist != secondTrack.artist) {
      return false;
    }
  }
  return true;
}

int _queuePresentationHash(List<PlayerTrack> queue) {
  return Object.hashAll(
    queue.map(
      (track) => Object.hash(
        track.id,
        track.platform,
        track.path,
        track.title,
        track.artist,
      ),
    ),
  );
}

int _snapshotPresentationHash(PlayerQueueSnapshot? snapshot) {
  if (snapshot == null) {
    return 0;
  }
  return Object.hash(
    snapshot.currentIndex,
    snapshot.source,
    _queuePresentationHash(snapshot.queue),
  );
}

class _QueueTabLabel extends StatelessWidget implements PreferredSizeWidget {
  const _QueueTabLabel({
    required this.height,
    required this.title,
    required this.count,
    this.source,
    this.onOpenSource,
  });

  final double height;
  final String title;
  final int count;

  @override
  Size get preferredSize => Size.fromHeight(height);
  final PlayerQueueSource? source;
  final VoidCallback? onOpenSource;

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (source != null && source!.isValid) ...<Widget>[
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenSource,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Icon(
                  Icons.link_rounded,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
