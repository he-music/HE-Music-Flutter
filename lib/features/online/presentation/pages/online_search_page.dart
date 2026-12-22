import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_config_state.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../shared/constants/layout_tokens.dart';
import '../../../../shared/helpers/album_id_helper.dart';
import '../../../../shared/helpers/platform_label_helper.dart';
import '../../../../shared/helpers/song_artist_navigation_helper.dart';
import '../../../../shared/helpers/song_detail_navigation_helper.dart';
import '../../../../shared/song/actions/user_playlist_song_action_helper.dart';
import '../../../../shared/models/he_music_models.dart';
import '../../../../shared/utils/cover_resolver.dart';
import '../../../../shared/utils/share_link_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../my/presentation/providers/favorite_song_status_providers.dart';
import '../../domain/entities/online_platform.dart';
import '../../../player/domain/entities/player_quality_option.dart';
import '../../../player/domain/entities/player_track.dart';
import '../../../player/presentation/providers/player_providers.dart';
import '../../../download/domain/entities/download_task.dart';
import '../../../download/presentation/providers/download_providers.dart';
import '../../../download/presentation/widgets/download_quality_sheet.dart';
import '../providers/online_providers.dart';
import 'online_search_actions_handler.dart';
import 'online_search_bars.dart';
import 'online_search_browse_entries.dart';
import 'online_search_hot_panel.dart';
import 'online_search_models.dart';
import 'online_search_result_page.dart';
import 'online_search_suggest_panel.dart';
import 'online_search_song_actions.dart';
import '../../../../shared/widgets/detail_page_shell.dart';
import 'package:dio/dio.dart';
import '../../../../core/network/network_error_message.dart';
import 'online_search_feedback.dart';

class OnlineSearchPage extends ConsumerStatefulWidget {
  const OnlineSearchPage({
    required this.platform,
    this.initialKeyword,
    this.initialType,
    super.key,
  });

  final String platform;
  final String? initialKeyword;
  final String? initialType;

  @override
  ConsumerState<OnlineSearchPage> createState() => _OnlineSearchPageState();
}

class _OnlineSearchPageState extends ConsumerState<OnlineSearchPage> {
  static const int _searchPageSize = 30;
  static const int _searchCacheCapacity = 24;
  static const List<String> _defaultHotKeywords = <String>[
    '周杰伦',
    '林俊杰',
    '邓紫棋',
    '毛不易',
    '陈奕迅',
    '张杰',
    'Taylor Swift',
    'Adele',
  ];

  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final Map<String, List<Map<String, dynamic>>> _searchResultCache =
      <String, List<Map<String, dynamic>>>{};
  final Map<String, List<SearchSongInfo>> _searchSongResultCache =
      <String, List<SearchSongInfo>>{};
  final Map<String, OnlineComprehensiveSearchResult> _comprehensiveResultCache =
      <String, OnlineComprehensiveSearchResult>{};
  final _comprehensiveScrollController = ScrollController();
  final Map<String, String> _searchErrorCache = <String, String>{};
  final Map<String, String> _loadMoreErrorCache = <String, String>{};
  bool _sourceChosen = false;
  final Set<String> _loadingCacheKeys = <String>{};
  final Map<String, Object> _loadMoreRequests = <String, Object>{};
  final Set<String> _recentSearchKeys = <String>{};
  final Map<String, int> _nextPageCache = <String, int>{};
  final Map<String, bool> _hasMoreCache = <String, bool>{};

  Timer? _suggestDebounce;
  bool _showSuggestionPanel = true;
  bool _loadingSearchHistory = true;
  bool _loadingHotKeywords = true;
  final _suggestions = ValueNotifier<({bool loading, List<String> keywords})>((
    loading: false,
    keywords: const <String>[],
  ));
  String _suggestionQuery = '';
  int _suggestionRevision = 0;
  int _searchSubmission = 0;
  String _activeSearchKeyword = '';
  SearchDefaultEntry? _frozenPlaceholderEntry;
  List<String> _searchHistoryKeywords = const <String>[];
  List<String> _hotKeywords = const <String>[];

  SearchType _selectedType = SearchType.comprehensive;
  late String _selectedPlatformId;

  @override
  void initState() {
    super.initState();
    _selectedPlatformId = widget.platform;
    _selectedType =
        _parseInitialType(widget.initialType) ?? SearchType.comprehensive;
    _searchFocusNode.addListener(_onSearchFocusChanged);
    Future.microtask(() async {
      await _loadSearchHistory();
      await _loadHotKeywords();
    });
    unawaited(_restorePreferredPlatform());
    _prefillKeywordIfNeeded();
  }

  SearchType? _parseInitialType(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    return switch (value) {
      'song' => SearchType.song,
      'comprehensive' => SearchType.comprehensive,
      'all' => SearchType.comprehensive,
      'playlist' => SearchType.playlist,
      'album' => SearchType.album,
      'audiobook' => SearchType.audiobook,
      'artist' => SearchType.artist,
      'video' => SearchType.video,
      'mv' => SearchType.video,
      'lyric' => SearchType.lyric,
      _ => null,
    };
  }

