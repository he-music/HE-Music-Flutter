import 'package:material_ui/material_ui.dart';

import '../../../../app/config/app_config_state.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../domain/entities/player_track.dart';

import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_search_field.dart';

class PlayerQueueList extends StatefulWidget {
  const PlayerQueueList({
    required this.config,
    required this.queue,
    required this.currentIndex,
    required this.onPlayAt,
    this.onRemoveAt,
    this.onReorder,
    this.editable = true,
    this.highlightCurrent = true,
    this.enableSearch = false,
    this.emptyText,
    super.key,
  });

  final AppConfigState config;
  final List<PlayerTrack> queue;
  final int currentIndex;
  final ValueChanged<int> onPlayAt;
  final ValueChanged<int>? onRemoveAt;
  final Future<void> Function(int oldIndex, int newIndex)? onReorder;
  final bool editable;
  final bool highlightCurrent;
  final bool enableSearch;
  final String? emptyText;

  @override
  State<PlayerQueueList> createState() => _PlayerQueueListState();
}

class _PlayerQueueListState extends State<PlayerQueueList> {
  static const double _currentTrackAlignment = 0.32;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _prototypeItemKey = GlobalKey();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final _resultsController = ScrollController(keepScrollOffset: false);
  static final _whitespace = RegExp(r's+');
  String _query = '';
  int? _locatedIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToCurrent(animated: false);
    });
  }

  @override
  void didUpdateWidget(covariant PlayerQueueList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queue.isNotEmpty && widget.queue.isEmpty) {
      _query = '';
      _searchController.clear();
      _searchFocus.unfocus();
    }
    final locatedIndex = _locatedIndex;
    if (locatedIndex != null &&
        (locatedIndex >= widget.queue.length ||
            !identical(
              oldWidget.queue[locatedIndex],
              widget.queue[locatedIndex],
            ))) {
      _locatedIndex = null;
    }
    if ((!oldWidget.highlightCurrent && widget.highlightCurrent) ||
        _currentTrackIdentity(oldWidget) != _currentTrackIdentity(widget)) {
      _locatedIndex = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToCurrent();
      });
    }
  }

  // 删除或重排歌曲会改变索引，仅在当前歌曲真正变化时重新定位。
  (String?, String, String?)? _currentTrackIdentity(PlayerQueueList list) {
    if (list.queue.isEmpty) {
      return null;
    }
    final track = list.queue[list.currentIndex.clamp(0, list.queue.length - 1)];
    return (track.platform, track.id, track.path);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _resultsController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToCurrent({bool animated = true}) {
    if (!mounted || !widget.highlightCurrent || widget.queue.isEmpty) return;
    _scrollToIndex(
      widget.currentIndex.clamp(0, widget.queue.length - 1),
      animated: animated,
    );
  }

  void _scrollToIndex(int index, {bool animated = true}) {
    if (!mounted || _query.isNotEmpty || !_scrollController.hasClients) return;
    final itemExtent = _prototypeItemKey.currentContext?.size?.height;
    final position = _scrollController.position;
    if (itemExtent == null ||
        itemExtent <= 0 ||
        !position.hasContentDimensions) {
      return;
    }
    // prototypeItem 让 Sliver 可按索引直达目标区间，无需先构建前面的歌曲行。
    final targetOffset =
        (index * itemExtent -
                (position.viewportDimension - itemExtent) *
                    _currentTrackAlignment)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    if (animated && !MediaQuery.disableAnimationsOf(context)) {
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    _scrollController.jumpTo(targetOffset);
  }

  Widget _buildPrototypeItem(BuildContext context) {
    return IgnorePointer(
      child: _buildItem(context, 0, itemKey: _prototypeItemKey),
    );
  }

  void _onSearchChanged(String value) {
    final query = value.trim().toLowerCase().replaceAll(_whitespace, ' ');
    if (query == _query) return;
    setState(() {
      _query = query;
      _locatedIndex = null;
    });
    if (_resultsController.hasClients) _resultsController.jumpTo(0);
    if (query.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToCurrent(animated: false),
      );
    }
  }

  void _locateResult(int index) {
    _searchController.clear();
    _searchFocus.unfocus();
    setState(() {
      _query = '';
      _locatedIndex = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_locatedIndex == index) _scrollToIndex(index, animated: false);
    });
  }

  Widget _buildSearchResults(BuildContext context) {
    final words = _query.split(' ');
    final indices = <int>[];
    for (final (index, track) in widget.queue.indexed) {
      final fields = [
        track.title,
        track.artist ?? '',
        for (final artist in track.artists) artist.name,
      ].map((field) => field.toLowerCase()).toList();
      if (words.every((word) => fields.any((field) => field.contains(word)))) {
        indices.add(index);
      }
    }
    if (indices.isEmpty) {
      return Center(
        child: Text(AppI18n.t(widget.config, 'player.queue.search_empty')),
      );
    }
    return ListView.builder(
      controller: _resultsController,
      itemCount: indices.length,
      itemBuilder: (context, index) =>
          _buildItem(context, indices[index], searchResult: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enableSearch || widget.queue.isEmpty) {
      return _buildQueue(context);
    }
    return Column(
      children: [
        AppSearchField(
          controller: _searchController,
          focusNode: _searchFocus,
          placeholderPrimary: AppI18n.t(widget.config, 'player.queue.search'),
          onChanged: _onSearchChanged,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _query.isEmpty
              ? _buildQueue(context)
              : _buildSearchResults(context),
        ),
      ],
    );
  }

  Widget _buildQueue(BuildContext context) {
    if (widget.queue.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Text(
            widget.emptyText ?? AppI18n.t(widget.config, 'player.queue.empty'),
          ),
        ),
      );
    }
    if (!widget.editable) {
      return ListView.builder(
        controller: _scrollController,
        prototypeItem: _buildPrototypeItem(context),
        itemCount: widget.queue.length,
        itemBuilder: (context, index) => _buildItem(context, index),
      );
    }
    return ReorderableListView.builder(
      scrollController: _scrollController,
      buildDefaultDragHandles: false,
      prototypeItem: _buildPrototypeItem(context),
      itemCount: widget.queue.length,
      onReorder: (oldIndex, newIndex) => widget.onReorder!(oldIndex, newIndex),
      itemBuilder: _buildItem,
    );
  }

  Widget _buildItem(
    BuildContext context,
    int index, {
    Key? itemKey,
    bool searchResult = false,
  }) {
    final theme = Theme.of(context);
    final track = widget.queue[index];
    final artist = track.artist;
    final isCurrent = widget.highlightCurrent && index == widget.currentIndex;
    final isLocated = !searchResult && index == _locatedIndex;
    final editable = widget.editable && !searchResult;
    final itemIdentity =
        '${track.platform ?? ''}|${track.id}|${track.path ?? ''}|$index';
    return Padding(
      key: itemKey ?? ValueKey<String>(itemIdentity),
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () =>
              searchResult ? _locateResult(index) : widget.onPlayAt(index),
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: EdgeInsets.fromLTRB(8, 6, editable ? 4 : 8, 6),
            decoration: BoxDecoration(
              color: isLocated
                  ? theme.colorScheme.secondaryContainer
                  : isCurrent
                  ? theme.colorScheme.primary.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                _QueueIndexBadge(index: index, isCurrent: isCurrent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isCurrent
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        artist == null || artist.trim().isEmpty
                            ? 'Unknown Artist'
                            : artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isCurrent
                              ? theme.colorScheme.primary.withValues(
                                  alpha: 0.82,
                                )
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (searchResult)
                  Icon(
                    Icons.my_location_rounded,
                    size: 18,
                    semanticLabel: AppI18n.t(
                      widget.config,
                      'player.queue.locate_result',
                    ),
                  ),
                if (editable && widget.onRemoveAt != null)
                  AppIconButton(
                    onPressed: () => widget.onRemoveAt!(index),
                    tooltip: AppI18n.t(widget.config, 'player.queue.remove'),
                    color: theme.colorScheme.onSurfaceVariant,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                if (editable)
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.78,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueueIndexBadge extends StatelessWidget {
  const _QueueIndexBadge({required this.index, required this.isCurrent});

  final int index;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 28,
      child: Center(
        child: isCurrent
            ? Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              )
            : Text(
                '${index + 1}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
      ),
    );
  }
}
