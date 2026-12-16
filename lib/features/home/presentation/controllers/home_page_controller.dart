import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../shared/utils/in_flight_request_cache.dart';
import '../../../online/domain/entities/online_platform.dart';
import '../../../online/presentation/providers/online_providers.dart';
import '../../data/providers/home_page_providers.dart';
import '../../domain/entities/home_page_result.dart';
import '../../domain/entities/home_page_section.dart';
import '../../domain/entities/home_page_state.dart';
import '../providers/home_page_providers.dart';

class HomePageController extends Notifier<HomePageState> {
  InFlightRequestCache<String, HomePageResult> _requests =
      InFlightRequestCache<String, HomePageResult>();
  final Map<HomePageKind, int> _requestVersions = <HomePageKind, int>{
    HomePageKind.recommend: 0,
    HomePageKind.discover: 0,
  };
  // 首页会话内按页签和平台保留内容快照，切换平台时恢复原分页进度。
  final Map<HomePageKind, Map<String, HomeContentState>> _platformContents =
      <HomePageKind, Map<String, HomeContentState>>{
        HomePageKind.recommend: <String, HomeContentState>{},
        HomePageKind.discover: <String, HomeContentState>{},
      };
  Future<void>? _initializing;
  bool _initialized = false;
  int _generation = 0;

  @override
  HomePageState build() {
    ref.watch(authSessionRevisionProvider);
    ref.watch(appConfigProvider.select((config) => config.apiBaseUrl));
    _generation++;
    _initialized = false;
    _initializing = null;
    _requests = InFlightRequestCache<String, HomePageResult>();
    for (final page in HomePageKind.values) {
      _platformContents[page]?.clear();
      _nextRequestVersion(page);
    }
    ref.listen(onlinePlatformsProvider, (previous, next) {
      final platforms = next.value;
      if (platforms == null || platforms.isEmpty) return;
      if (_initialized || _initializing != null) {
        state = state.copyWith(platforms: platforms, clearPlatformError: true);
        if (_initialized) unawaited(_reconcilePlatformSelection());
      } else if (state.platformErrorMessage != null) {
        unawaited(initialize());
      }
    });
    return HomePageState.initial;
  }

  Future<void> initialize() => _ensureInitialized();

  Future<void> _ensureInitialized({bool forceRefreshPlatforms = false}) {
    if (_initialized) {
      return Future<void>.value();
    }
    final current = _initializing;
    if (current != null) {
      return current;
    }
    final future = _initialize(forceRefreshPlatforms: forceRefreshPlatforms);
    _initializing = future;
    return future;
  }

  Future<void> _initialize({required bool forceRefreshPlatforms}) async {
    final generation = _generation;
    try {
      final platforms = await _resolvePlatforms(
        forceRefresh: forceRefreshPlatforms,
      );
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(platforms: platforms, clearPlatformError: true);
      final availablePages = state.availablePages;
      if (availablePages.isEmpty) {
        throw StateError('No home page platform available');
      }
      final page = availablePages.contains(HomePageKind.recommend)
          ? HomePageKind.recommend
          : availablePages.first;
      final platformId = state.platformsFor(page).first.id;
      state = state.copyWith(selectedPage: page);
      await _loadFirstPage(page, platformId, clearContent: true);
      if (!ref.mounted || generation != _generation) return;
      _initialized = state.platformErrorMessage == null;
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(platformErrorMessage: '$error');
    } finally {
      if (ref.mounted && generation == _generation) {
        _initializing = null;
        if (_initialized) unawaited(_reconcilePlatformSelection());
      }
    }
  }

  Future<void> _reconcilePlatformSelection() async {
    final pages = state.availablePages;
    if (pages.isEmpty) {
      state = state.copyWith(
        platformErrorMessage: 'No home page platform available',
      );
      return;
    }
    if (!pages.contains(state.selectedPage)) {
      await selectPage(pages.first);
      return;
    }
    final supported = state.platformsFor(state.selectedPage);
    final selected = state.contentFor(state.selectedPage).selectedPlatformId;
    if (!supported.any((platform) => platform.id == selected)) {
      await selectPlatform(supported.first.id);
    }
  }

  Future<void> retryPlatforms() async {
    _initialized = false;
    state = state.copyWith(clearPlatformError: true);
    await _ensureInitialized(forceRefreshPlatforms: true);
  }