  void _prefillKeywordIfNeeded() {
    final keyword = widget.initialKeyword?.trim() ?? '';
    if (keyword.isEmpty) {
      return;
    }
    _suggestionQuery = keyword;
    _searchController.text = keyword;
    _showSuggestionPanel = false;
    Future.microtask(_search);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<OnlinePlatform>>>(onlinePlatformsProvider, (
      previous,
      next,
    ) {
      if ((previous?.value?.isEmpty ?? true) &&
          (next.value?.isNotEmpty ?? false)) {
        unawaited(_searchIfKeywordPresent());
      }
      final previousHadHotPlatform = _hasHotKeywordPlatform(previous?.value);
      final nextHasHotPlatform = _hasHotKeywordPlatform(next.value);
      if (previousHadHotPlatform ||
          !nextHasHotPlatform ||
          !_shouldReloadHotKeywordsAfterPlatformLoad()) {
        return;
      }
      unawaited(_loadHotKeywords());
    });
    ref.watch(appConfigProvider.select((config) => config.localeCode));
    final config = ref.read(appConfigProvider);
    final platformsAsync = ref.watch(onlinePlatformsProvider);
    final platforms = _resolvePlatforms(platformsAsync);
    _syncSelectedPlatform(platforms);

    final keyword = _searchController.text.trim();
    final effectiveKeyword = _effectiveSearchKeyword();
    final showHotPanel = effectiveKeyword.isEmpty;
    final showSuggestPanel =
        keyword.isNotEmpty &&
        (_showSuggestionPanel || _searchFocusNode.hasFocus);
    final cacheKey = _currentCacheKey();
    final loading = cacheKey != null && _loadingCacheKeys.contains(cacheKey);
    final results = cacheKey == null
        ? const <Map<String, dynamic>>[]
        : (_searchResultCache[cacheKey] ?? const <Map<String, dynamic>>[]);
    final songResults = cacheKey == null
        ? const <SearchSongInfo>[]
        : (_searchSongResultCache[cacheKey] ?? const <SearchSongInfo>[]);
    final comprehensiveResult = cacheKey == null
        ? null
        : _comprehensiveResultCache[cacheKey];
    final error = cacheKey == null ? null : _searchErrorCache[cacheKey];
    final initialLoading =
        loading && results.isEmpty && songResults.isEmpty && error == null;
    final loadingMore = _loadMoreRequests.containsKey(cacheKey);
    final hasMore = cacheKey != null && (_hasMoreCache[cacheKey] ?? false);
    final loadingPlatforms =
        platformsAsync.isLoading && !platformsAsync.hasValue;
    final availableTypes = _availableSearchTypes(platforms);
    return DetailPageShell(
      resizeToAvoidBottomInset: false,
      child: SafeArea(
        // Reserve the player clearance inside scrollable content, not outside
        // the viewport, so results can pass behind the floating player.
        bottom: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LayoutTokens.compactPageGutter,
                8,
                LayoutTokens.compactPageGutter,
                10,
              ),
              child: _SearchHeader(
                config: config,
                onBack: () => context.appPopOrGo(),
                controller: _searchController,
                freezePlaceholder:
                    keyword.isNotEmpty || _searchFocusNode.hasFocus,
                frozenPlaceholderEntry: _frozenPlaceholderEntry,
                focusNode: _searchFocusNode,
                onChanged: _onSearchChanged,
                onSubmit: _search,
                onSearch: _search,
              ),
            ),
            Expanded(
              child: platforms.isEmpty
                  ? loadingPlatforms
                        ? const Center(
                            child: AppActivityIndicator(
                              size: 36,
                              strokeWidth: 4,
                            ),
                          )
                        : SearchFeedback(
                            localeCode: config.localeCode,
                            error: AppI18n.t(
                              config,
                              'startup.platforms_unavailable',
                            ),
                            onRetry: () => ref
                                .read(onlinePlatformsProvider.notifier)
                                .refresh(),
                          )
                  : showHotPanel
                  ? OnlineSearchHotPanel(
                      localeCode: config.localeCode,
                      leading: OnlineSearchBrowseEntries(
                        localeCode: config.localeCode,
                        platform: _selectedPlatformId,
                      ),
                      historyKeywords: _searchHistoryKeywords,
                      hotKeywords: _hotKeywords,
                      loadingHistory: _loadingSearchHistory,
                      loadingHot: _loadingHotKeywords,
                      onTapKeyword: _onTapSuggestedKeyword,
                      onClearHistory: () => unawaited(_clearSearchHistory()),
                    )
                  : showSuggestPanel
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: LayoutTokens.compactPageGutter,
                      ),
                      child: ValueListenableBuilder(
                        valueListenable: _suggestions,
                        builder: (context, suggestions, child) =>
                            OnlineSearchSuggestPanel(
                              loading: suggestions.loading,
                              suggestions: suggestions.keywords,
                              onTapKeyword: _onTapSuggestedKeyword,
                            ),
                      ),
                    )
                  : OnlineSearchResultPage(
                      localeCode: config.localeCode,
                      onRetry: () => unawaited(_search()),
                      onEditQuery: _editQuery,
                      loadMoreError: cacheKey == null
                          ? null
                          : _loadMoreErrorCache[cacheKey],
                      selectedType: _selectedType,
                      onTypeChanged: _onTypeChanged,
                      loadingPlatforms: loadingPlatforms,
                      platforms: platforms,
                      selectedPlatformId: _selectedPlatformId,
                      onPlatformChanged: _onPlatformChanged,
                      availableTypes: availableTypes,
                      loading: loading,
                      results: results,
                      songResults: songResults,
                      searchKeyword: effectiveKeyword,
                      comprehensiveResult: comprehensiveResult,
                      comprehensiveScrollController:
                          _comprehensiveScrollController,
                      error: error,
                      initialLoading: initialLoading,
                      likedSongKeys: const <String>{},
                      onTapItem: (type, item) => openSearchDetail(
                        context: context,
                        type: type,
                        item: item,
                        fallbackPlatformId: _selectedPlatformId,
                        platforms:
                            ref.read(onlinePlatformsProvider).value ??
                            const <OnlinePlatform>[],
                        localeCode: ref.read(appConfigProvider).localeCode,
                        onError: AppMessageService.showWarning,
                      ),
                      onTapSongItem: (song) => unawaited(_playSong(song)),
                      onLikeSongItem: _toggleSongLike,
                      onMoreSongItem: _showSongActions,
                      onMoreSection: _openMoreSection,
                      onLoadMore: _loadMore,
                      loadingMore: loadingMore,
                      hasMore: hasMore,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _suggestDebounce?.cancel();
    _searchFocusNode
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _suggestions.dispose();
    _searchController.dispose();
    _comprehensiveScrollController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final submission = ++_searchSubmission;
    final submittedText = _searchController.text;
    final resolved = _resolveSearchIntent();
    final config = ref.read(appConfigProvider);
    final keyword = resolved.keyword;
    if (keyword.isEmpty) {
      AppMessageService.showWarning(AppI18n.t(config, 'search.empty_keyword'));
      return;
    }
    final share = parseShareLink(keyword);
    if (share != null) {
      _cancelSuggestions();
      _searchFocusNode.unfocus();
      if (_showSuggestionPanel) {
        setState(() => _showSuggestionPanel = false);
      }
      final path = switch (share.resource) {
        ShareLinkResource.song => AppRoutes.songDetail,
        ShareLinkResource.album => AppRoutes.albumDetail,
        ShareLinkResource.playlist => AppRoutes.playlistDetail,
        ShareLinkResource.artist => AppRoutes.artistDetail,
        ShareLinkResource.ranking => AppRoutes.rankingDetail,
      };
      context.push(
        Uri(
          path: path,
          queryParameters: {'id': share.id, 'platform': share.platform},
        ).toString(),
      );
      return;
    }
    if (!ref.read(onlinePlatformsProvider).hasValue) {
      try {
        await ref.read(onlinePlatformsProvider.future);
      } catch (_) {
        return;
      }
      if (!mounted ||
          submission != _searchSubmission ||
          _searchController.text != submittedText) {
        return;
      }
    }
    if (!_ensureSelectedPlatformValid()) {
      AppMessageService.showWarning(AppI18n.t(config, 'search.no_platform'));
      return;
    }
    if (resolved.fillController) {
      _searchController.value = TextEditingValue(
        text: keyword,
        selection: TextSelection.collapsed(offset: keyword.length),
      );
    }
    _cancelSuggestions();
    _suggestionQuery = keyword;
    _searchFocusNode.unfocus();
    if (_showSuggestionPanel) {
      setState(() {
        _showSuggestionPanel = false;
      });
    }
    final searchType = _selectedType;
    final platformId = _selectedPlatformId;
    final cacheKey = _cacheKey(
      keyword: keyword,
      type: searchType,
      platformId: platformId,
    );
    if (_loadingCacheKeys.contains(cacheKey)) {
      return;
    }
    setState(() {
      _activeSearchKeyword = keyword;
      _loadingCacheKeys.add(cacheKey);
      _loadMoreRequests.remove(cacheKey);
      _touchSearchCacheKey(cacheKey);
      _pruneSearchCache();
      _searchErrorCache.remove(cacheKey);
      _loadMoreErrorCache.remove(cacheKey);
    });
    try {
      final repository = ref.read(onlineSearchRepositoryProvider);
      if (searchType == SearchType.comprehensive) {
        final result = await ref
            .read(onlineSearchRepositoryProvider)
            .comprehensiveSearch(keyword: keyword, platform: platformId);
        if (!mounted) {
          return;
        }
        _updateSearchCache(cacheKey, () {
          _comprehensiveResultCache[cacheKey] = result;
          _hasMoreCache[cacheKey] = false;
          _searchErrorCache.remove(cacheKey);
        });
        await _appendSearchHistory(keyword);
        return;
      }
      if (_usesSearchSongResults(searchType)) {
        final page = await _fetchSearchSongPage(
          type: searchType,
          keyword: keyword,
          platformId: platformId,
          pageIndex: 1,
        );
        if (!mounted) {
          return;
        }
        _updateSearchCache(cacheKey, () {
          _searchSongResultCache[cacheKey] = page.items;
          _nextPageCache[cacheKey] = page.pageIndex + 1;
          _hasMoreCache[cacheKey] = page.hasMore;
          _searchErrorCache.remove(cacheKey);
        });
        await _appendSearchHistory(keyword);
        return;
      }
      final page = await repository.searchMusic(
        keyword: keyword,
        platform: platformId,
        type: searchType.apiType,
        pageIndex: 1,
        pageSize: _searchPageSize,
      );
      if (!mounted) {
        return;
      }
      _updateSearchCache(cacheKey, () {
        _searchResultCache[cacheKey] = page.items;
        _nextPageCache[cacheKey] = page.pageIndex + 1;
        _hasMoreCache[cacheKey] = page.hasMore;
        _searchErrorCache.remove(cacheKey);
      });
      await _appendSearchHistory(keyword);
    } catch (error) {
      if (!mounted) {
        return;
      }
      if (!_hasCachedResult(cacheKey, searchType)) {
        _updateSearchCache(cacheKey, () {
          _searchErrorCache[cacheKey] = _searchFailureMessage(error);
        });
      }
    } finally {
      if (mounted) {
        _updateSearchCache(cacheKey, () {
          _loadingCacheKeys.remove(cacheKey);
          _pruneSearchCache();
        });
      }
    }
  }

