import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/utils/in_flight_request_cache.dart';
import '../../data/providers/artist_photo_providers.dart';

export '../../data/providers/artist_photo_providers.dart';

/// 歌手写真缓存管理 provider。
///
/// 以 `platform + sorted ids + sorted names` 作为缓存键，
/// 同一首歌反复进入播放页不会重复请求。
final artistPhotoCacheProvider =
    NotifierProvider<ArtistPhotoCache, ArtistPhotoCacheState>(
      ArtistPhotoCache.new,
    );

class ArtistPhotoCacheState {
  const ArtistPhotoCacheState({
    this.cache = const <String, ArtistPhotoCacheEntry>{},
    this.currentIndices = const <String, int>{},
  });

  /// 缓存映射：cacheKey -> entry。
  final Map<String, ArtistPhotoCacheEntry> cache;

  /// 当前轮播索引映射：cacheKey -> index，跨页面保持写真位置。
  final Map<String, int> currentIndices;
}

class ArtistPhotoCacheEntry {
  const ArtistPhotoCacheEntry({required this.urls, required this.cachedAt});

  final List<String> urls;
  final DateTime cachedAt;
}

class ArtistPhotoCache extends Notifier<ArtistPhotoCacheState> {
  /// 缓存有效期，超过此时间会重新请求。
  static const Duration _ttl = Duration(hours: 2);
  static const int _capacity = 64;
  final _requests = InFlightRequestCache<String, List<String>>();
  final Set<String> _recentKeys = <String>{};

  @override
  ArtistPhotoCacheState build() {
    _recentKeys.clear();
    return const ArtistPhotoCacheState();
  }

  /// 根据歌曲信息获取歌手写真 URL 列表。
  ///
  /// 优先从缓存读取；缓存未命中或已过期时发起网络请求。
  Future<List<String>> fetchPhotos({
    required String platform,
    List<String> ids = const <String>[],
    List<String> names = const <String>[],
    bool isPortrait = false,
  }) async {
    final key = buildCacheKey(platform, ids, names, isPortrait);
    final cached = cachedPhotos(key);
    if (cached != null) return cached;

    return _requests.run(key, () async {
      final apiClient = ref.read(artistPhotoApiClientProvider);
      final urls = await apiClient.listPhotos(
        platform: platform,
        ids: ids,
        names: names,
        isPortrait: isPortrait,
      );
      if (!ref.mounted) return urls;
      _store(
        key,
        cache: <String, ArtistPhotoCacheEntry>{
          ...state.cache,
          key: ArtistPhotoCacheEntry(urls: urls, cachedAt: DateTime.now()),
        },
      );
      return urls;
    });
  }

  /// 返回仍在有效期内的缓存写真；未命中或已过期时返回 null。
  List<String>? cachedPhotos(String cacheKey) {
    final entry = state.cache[cacheKey];
    if (entry == null || _isExpired(entry)) return null;
    _touchKey(cacheKey);
    return entry.urls;
  }

  /// 获取指定歌手的当前轮播索引，默认 0。
  int currentIndex(String cacheKey) {
    return state.currentIndices[cacheKey] ?? 0;
  }

  /// 更新指定歌手的轮播索引。
  void updateIndex(String cacheKey, int index) {
    _store(
      cacheKey,
      currentIndices: <String, int>{...state.currentIndices, cacheKey: index},
    );
  }

  void _touchKey(String key) {
    _recentKeys
      ..remove(key)
      ..add(key);
  }

  void _store(
    String key, {
    Map<String, ArtistPhotoCacheEntry>? cache,
    Map<String, int>? currentIndices,
  }) {
    _touchKey(key);
    var nextCache = cache ?? state.cache;
    var nextIndices = currentIndices ?? state.currentIndices;
    if (_recentKeys.length > _capacity) {
      final oldest = _recentKeys.first;
      _recentKeys.remove(oldest);
      if (nextCache.containsKey(oldest)) {
        nextCache = {...nextCache}..remove(oldest);
      }
      if (nextIndices.containsKey(oldest)) {
        nextIndices = {...nextIndices}..remove(oldest);
      }
    }
    state = ArtistPhotoCacheState(
      cache: nextCache,
      currentIndices: nextIndices,
    );
  }

  /// 构建缓存键：platform + ids 升序拼接 + names 升序拼接 + isPortrait。
  String buildCacheKey(
    String platform,
    List<String> ids,
    List<String> names,
    bool isPortrait,
  ) {
    final sortedIds = List<String>.of(ids)..sort();
    final sortedNames = List<String>.of(names)..sort();
    return '$platform|${sortedIds.join(",")}|${sortedNames.join(",")}|$isPortrait';
  }

  bool _isExpired(ArtistPhotoCacheEntry entry) {
    return DateTime.now().difference(entry.cachedAt) > _ttl;
  }
}
