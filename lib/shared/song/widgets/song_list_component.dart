import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config_controller.dart';
import '../../../app/i18n/app_i18n.dart';
import '../../../app/theme/skin/app_skin_surface.dart';
import '../../../features/player/presentation/providers/player_providers.dart';
import '../../helpers/current_track_helper.dart';
import '../../widgets/animated_skeleton.dart';
import '../../widgets/app_button.dart';

final _currentSongIdentity = playerControllerProvider.select(
  (state) => currentTrackIdentityOf(state.displayTrack),
);

class SongListComponent extends ConsumerStatefulWidget {
  const SongListComponent({
    required this.itemCount,
    required this.itemBuilder,
    this.initialLoading = false,
    this.enablePaging = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.onLoadMore,
    this.loadMoreErrorMessage,
    this.onRetryLoadMore,
    this.skeletonCount = 8,
    this.empty,
    this.controller,
    this.locateCurrentIndex,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool initialLoading;
  final bool enablePaging;
  final bool loadingMore;
  final bool hasMore;
  final Future<void> Function()? onLoadMore;
  final String? loadMoreErrorMessage;
  final Future<void> Function()? onRetryLoadMore;
  final int skeletonCount;
  final Widget? empty;
  final ScrollController? controller;
  final int? Function(CurrentTrackIdentity? track)? locateCurrentIndex;

  @override
  ConsumerState<SongListComponent> createState() => _SongListComponentState();
}

class _SongListComponentState extends ConsumerState<SongListComponent> {
  static const _locateDwell = Duration(seconds: 3);

  bool _loadingMoreTriggered = false;
  final _listKey = GlobalKey();
  final _showLocate = ValueNotifier(false);
  Timer? _locateDwellTimer;
  bool _recentlyScrolled = false;
  bool _visibilityUpdateQueued = false;
  bool _locating = false;
  bool _locateInterrupted = false;
  ScrollPosition? _locateAnimation;
  CurrentTrackIdentity? _lastTrack;
  int? _lastTargetIndex;
  int? _locateTargetIndex;

  @override
  void didUpdateWidget(covariant SongListComponent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadingMore && !widget.loadingMore) {
      _loadingMoreTriggered = false;
    }
    if (widget.locateCurrentIndex != oldWidget.locateCurrentIndex ||
        widget.itemCount != oldWidget.itemCount) {
      _lastTrack = null;
      _lastTargetIndex = null;
      _queueLocateVisibilityUpdate();
    }
    if (widget.locateCurrentIndex == null || widget.initialLoading) {
      _recentlyScrolled = false;
      _locateDwellTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _locateDwellTimer?.cancel();
    _showLocate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    if (widget.initialLoading) {
      return ListView.separated(
        controller: widget.controller,
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        itemCount: widget.skeletonCount,
        separatorBuilder: (context, index) => const SizedBox(height: 2),
        itemBuilder: (context, index) => const _SongSkeletonItem(),
      );
    }
    if (widget.itemCount == 0) {
      return widget.empty ??
          Center(
            child: Text(
              AppI18n.tByLocaleCode(localeCode, 'search.result.empty'),
            ),
          );
    }
    final showFooter =
        widget.enablePaging &&
        (widget.loadingMore ||
            widget.loadMoreErrorMessage != null ||
            !widget.hasMore);
    final canLocate = widget.locateCurrentIndex != null;
    final padding = MediaQuery.paddingOf(context);
    final list = ListView.separated(
      key: canLocate ? _listKey : null,
      padding: EdgeInsets.only(bottom: padding.bottom),
      controller: widget.controller,
      itemCount: widget.itemCount + (showFooter ? 1 : 0),
      separatorBuilder: (context, index) {
        if (showFooter && index == widget.itemCount - 1) {
          return const SizedBox(height: 8);
        }
        return const SizedBox(height: 2);
      },
      itemBuilder: (context, index) {
        if (index >= widget.itemCount) {
          return _buildFooter(context);
        }
        return widget.itemBuilder(context, index);
      },
    );
    if (!widget.enablePaging && !canLocate) return list;
    final scrollListener = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (canLocate && notification.depth == 0) {
          _handleLocateScroll(notification);
        }
        if (!_locating) _maybeLoadMore(notification.metrics);
        return false;
      },
      child: list,
    );
    if (!canLocate) return scrollListener;

    ref.listen(_currentSongIdentity, (_, _) {
      _interruptLocate();
      _queueLocateVisibilityUpdate();
    });
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            if (notification.depth == 0) _queueLocateVisibilityUpdate();
            return false;
          },
          child: scrollListener,
        ),
        Positioned(
          left: padding.left + 12,
          // Leave room for SongDetailScrollView's scroll-to-top button.
          right: padding.right + 76,
          bottom: padding.bottom + 16,
          child: Align(
            alignment: Alignment.centerLeft,
            child: ValueListenableBuilder<bool>(
              valueListenable: _showLocate,
              builder: (context, visible, _) {
                if (!visible) return const SizedBox.shrink();
                return AppButton.filledIcon(
                  onPressed: () => unawaited(_locateCurrent()),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    AppI18n.tByLocaleCode(
                      localeCode,
                      'playlist.locate_current_song',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  void _handleLocateScroll(ScrollNotification notification) {
    final fromUser =
        (notification is UserScrollNotification &&
            notification.direction != ScrollDirection.idle) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null);
    if (fromUser) {
      _locateInterrupted = true;
      _recentlyScrolled = true;
      _locateDwellTimer?.cancel();
    }
    if (_recentlyScrolled &&
        (notification is ScrollEndNotification ||
            (notification is UserScrollNotification &&
                notification.direction == ScrollDirection.idle))) {
      _locateDwellTimer?.cancel();
      _locateDwellTimer = Timer(_locateDwell, () {
        _recentlyScrolled = false;
        _showLocate.value = false;
      });
    }
    if (_recentlyScrolled) _queueLocateVisibilityUpdate();
  }

  int? _targetIndex() {
    final track = ref.read(_currentSongIdentity);
    if (track != _lastTrack) {
      _lastTrack = track;
      _lastTargetIndex = widget.locateCurrentIndex?.call(track);
    }
    return _lastTargetIndex;
  }

  RenderSliverList? get _listSliver {
    RenderSliverList? findListSliver(RenderObject object) {
      if (object is RenderSliverList) return object;
      RenderSliverList? result;
      object.visitChildren((child) => result ??= findListSliver(child));
      return result;
    }

    final object = _listKey.currentContext?.findRenderObject();
    return object != null && object.attached ? findListSliver(object) : null;
  }

  ScrollPosition? _listPosition(RenderViewport viewport) {
    final position = viewport.offset;
    return position is ScrollPosition && position.hasContentDimensions
        ? position
        : null;
  }

  ({double top, double collapsedTop, ScrollPosition? outer}) _listLeadingEdge(
    RenderViewport viewport,
  ) {
    // NestedScrollView's pinned outer headers paint over the inner viewport.
    RenderObject? ancestor = viewport.parent;
    while (ancestor != null && ancestor is! RenderSliver) {
      ancestor = ancestor.parent;
    }
    if (ancestor case RenderSliver(parent: final RenderViewport outer)) {
      final outerPosition = _listPosition(outer);
      if (outerPosition != null) {
        final origin = viewport.localToGlobal(Offset.zero, ancestor: outer).dy;
        final obstruction = outer.maxScrollObstructionExtentBefore(ancestor);
        final remaining = outerPosition.maxScrollExtent - outerPosition.pixels;
        return (
          top: math.max(0, obstruction - origin),
          collapsedTop: math.max(0, obstruction - origin + remaining),
          outer: outerPosition,
        );
      }
    }
    return (top: 0, collapsedTop: 0, outer: null);
  }

  void _interruptLocate() {
    if (!_locating) return;
    _locateInterrupted = true;
    _locateAnimation?.hold(() {}).cancel();
  }

  RenderBox? _laidOutRow(RenderSliverList sliver, int index) {
    // A separated list interleaves rows and separators; the paging footer isn't a song.
    for (
      var child = sliver.firstChild;
      child != null;
      child = sliver.childAfter(child)
    ) {
      final slot = sliver.indexOf(child);
      if (slot == index * 2) return child;
      if (slot > index * 2) break;
    }
    return null;
  }

  void _queueLocateVisibilityUpdate() {
    if (_visibilityUpdateQueued) return;
    _visibilityUpdateQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _visibilityUpdateQueued = false;
      if (_locating && _targetIndex() != _locateTargetIndex) _interruptLocate();
      _showLocate.value = _shouldShowLocate();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _shouldShowLocate() {
    if (!_recentlyScrolled || _locating || widget.locateCurrentIndex == null) {
      return false;
    }
    final target = _targetIndex();
    final sliver = _listSliver;
    if (target == null || sliver == null || sliver.firstChild == null) {
      return false;
    }
    final viewport = RenderAbstractViewport.maybeOf(sliver);
    if (viewport is! RenderViewport) return false;
    final position = _listPosition(viewport);
    if (position == null) return false;
    final top = _listLeadingEdge(viewport).top;
    final bottom =
        position.viewportDimension - MediaQuery.paddingOf(context).bottom;
    if (bottom <= top) return false;
    final row = _laidOutRow(sliver, target);
    if (row == null) return true;
    final start = viewport.getOffsetToReveal(row, 0).offset;
    return start >= position.pixels + bottom ||
        start + row.size.height <= position.pixels + top;
  }

  Future<void> _locateCurrent() async {
    if (!_shouldShowLocate()) return;
    final index = _targetIndex()!;
    final track = _lastTrack;
    final viewport = RenderAbstractViewport.of(_listSliver!) as RenderViewport;
    final position = _listPosition(viewport)!;
    _locating = true;
    _locateTargetIndex = index;
    _locateInterrupted = false;
    _recentlyScrolled = false;
    _locateDwellTimer?.cancel();
    _showLocate.value = false;

    try {
      double? beforeTarget;
      double? afterTarget;
      // Variable-height rows don't have a computable absolute offset. Seek by
      // the measured span, then refine until the exact indexed row is laid out.
      for (var attempt = 0; attempt < 24; attempt++) {
        if (!mounted ||
            _locateInterrupted ||
            _targetIndex() != index ||
            _lastTrack != track) {
          return;
        }
        final sliver = _listSliver;
        final first = sliver?.firstChild;
        final last = sliver?.lastChild;
        if (sliver == null ||
            first == null ||
            last == null ||
            RenderAbstractViewport.maybeOf(sliver) != viewport ||
            _listPosition(viewport) != position) {
          return;
        }
        final row = _laidOutRow(sliver, index);
        if (row != null) {
          final leading = _listLeadingEdge(viewport);
          final available =
              position.viewportDimension -
              MediaQuery.paddingOf(context).bottom -
              leading.collapsedTop;
          final desired =
              viewport.getOffsetToReveal(row, 0).offset -
              leading.collapsedTop -
              math.max(0, available * 0.2);
          final outer = leading.outer;
          final useOuter = outer != null && desired < position.minScrollExtent;
          final destination = useOuter ? outer : position;
          final offset = useOuter
              ? outer.maxScrollExtent + desired - position.minScrollExtent
              : desired;
          final clamped = offset.clamp(
            destination.minScrollExtent,
            destination.maxScrollExtent,
          );
          if (MediaQuery.disableAnimationsOf(context)) {
            destination.jumpTo(clamped);
          } else {
            _locateAnimation = destination;
            await destination.animateTo(
              clamped,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
            );
          }
          return;
        }
        final pixels = position.pixels;
        final firstSlot = sliver.indexOf(first);
        final lastSlot = sliver.indexOf(last);
        final targetSlot = index * 2;
        final backwards = targetSlot < firstSlot;
        if (backwards) {
          afterTarget = pixels;
        } else {
          beforeTarget = pixels;
        }
        final averageExtent =
            (sliver.childScrollOffset(last)! +
                last.size.height -
                sliver.childScrollOffset(first)!) /
            (lastSlot - firstSlot + 1);
        final distance = math.max(
          position.viewportDimension / 2,
          (targetSlot - (backwards ? firstSlot : lastSlot)).abs() *
              averageExtent,
        );
        final estimate = beforeTarget != null && afterTarget != null
            ? (beforeTarget + afterTarget) / 2
            : pixels + (backwards ? -distance : distance);
        final offset = estimate.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if ((offset - pixels).abs() < 0.5) return;
        position.jumpTo(offset);
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      _locateAnimation = null;
      _locating = false;
      if (mounted && _recentlyScrolled) _queueLocateVisibilityUpdate();
    }
  }

  Widget _buildFooter(BuildContext context) {
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    if (widget.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: SkeletonBox(width: 96, height: 12, radius: 999)),
      );
    }
    if (widget.loadMoreErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.loadMoreErrorMessage!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            AppButton.textIcon(
              onPressed: widget.onRetryLoadMore == null
                  ? null
                  : () => unawaited(widget.onRetryLoadMore!()),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(AppI18n.tByLocaleCode(localeCode, 'common.retry')),
            ),
          ],
        ),
      );
    }
    if (!widget.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Text(
            AppI18n.tByLocaleCode(localeCode, 'search.result.no_more'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  void _maybeLoadMore(ScrollMetrics metrics) {
    if (!widget.enablePaging ||
        widget.onLoadMore == null ||
        widget.loadingMore ||
        widget.loadMoreErrorMessage != null ||
        !widget.hasMore ||
        _loadingMoreTriggered) {
      return;
    }
    if (metrics.pixels < metrics.maxScrollExtent - 120) {
      return;
    }
    _loadingMoreTriggered = true;
    widget.onLoadMore?.call();
  }
}

class _SongSkeletonItem extends StatelessWidget {
  const _SongSkeletonItem();

  @override
  Widget build(BuildContext context) {
    return AppSkinContentSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SkeletonBox(width: 52, height: 52, radius: 8),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SkeletonBox(
                    width: double.infinity,
                    height: 13,
                    radius: 4,
                  ),
                  const SizedBox(height: 6),
                  const SkeletonBox(width: 180, height: 11, radius: 4),
                  const SizedBox(height: 6),
                  const SkeletonBox(width: 120, height: 10, radius: 4),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SkeletonBox(width: 18, height: 18, radius: 999),
                const SizedBox(width: 6),
                const SkeletonBox(width: 18, height: 18, radius: 999),
                const SizedBox(width: 6),
                const SkeletonBox(width: 18, height: 18, radius: 999),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