  void _updateSearchCache(String cacheKey, VoidCallback update) {
    if (cacheKey == _currentCacheKey()) {
      setState(update);
    } else {
      update();
    }
  }

  _ResolvedSearchIntent _resolveSearchIntent() {
    final typed = _searchController.text.trim();
    if (typed.isNotEmpty) {
      return _ResolvedSearchIntent(keyword: typed, fillController: false);
    }
    final defaultEntry = ref
        .read(searchDefaultPlaceholderProvider)
        .currentEntry;
    final fallbackKeyword = defaultEntry?.key.trim() ?? '';
    return _ResolvedSearchIntent(
      keyword: fallbackKeyword,
      fillController: fallbackKeyword.isNotEmpty,
    );
  }

  Future<void> _searchIfKeywordPresent() async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty || _showSuggestionPanel) {
      return;
    }
    if (!_ensureSelectedPlatformValid()) {
      return;
    }
    final cacheKey = _cacheKey(
      keyword: keyword,
      type: _selectedType,
      platformId: _selectedPlatformId,
    );
    final hasCachedResult = _hasCachedResult(cacheKey, _selectedType);
    if (hasCachedResult || _loadingCacheKeys.contains(cacheKey)) {
      _touchSearchCacheKey(cacheKey);
      return;
    }
    await _search();
  }

  Future<void> _loadMore() async {
    if (_selectedType == SearchType.comprehensive) {
      return;
    }
    if (!_ensureSelectedPlatformValid()) {
      return;
    }
    final searchType = _selectedType;
    final platformId = _selectedPlatformId;
    final keyword = _effectiveSearchKeyword();
    final cacheKey = _currentCacheKey();
    if (keyword.isEmpty || cacheKey == null) {
      return;
    }
    if (_loadingCacheKeys.contains(cacheKey) ||
        _loadMoreRequests.containsKey(cacheKey) ||
        !(_hasMoreCache[cacheKey] ?? false)) {
      return;
    }
    final pageIndex = _nextPageCache[cacheKey] ?? 2;
    final request = Object();
    bool isCurrentRequest() =>
        mounted && _loadMoreRequests[cacheKey] == request;

    setState(() {
      _loadMoreRequests[cacheKey] = request;
      _touchSearchCacheKey(cacheKey);
      _loadMoreErrorCache.remove(cacheKey);
    });
    try {
      if (_usesSearchSongResults(searchType)) {
        final currentResults = _searchSongResultCache[cacheKey];
        if (currentResults == null || currentResults.isEmpty) {
          return;
        }
        final page = await _fetchSearchSongPage(
          type: searchType,
          keyword: keyword,
          platformId: platformId,
          pageIndex: pageIndex,
        );
        if (!isCurrentRequest()) {
          return;
        }
        _updateSearchCache(cacheKey, () {
          _searchSongResultCache[cacheKey] = <SearchSongInfo>[
            ...currentResults,
            ...page.items,
          ];
          _nextPageCache[cacheKey] = page.pageIndex + 1;
          _hasMoreCache[cacheKey] = page.hasMore;
        });
        return;
      }
      final currentResults = _searchResultCache[cacheKey];
      if (currentResults == null || currentResults.isEmpty) {
        return;
      }
      final page = await ref
          .read(onlineSearchRepositoryProvider)
          .searchMusic(
            keyword: keyword,
            platform: platformId,
            type: searchType.apiType,
            pageIndex: pageIndex,
            pageSize: _searchPageSize,
          );
      if (!isCurrentRequest()) {
        return;
      }
      _updateSearchCache(cacheKey, () {
        _searchResultCache[cacheKey] = <Map<String, dynamic>>[
          ...currentResults,
          ...page.items,
        ];
        _nextPageCache[cacheKey] = page.pageIndex + 1;
        _hasMoreCache[cacheKey] = page.hasMore;
      });
    } catch (error) {
      if (isCurrentRequest()) {
        _updateSearchCache(cacheKey, () {
          _loadMoreErrorCache[cacheKey] = _searchFailureMessage(error);
        });
      }
    } finally {
      if (isCurrentRequest()) {
        _updateSearchCache(cacheKey, () {
          _loadMoreRequests.remove(cacheKey);
          _pruneSearchCache();
        });
      }
    }
  }

  Future<OnlineSearchPageResult<SearchSongInfo>> _fetchSearchSongPage({
    required SearchType type,
    required String keyword,
    required String platformId,
    required int pageIndex,
  }) {
    final repository = ref.read(onlineSearchRepositoryProvider);
    if (type == SearchType.lyric) {
      return repository.searchLyricSong(
        keyword: keyword,
        platform: platformId,
        pageIndex: pageIndex,
        pageSize: _searchPageSize,
      );
    }
    return repository.searchSongs(
      keyword: keyword,
      platform: platformId,
      pageIndex: pageIndex,
      pageSize: _searchPageSize,
    );
  }

  Future<void> _loadSearchHistory() async {
    try {
      final keywords = await ref
          .read(onlineSearchRepositoryProvider)
          .getSearchHistory();
      if (!mounted) {
        return;
      }
      setState(() {
        _searchHistoryKeywords = keywords;
        _loadingSearchHistory = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _loadingSearchHistory = false);
    }
  }

  Future<void> _appendSearchHistory(String keyword) async {
    final next = await ref
        .read(onlineSearchRepositoryProvider)
        .saveSearchKeyword(keyword);
    if (!mounted) {
      return;
    }
    if (_effectiveSearchKeyword().isEmpty) {
      setState(() => _searchHistoryKeywords = next);
    } else {
      _searchHistoryKeywords = next;
    }
  }

  Future<void> _clearSearchHistory() async {
    await ref.read(onlineSearchRepositoryProvider).clearSearchHistory();
    if (!mounted) {
      return;
    }
    setState(() => _searchHistoryKeywords = const <String>[]);
  }

  Future<void> _loadHotKeywords() async {
    final platformId = _firstPlatformIdSupportingFeature(
      PlatformFeatureSupportFlag.getSearchHotkey,
    );
    if (platformId == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _hotKeywords = _defaultHotKeywords;
        _loadingHotKeywords = false;
      });
      return;
    }
    final cached = ref
        .read(searchHotKeywordsCacheProvider.notifier)
        .getCached(platformId);
    if (cached != null && cached.keywords.isNotEmpty && mounted) {
      setState(() {
        _hotKeywords = cached.keywords;
        _loadingHotKeywords = false;
      });
    }
    try {
      final hot = await ref
          .read(searchHotKeywordsCacheProvider.notifier)
          .ensureKeywords(platformId);
      if (!mounted) {
        return;
      }
      setState(() {
        _hotKeywords = hot;
        _loadingHotKeywords = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _hotKeywords = _defaultHotKeywords;
        _loadingHotKeywords = false;
      });
    }
  }

  bool _shouldReloadHotKeywordsAfterPlatformLoad() {
    return !_loadingHotKeywords &&
        (_hotKeywords.isEmpty || _isDefaultHotKeywords(_hotKeywords));
  }

  bool _hasHotKeywordPlatform(List<OnlinePlatform>? platforms) {
    if (platforms == null || platforms.isEmpty) {
      return false;
    }
    return platforms.any(
      (platform) =>
          platform.available &&
          platform.supports(PlatformFeatureSupportFlag.getSearchHotkey),
    );
  }

  bool _isDefaultHotKeywords(List<String> values) {
    if (values.length != _defaultHotKeywords.length) {
      return false;
    }
    for (var index = 0; index < values.length; index++) {
      if (values[index] != _defaultHotKeywords[index]) {
        return false;
      }
    }
    return true;
  }

  void _onSearchChanged(String value) {
    final keyword = value.trim();
    final wasEmpty = _suggestionQuery.isEmpty;
    _suggestionQuery = keyword;
    if (parseShareLink(keyword) != null) {
      _cancelSuggestions();
      if (_showSuggestionPanel) setState(() => _showSuggestionPanel = false);
      return;
    }
    if (keyword.isNotEmpty) {
      if (!_showSuggestionPanel || wasEmpty) {
        setState(() => _showSuggestionPanel = true);
      }
      _scheduleLoadSuggestions(keyword);
      return;
    }
    _cancelSuggestions();
    setState(() {
      _showSuggestionPanel = false;
      if (_activeSearchKeyword.isNotEmpty) {
        _activeSearchKeyword = '';
      }
    });
  }

  void _onSearchFocusChanged() {
    if (!mounted) {
      return;
    }
    final focused = _searchFocusNode.hasFocus;
    if (focused) {
      _frozenPlaceholderEntry = ref
          .read(searchDefaultPlaceholderProvider)
          .currentEntry;
    } else {
      _frozenPlaceholderEntry = null;
    }
    final current = _searchController.text.trim();
    final isShareLink = focused && parseShareLink(current) != null;
    final shouldShowSuggestion =
        focused && !isShareLink && !_showSuggestionPanel;
    setState(() {
      if (shouldShowSuggestion) {
        _showSuggestionPanel = true;
      }
    });
    if (_searchFocusNode.hasFocus) {
      if (current.isNotEmpty && !isShareLink) {
        _scheduleLoadSuggestions(current);
      }
      return;
    }
    _suggestDebounce?.cancel();
  }

  Future<void> _onTapSuggestedKeyword(String keyword) async {
    final normalized = keyword.trim();
    if (normalized.isEmpty) {
      return;
    }
    _searchController.value = TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: normalized.length),
    );
    await _search();
  }

  void _cancelSuggestions() {
    _suggestDebounce?.cancel();
    _suggestionRevision += 1;
    _suggestions.value = (loading: false, keywords: const <String>[]);
  }

  void _scheduleLoadSuggestions(String keyword) {
    _suggestDebounce?.cancel();
    final revision = ++_suggestionRevision;
    _suggestDebounce = Timer(const Duration(milliseconds: 280), () {
      unawaited(_loadSearchSuggestions(keyword, revision));
    });
  }

  Future<void> _loadSearchSuggestions(String keyword, int revision) async {
    final query = keyword.trim();
    if (query.isEmpty) {
      return;
    }
    if (!mounted || revision != _suggestionRevision) {
      return;
    }
    _suggestions.value = (loading: true, keywords: _suggestions.value.keywords);
    var suggested = const <String>[];
    final suggestPlatformId = _firstPlatformIdSupportingFeature(
      PlatformFeatureSupportFlag.getSearchSuggest,
    );
    if (suggestPlatformId != null) {
      try {
        suggested = await ref
            .read(onlineSearchRepositoryProvider)
            .fetchSearchSuggestions(
              keyword: query,
              platform: suggestPlatformId,
            );
      } catch (_) {
        suggested = const <String>[];
      }
    }
    if (!mounted || revision != _suggestionRevision) {
      return;
    }
    if (_searchController.text.trim() != query) {
      return;
    }
    final local = _localSuggestions(query);
    final merged = <String>[...suggested, ...local];
    final deduped = <String>[];
    for (final item in merged) {
      final trimmed = item.trim();
      if (trimmed.isEmpty || deduped.contains(trimmed)) {
        continue;
      }
      deduped.add(trimmed);
    }
    _suggestions.value = (
      loading: false,
      keywords: deduped.take(18).toList(growable: false),
    );
  }

  List<String> _localSuggestions(String keyword) {
    final query = keyword.toLowerCase();
    final source = <String>[..._searchHistoryKeywords, ..._hotKeywords];
    return source
        .where((value) => value.toLowerCase().contains(query))
        .toList(growable: false);
  }

  void _showSongActions(SongInfo song) {
    final platform = resolveSearchSongPlatform(song, _selectedPlatformId);
    final artists = song.artists;
    final albumId = song.album?.id.trim() ?? '';
    final albumTitle = song.album?.name.trim() ?? '';
    final config = ref.read(appConfigProvider);
    final platforms =
        ref.read(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    final canViewAlbum =
        hasValidAlbumId(albumId) &&
        platformSupportsAlbumDetail(platformId: platform, platforms: platforms);
    final artistActionLabel =
        platformSupportsArtistDetail(platformId: platform, platforms: platforms)
        ? songArtistActionLabel(artists, localeCode: config.localeCode)
        : null;
    final canViewComment = platformSupportsComments(
      platformId: platform,
      platforms: platforms,
    );
    final qualities = buildDownloadQualityOptions(
      links: song.links,
      qualityDescriptions: _platformQualityDescriptions(platform, platforms),
    );
    final coverUrl = resolveSongCoverUrl(
      baseUrl: config.apiBaseUrl,
      token: config.authToken ?? '',
      platforms: platforms,
      platformId: platform,
      songId: song.id,
      cover: song.cover,
      size: 300,
    );
    showSearchSongActions(
      context: context,
      song: song,
      coverUrl: coverUrl.isEmpty ? null : coverUrl,
      hasMv: song.hasMv,
      sourceLabel: AppI18n.format(config, 'song.source', <String, String>{
        'platform': resolvePlatformLabel(platform, platforms: platforms),
      }),
      onPlay: () => unawaited(_playSong(song)),
      onPlayNext: () => unawaited(_queuePlayNext(song)),
      onAddToPlaylist: () => unawaited(_appendToQueue(song)),
      onDownload: platform.trim().toLowerCase() == 'local' || qualities.isEmpty
          ? null
          : () => unawaited(
              _downloadSongFromSearch(
                song: song,
                artworkUrl: coverUrl.isEmpty ? null : coverUrl,
                qualities: qualities,
              ),
            ),
      onAddToUserPlaylist: () => unawaited(_addToUserPlaylist(song)),
      onWatchMv: () => openSearchSongMvDetail(
        context: context,
        song: song,
        fallbackPlatformId: _selectedPlatformId,
        localeCode: config.localeCode,
        onError: AppMessageService.showWarning,
      ),
      onViewDetail:
          canOpenSongDetail(
            songId: song.id,
            platformId: platform,
            platforms: platforms,
          )
          ? () => openSongDetailPage(
              context: context,
              songId: song.id,
              platformId: platform,
              title: song.title,
            )
          : null,
      onViewComment: canViewComment ? () => _openCommentPage(song) : null,
      onViewSheetMusic:
          canListSongSheetMusic(
            songId: song.id,
            platformId: platform,
            platforms: platforms,
          )
          ? () => openSongSheetMusicPage(
              context: context,
              songId: song.id,
              platformId: platform,
              title: song.title,
            )
          : null,
      albumActionLabel: canViewAlbum
          ? AppI18n.t(config, 'player.action.view_album')
          : null,
      onViewAlbum: canViewAlbum
          ? () => _openAlbumDetail(
              albumId: albumId,
              platformId: platform,
              albumTitle: albumTitle,
            )
          : null,
      artistActionLabel: artistActionLabel,
      onViewArtists: artistActionLabel == null
          ? null
          : () => unawaited(
              openSongArtistSelection(
                context: context,
                platformId: platform,
                artists: artists,
                onError: AppMessageService.showWarning,
              ),
            ),
      onCopySongName: () => unawaited(
        copySearchSongName(
          song: song,
          localeCode: config.localeCode,
          onError: AppMessageService.showWarning,
          onSuccess: AppMessageService.showSuccess,
        ),
      ),
      onCopySongShareLink: () => unawaited(
        copySearchSongShareLink(
          song: song,
          fallbackPlatformId: _selectedPlatformId,
          localeCode: config.localeCode,
          onError: AppMessageService.showWarning,
          onSuccess: AppMessageService.showSuccess,
        ),
      ),
      onSearchSameName: () => unawaited(
        searchBySameSongName(
          song: song,
          controller: _searchController,
          onSearch: _search,
          localeCode: config.localeCode,
          onError: AppMessageService.showWarning,
        ),
      ),
      onCopySongId: () => unawaited(
        copySearchSongId(
          song: song,
          localeCode: config.localeCode,
          onError: AppMessageService.showWarning,
          onSuccess: AppMessageService.showSuccess,
        ),
      ),
    );
  }

  Future<void> _downloadSongFromSearch({
    required SongInfo song,
    required String? artworkUrl,
    required List<PlayerQualityOption> qualities,
  }) async {
    final platform = resolveSearchSongPlatform(song, _selectedPlatformId);
    final config = ref.read(appConfigProvider);
    final selected = await showDownloadQualitySheet(
      context: context,
      qualities: qualities,
      selectedQualityName: qualities.first.name,
    );
    if (selected == null) {
      return;
    }
    try {
      await ref
          .read(downloadControllerProvider.notifier)
          .enqueue(
            title: song.title,
            quality: DownloadTaskQuality(
              label: selected.name,
              bitrate: selected.quality.toDouble(),
              fileExtension: selected.format.trim().toLowerCase(),
            ),
            songId: song.id,
            platform: platform,
            artist: song.artist,
            album: song.album?.name,
            artworkUrl: artworkUrl,
          );
      AppMessageService.showSuccess(
        AppI18n.format(config, 'player.download.added', <String, String>{
          'title': song.title,
        }),
      );
    } catch (_) {
      AppMessageService.showError(AppI18n.t(config, 'player.download.failed'));
    }
  }

  Map<String, String> _platformQualityDescriptions(
    String platformId,
    List<OnlinePlatform> platforms,
  ) {
    for (final platform in platforms) {
      if (platform.id == platformId) {
        return platform.qualities;
      }
    }
    return const <String, String>{};
  }

  Future<void> _toggleSongLike(SongInfo song) async {
    final songId = song.id;
    final platform = resolveSearchSongPlatform(song, _selectedPlatformId);
    final liked = ref.read(
      favoriteSongStatusProvider.select(
        (state) => state.songKeys.contains('$songId|$platform'),
      ),
    );
    try {
      await ref
          .read(onlineControllerProvider.notifier)
          .toggleSongFavorite(songId: songId, platform: platform, like: !liked);
    } catch (error) {
      _showErrorMessage('$error');
    }
  }

  void _openAlbumDetail({
    required String albumId,
    required String platformId,
    required String albumTitle,
  }) {
    final uri = Uri(
      path: AppRoutes.albumDetail,
      queryParameters: <String, String>{
        'id': albumId,
        'platform': platformId,
        'title': albumTitle.isEmpty
            ? AppI18n.t(ref.read(appConfigProvider), 'album.fallback_title')
            : albumTitle,
      },
    );
    context.push(uri.toString());
  }

  void _openCommentPage(SongInfo song) {
    final id = song.id.trim();
    if (id.isEmpty) {
      AppMessageService.showWarning(
        AppI18n.t(ref.read(appConfigProvider), 'search.invalid_song'),
      );
      return;
    }
    final platform = resolveSearchSongPlatform(song, _selectedPlatformId);
    if (!_platformSupportsFeature(
      platformId: platform,
      featureFlag: PlatformFeatureSupportFlag.getCommentList,
    )) {
      AppMessageService.showWarning(
        AppI18n.t(ref.read(appConfigProvider), 'search.comment_unsupported'),
      );
      return;
    }
    final uri = Uri(
      path: AppRoutes.onlineComments,
      queryParameters: <String, String>{
        'id': id,
        'resource_type': 'song',
        'platform': platform,
        'title': song.title,
      },
    );
    context.push(uri.toString());
  }

  Future<void> _playSong(SongInfo song) async {
    try {
      final track = await _buildPlayerTrack(song);
      await ref
          .read(playerControllerProvider.notifier)
          .insertNextAndPlay(track);
    } catch (error) {
      _showErrorMessage('$error');
    }
  }

  Future<void> _queuePlayNext(SongInfo song) async {
    try {
      final track = await _buildPlayerTrack(song);
      await ref.read(playerControllerProvider.notifier).insertNextTrack(track);
      AppMessageService.showSuccess(
        AppI18n.t(ref.read(appConfigProvider), 'search.queue.next_added'),
      );
    } catch (error) {
      _showErrorMessage('$error');
    }
  }

  Future<void> _appendToQueue(SongInfo song) async {
    try {
      final track = await _buildPlayerTrack(song);
      await ref.read(playerControllerProvider.notifier).appendTrack(track);
      AppMessageService.showSuccess(
        AppI18n.t(ref.read(appConfigProvider), 'search.queue.appended'),
      );
    } catch (error) {
      _showErrorMessage('$error');
    }
  }

  Future<void> _addToUserPlaylist(SongInfo song) async {
    final id = _safeValue(song.id);
    if (id == '-') {
      AppMessageService.showWarning(
        AppI18n.t(ref.read(appConfigProvider), 'search.invalid_song'),
      );
      return;
    }
    await addSingleSongToUserPlaylist(
      context: context,
      ref: ref,
      song: IdPlatformInfo(
        id: id,
        platform: resolveSearchSongPlatform(song, _selectedPlatformId),
      ),
    );
  }

  Future<PlayerTrack> _buildPlayerTrack(SongInfo song) async {
    final id = _safeValue(song.id);
    final platform = resolveSearchSongPlatform(song, _selectedPlatformId);
    if (id == '-') {
      throw StateError(
        AppI18n.t(ref.read(appConfigProvider), 'search.invalid_song'),
      );
    }
    return PlayerTrack(
      id: id,
      title: _safeValue(song.name),
      links: song.links,
      artist: song.artist,
      album: song.album?.name.trim().isEmpty ?? true ? null : song.album?.name,
      albumId: song.album?.id.trim().isEmpty ?? true ? null : song.album?.id,
      artists: song.artists,
      mvId: song.mvId,
      artworkUrl: () {
        final config = ref.read(appConfigProvider);
        final platforms =
            ref.read(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
        final resolved = resolveSongCoverUrl(
          baseUrl: config.apiBaseUrl,
          token: config.authToken ?? '',
          platforms: platforms,
          platformId: platform,
          songId: id,
          cover: song.cover,
          size: maxCoverSize,
        );
        return resolved.isEmpty ? null : resolved;
      }(),
      platform: platform,
      duration: song.duration > 0 ? Duration(seconds: song.duration) : null,
    );
  }

  String _safeValue(String value) {
    final text = value.trim();
    if (text.isEmpty) {
      return '-';
    }
    return text;
  }

  void _showErrorMessage(String message) =>
      AppMessageService.showError(message);

  String _cacheKey({
    required String keyword,
    required SearchType type,
    required String platformId,
  }) {
    return '${keyword.toLowerCase()}|${type.apiType}|$platformId';
  }

  String _searchFailureMessage(Object error) {
    final locale = ref.read(appConfigProvider).localeCode;
    return error is DioException && error.type != DioExceptionType.unknown
        ? (NetworkErrorMessage.resolve(error, localeCode: locale) ??
              AppI18n.tByLocaleCode(locale, 'search.failed'))
        : AppI18n.tByLocaleCode(locale, 'search.failed');
  }

  void _editQuery() {
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _searchController.text.length,
    );
    _searchFocusNode.requestFocus();
    setState(() => _showSuggestionPanel = true);
  }

  bool _hasCachedResult(String cacheKey, SearchType type) {
    if (type == SearchType.comprehensive) {
      return _comprehensiveResultCache.containsKey(cacheKey);
    }
    if (_usesSearchSongResults(type)) {
      return _searchSongResultCache.containsKey(cacheKey);
    }
    return _searchResultCache.containsKey(cacheKey);
  }

  void _touchSearchCacheKey(String key) {
    _recentSearchKeys
      ..remove(key)
      ..add(key);
  }

  void _pruneSearchCache() {
    if (_recentSearchKeys.length <= _searchCacheCapacity) return;
    final visibleKey = _currentCacheKey();
    for (final key in _recentSearchKeys.toList()) {
      if (_recentSearchKeys.length <= _searchCacheCapacity) break;
      if (key == visibleKey ||
          _loadingCacheKeys.contains(key) ||
          _loadMoreRequests.containsKey(key)) {
        continue;
      }
      _recentSearchKeys.remove(key);
      _searchResultCache.remove(key);
      _searchSongResultCache.remove(key);
      _comprehensiveResultCache.remove(key);
      _searchErrorCache.remove(key);
      _loadMoreErrorCache.remove(key);
      _nextPageCache.remove(key);
      _hasMoreCache.remove(key);
    }
  }

  bool _usesSearchSongResults(SearchType type) {
    return type == SearchType.song || type == SearchType.lyric;
  }

  String? _currentCacheKey() {
    final keyword = _effectiveSearchKeyword();
    if (keyword.isEmpty) {
      return null;
    }
    return _cacheKey(
      keyword: keyword,
      type: _selectedType,
      platformId: _selectedPlatformId,
    );
  }

  String _effectiveSearchKeyword() {
    final typed = _searchController.text.trim();
    if (typed.isNotEmpty) {
      return typed;
    }
    return _activeSearchKeyword;
  }

  List<SearchPlatform> _resolvePlatforms(
    AsyncValue<List<OnlinePlatform>> platformsAsync,
  ) {
    return (platformsAsync.value ?? const <OnlinePlatform>[])
        .where(
          (platform) =>
              platform.available &&
              SearchType.values.any(
                (type) => platform.supports(type.requiredPlatformFeatureFlag),
              ),
        )
        .map(SearchPlatform.fromOnlinePlatform)
        .toList(growable: false);
  }

  void _syncSelectedPlatform(List<SearchPlatform> platforms) {
    if (platforms.isEmpty) return;
    final platform =
        platforms.where((p) => p.id == _selectedPlatformId).firstOrNull ??
        platforms
            .where((p) => p.supports(_selectedType.requiredPlatformFeatureFlag))
            .firstOrNull ??
        platforms.first;
    final type = platform.supports(_selectedType.requiredPlatformFeatureFlag)
        ? _selectedType
        : _preferredSearchTypeForPlatforms([platform]);
    if (_selectedPlatformId == platform.id && _selectedType == type) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedPlatformId = platform.id;
        _selectedType = type;
      });
      unawaited(_searchIfKeywordPresent());
    });
  }

  void _onTypeChanged(SearchType type) {
    _sourceChosen = true;
    setState(() {
      _selectedType = type;
      _ensureSelectedPlatformValid(rebuild: false);
    });
    unawaited(_searchIfKeywordPresent());
  }

  Future<void> _restorePreferredPlatform() async {
    if (widget.initialKeyword?.trim().isNotEmpty ?? false) return;
    try {
      final server = ref.read(appConfigProvider).apiBaseUrl;
      final saved = await ref
          .read(searchHistoryDataSourceProvider)
          .preferredPlatform(server);
      if (saved == null || !mounted) return;
      final platforms = await ref.read(onlinePlatformsProvider.future);
      if (!mounted || _sourceChosen || _effectiveSearchKeyword().isNotEmpty) {
        return;
      }
      final selected = platforms
          .where(
            (p) =>
                p.id == saved &&
                p.available &&
                SearchType.values.any(
                  (type) => p.supports(type.requiredPlatformFeatureFlag),
                ),
          )
          .firstOrNull;
      if (selected == null) return;
      setState(() {
        _selectedPlatformId = saved;
        if (!selected.supports(_selectedType.requiredPlatformFeatureFlag)) {
          _selectedType = _preferredSearchTypeForPlatforms([
            SearchPlatform.fromOnlinePlatform(selected),
          ]);
        }
      });
      await _loadHotKeywords();
    } catch (_) {
      // The platform state owns loading and retry; preferences are optional.
    }
  }

  void _onPlatformChanged(String platformId) {
    _sourceChosen = true;
    unawaited(
      ref
          .read(searchHistoryDataSourceProvider)
          .savePreferredPlatform(
            ref.read(appConfigProvider).apiBaseUrl,
            platformId,
          ),
    );
    setState(() {
      _selectedPlatformId = platformId;
      _loadingHotKeywords = true;
    });
    unawaited(_loadHotKeywords());
    unawaited(_searchIfKeywordPresent());
  }

  List<OnlinePlatform> _featureFilteredPlatforms({
    required List<OnlinePlatform>? allPlatforms,
    required SearchType type,
  }) {
    if (allPlatforms == null || allPlatforms.isEmpty) {
      return const <OnlinePlatform>[];
    }
    final requiredFeature = type.requiredPlatformFeatureFlag;
    return allPlatforms
        .where(
          (platform) =>
              platform.available && platform.supports(requiredFeature),
        )
        .toList(growable: false);
  }

  List<SearchType> _availableSearchTypes(List<SearchPlatform> platforms) {
    const ordered = <SearchType>[
      SearchType.comprehensive,
      SearchType.song,
      SearchType.playlist,
      SearchType.album,
      SearchType.audiobook,
      SearchType.artist,
      SearchType.video,
      SearchType.lyric,
    ];
    if (platforms.isEmpty) {
      return const <SearchType>[];
    }
    final selectedPlatform = platforms.where(
      (platform) => platform.id == _selectedPlatformId,
    );
    final platform = selectedPlatform.isEmpty
        ? platforms.first
        : selectedPlatform.first;
    return ordered
        .where((type) => platform.supports(type.requiredPlatformFeatureFlag))
        .toList(growable: false);
  }

  SearchType _preferredSearchTypeForPlatforms(List<SearchPlatform> platforms) {
    final availableTypes = _availableSearchTypes(platforms);
    if (availableTypes.contains(SearchType.comprehensive)) {
      return SearchType.comprehensive;
    }
    if (availableTypes.contains(SearchType.song)) {
      return SearchType.song;
    }
    return availableTypes.isEmpty ? SearchType.song : availableTypes.first;
  }

  void _openMoreSection(SearchType type) {
    setState(() {
      _selectedType = type;
      _ensureSelectedPlatformValid(rebuild: false);
    });
    unawaited(_searchIfKeywordPresent());
  }

  bool _ensureSelectedPlatformValid({bool rebuild = true}) {
    final allPlatforms = ref.read(onlinePlatformsProvider).value;
    if (allPlatforms == null) {
      return false;
    }
    final filtered = _featureFilteredPlatforms(
      allPlatforms: allPlatforms,
      type: _selectedType,
    );
    if (filtered.isEmpty) {
      return false;
    }
    final exists = filtered.any(
      (platform) => platform.id == _selectedPlatformId,
    );
    if (exists) {
      return true;
    }
    final fallbackId = filtered.first.id;
    if (fallbackId == _selectedPlatformId) {
      return true;
    }
    if (rebuild && mounted) {
      setState(() => _selectedPlatformId = fallbackId);
    } else {
      _selectedPlatformId = fallbackId;
    }
    return true;
  }

  bool _platformSupportsFeature({
    required String platformId,
    required BigInt featureFlag,
  }) {
    final allPlatforms = ref.read(onlinePlatformsProvider).value;
    if (allPlatforms == null || allPlatforms.isEmpty) {
      return false;
    }
    for (final platform in allPlatforms) {
      if (platform.id != platformId) {
        continue;
      }
      return platform.available && platform.supports(featureFlag);
    }
    return false;
  }

  String? _firstPlatformIdSupportingFeature(BigInt featureFlag) {
    final allPlatforms = ref.read(onlinePlatformsProvider).value;
    if (allPlatforms == null || allPlatforms.isEmpty) {
      return null;
    }
    for (final platform in allPlatforms) {
      if (platform.available && platform.supports(featureFlag)) {
        return platform.id;
      }
    }
    return null;
  }
}