  Future<void> selectPage(HomePageKind page) async {
    if (page == state.selectedPage || !state.availablePages.contains(page)) {
      return;
    }
    final source = state.contentFor(state.selectedPage);
    final target = state.contentFor(page);
    final supportedPlatforms = state.platformsFor(page);
    if (supportedPlatforms.isEmpty) {
      return;
    }
    final platformId = _resolveTargetPlatformId(
      sourcePlatformId: source.selectedPlatformId,
      targetPlatformId: target.selectedPlatformId,
      supportedPlatforms: supportedPlatforms,
    );
    state = state.copyWith(selectedPage: page);
    if (target.initialized && target.selectedPlatformId == platformId) {
      return;
    }
    await _selectContentPlatform(page, platformId);
  }

  Future<void> selectPlatform(String platformId) async {
    final normalized = platformId.trim();
    final page = state.selectedPage;
    final content = state.contentFor(page);
    if (normalized.isEmpty ||
        normalized == content.selectedPlatformId ||
        !state
            .platformsFor(page)
            .any((platform) => platform.id == normalized)) {
      return;
    }
    await _selectContentPlatform(page, normalized);
  }

  Future<void> retry() async {
    final page = state.selectedPage;
    final platformId = state.contentFor(page).selectedPlatformId;
    if (platformId == null || platformId.isEmpty) {
      return;
    }
    await _loadFirstPage(page, platformId, clearContent: true);
  }

  Future<String?> refresh() async {
    final page = state.selectedPage;
    final content = state.contentFor(page);
    final platformId = content.selectedPlatformId;
    if (platformId == null ||
        platformId.isEmpty ||
        content.loading ||
        content.refreshing) {
      return null;
    }
    final requestVersion = _nextRequestVersion(page);
    _replaceContent(
      page,
      content.copyWith(
        refreshing: true,
        loadingMore: false,
        clearLoadMoreError: true,
      ),
    );
    try {
      final result = await _fetchPage(page, platformId, 1);
      if (!_canCommit(page, platformId, requestVersion)) {
        return null;
      }
      _replaceContent(
        page,
        state
            .contentFor(page)
            .copyWith(
              initialized: true,
              loading: false,
              refreshing: false,
              loadingMore: false,
              sections: result.sections,
              hasMore: page == HomePageKind.recommend && result.hasMore,
              nextPageIndex: 2,
              lastId: result.lastId,
              clearLastId: result.lastId == null,
              clearError: true,
              clearLoadMoreError: true,
            ),
      );
      return null;
    } catch (error) {
      if (!_canCommit(page, platformId, requestVersion)) {
        return null;
      }
      _replaceContent(page, state.contentFor(page).copyWith(refreshing: false));
      return '$error';
    }
  }

  Future<String?> refreshRecommendations() async {
    const page = HomePageKind.recommend;
    final platformId = state.contentFor(page).selectedPlatformId;
    _platformContents[page]!.clear();
    _nextRequestVersion(page);
    if (state.selectedPage != page ||
        platformId == null ||
        platformId.isEmpty) {
      return null;
    }
    await _loadFirstPage(page, platformId, clearContent: true);
    final content = state.contentFor(page);
    return content.errorMessage;
  }

  Future<void> loadMore() async {
    const page = HomePageKind.recommend;
    final content = state.contentFor(page);
    final platformId = content.selectedPlatformId;
    if (!content.initialized ||
        content.loading ||
        content.refreshing ||
        content.loadingMore ||
        !content.hasMore ||
        platformId == null ||
        platformId.isEmpty) {
      return;
    }
    final requestVersion = _requestVersions[page] ?? 0;
    final pageIndex = content.nextPageIndex;
    _replaceContent(
      page,
      content.copyWith(loadingMore: true, clearLoadMoreError: true),
    );
    try {
      final result = await _fetchPage(
        page,
        platformId,
        pageIndex,
        lastId: content.lastId,
      );
      if (!_canCommit(page, platformId, requestVersion)) {
        return;
      }
      final latest = state.contentFor(page);
      _replaceContent(
        page,
        latest.copyWith(
          loadingMore: false,
          sections: appendRecommendSections(latest.sections, result.sections),
          hasMore: result.hasMore,
          nextPageIndex: pageIndex + 1,
          lastId: result.lastId,
          clearLastId: result.lastId == null,
          clearLoadMoreError: true,
        ),
      );
    } catch (error) {
      if (!_canCommit(page, platformId, requestVersion)) {
        return;
      }
      _replaceContent(
        page,
        state
            .contentFor(page)
            .copyWith(loadingMore: false, loadMoreErrorMessage: '$error'),
      );
    }
  }