class _ResolvedSearchIntent {
  const _ResolvedSearchIntent({
    required this.keyword,
    required this.fillController,
  });

  final String keyword;
  final bool fillController;
}

class _SearchHeader extends ConsumerWidget {
  const _SearchHeader({
    required this.config,
    required this.onBack,
    required this.controller,
    required this.freezePlaceholder,
    required this.onSubmit,
    required this.onChanged,
    required this.onSearch,
    this.frozenPlaceholderEntry,
    this.focusNode,
  });

  final AppConfigState config;
  final VoidCallback onBack;
  final TextEditingController controller;
  final bool freezePlaceholder;
  final SearchDefaultEntry? frozenPlaceholderEntry;
  final Future<void> Function() onSubmit;
  final ValueChanged<String> onChanged;
  final Future<void> Function() onSearch;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final placeholder = freezePlaceholder
        ? (
            primary: frozenPlaceholderEntry?.key.trim() ?? '',
            secondary: frozenPlaceholderEntry?.description.trim() ?? '',
          )
        : ref.watch(
            searchDefaultPlaceholderProvider.select((state) {
              final entry = state.currentEntry;
              return (
                primary: entry?.key.trim() ?? '',
                secondary: entry?.description.trim() ?? '',
              );
            }),
          );
    return Row(
      children: <Widget>[
        AppBackButton(onPressed: onBack),
        Expanded(
          child: SearchTopBox(
            controller: controller,
            placeholderPrimary: placeholder.primary.isEmpty
                ? AppI18n.t(config, 'home.search')
                : placeholder.primary,
            placeholderSecondary: placeholder.secondary.isEmpty
                ? null
                : placeholder.secondary,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmit: onSubmit,
          ),
        ),
        const SizedBox(width: 8),
        AppIconButton(
          tooltip: AppI18n.t(config, 'home.search'),
          style: IconButton.styleFrom(
            backgroundColor: AppSearchField.materialFillColorFor(context),
            foregroundColor: theme.colorScheme.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                AppSearchField.radiusFor(context),
              ),
            ),
          ),
          onPressed: () => unawaited(onSearch()),
          icon: const AppSkinIcon(role: AppSkinIconRole.searchSubmit, size: 20),
        ),
      ],
    );
  }
}