  Future<void> _loadFirstPage(
    HomePageKind page,
    String platformId, {
    required bool clearContent,
  }) async {
    final requestVersion = _nextRequestVersion(page);
    final current = state.contentFor(page);
    _replaceContent(
      page,
      current.copyWith(
        initialized: false,
        loading: true,
        refreshing: false,
        loadingMore: false,
        selectedPlatformId: platformId,
        sections: clearContent ? const <HomePageSection>[] : current.sections,
        hasMore: false,
        nextPageIndex: 1,
        clearLastId: true,
        clearError: true,
        clearLoadMoreError: true,
      ),
    );
    try {
      final result = await _fetchPage(page, platformId, 1);
      if (!_canCommit(page, platformId, requestVersion)) {
        return;
      }
      _replaceContent(
        page,
        state
            .contentFor(page)
            .copyWith(
              initialized: true,
              loading: false,
              sections: result.sections,
              hasMore: page == HomePageKind.recommend && result.hasMore,
              nextPageIndex: 2,
              lastId: result.lastId,
              clearLastId: result.lastId == null,
              clearError: true,
              clearLoadMoreError: true,
            ),
      );
    } catch (error) {
      if (!_canCommit(page, platformId, requestVersion)) {
        return;
      }
      _replaceContent(
        page,
        state
            .contentFor(page)
            .copyWith(
              initialized: true,
              loading: false,
              hasMore: false,
              nextPageIndex: 1,
              clearLastId: true,
              errorMessage: '$error',
              clearLoadMoreError: true,
            ),
      );
    }
  }

  Future<void> _selectContentPlatform(
    HomePageKind page,
    String platformId,
  ) async {
    final cached = _platformContents[page]?[platformId];
    if (cached != null && cached.initialized) {
      _nextRequestVersion(page);
      _replaceContent(
        page,
        cached.copyWith(loading: false, refreshing: false, loadingMore: false),
      );
      return;
    }
    await _loadFirstPage(page, platformId, clearContent: true);
  }

  Future<HomePageResult> _fetchPage(
    HomePageKind page,
    String platformId,
    int pageIndex, {
    String? lastId,
  }) {
    final key = '${page.name}|$platformId|$pageIndex';
    return _requests.run(key, () {
      if (page == HomePageKind.recommend) {
        return _apiClient.fetchRecommendPage(
          platformId: platformId,
          pageIndex: pageIndex,
          lastId: lastId,
        );
      }
      return _apiClient.fetchDiscoverPage(platformId: platformId);
    });
  }

  String _resolveTargetPlatformId({
    required String? sourcePlatformId,
    required String? targetPlatformId,
    required List<OnlinePlatform> supportedPlatforms,
  }) {
    final source = sourcePlatformId?.trim() ?? '';
    if (supportedPlatforms.any((platform) => platform.id == source)) {
      return source;
    }
    final target = targetPlatformId?.trim() ?? '';
    if (supportedPlatforms.any((platform) => platform.id == target)) {
      return target;
    }
    return supportedPlatforms.first.id;
  }

  int _nextRequestVersion(HomePageKind page) {
    final next = (_requestVersions[page] ?? 0) + 1;
    _requestVersions[page] = next;
    return next;
  }

  bool _canCommit(HomePageKind page, String platformId, int requestVersion) {
    return _requestVersions[page] == requestVersion &&
        state.contentFor(page).selectedPlatformId == platformId;
  }

  void _replaceContent(HomePageKind page, HomeContentState content) {
    final platformId = content.selectedPlatformId?.trim() ?? '';
    if (platformId.isNotEmpty) {
      _platformContents[page]?[platformId] = content;
    }
    state = state.replaceContent(page, content);
  }

  HomePageApiClient get _apiClient => ref.read(homePageApiClientProvider);

  Future<List<OnlinePlatform>> _resolvePlatforms({
    required bool forceRefresh,
  }) async {
    final current = ref.read(onlinePlatformsProvider);
    final cached = current.value;
    if (!forceRefresh && cached != null && cached.isNotEmpty) {
      return cached;
    }
    // Mounting home after startup 401 must not restart authentication requests.
    // Only an explicit retry should refresh a failed platform load.
    if (!forceRefresh && current.hasError) {
      Error.throwWithStackTrace(current.error!, current.stackTrace!);
    }
    return ref
        .read(onlinePlatformsProvider.notifier)
        .ensureLoaded(forceRefresh: forceRefresh);
  }
}
