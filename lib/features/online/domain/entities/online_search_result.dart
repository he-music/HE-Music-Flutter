import '../../../../shared/models/he_music_models.dart';

enum SearchType {
  comprehensive,
  song,
  playlist,
  album,
  audiobook,
  artist,
  video,
  lyric,
}

class OnlineSearchPageResult<T> {
  const OnlineSearchPageResult({
    required this.platform,
    required this.keyword,
    required this.items,
    required this.pageIndex,
    required this.pageSize,
    required this.totalCount,
    required this.hasMore,
  });

  final String platform;
  final String keyword;
  final List<T> items;
  final int pageIndex;
  final int pageSize;
  final int totalCount;
  final bool hasMore;
}

class OnlineComprehensiveSearchSection<T> {
  const OnlineComprehensiveSearchSection({
    this.items = const [],
    this.hasMore = false,
    this.totalCount = 0,
  });

  final List<T> items;
  final bool hasMore;
  final int totalCount;

  bool get isEmpty => items.isEmpty;
}

/// 最佳匹配推荐项，包含类型和原始数据
class BestMatchRecommendItem {
  const BestMatchRecommendItem({
    required this.resourceType,
    required this.data,
  });

  /// 推荐类型: artist | song | playlist | album | mv
  final String resourceType;
  final Object data;

  /// 将 resourceType 映射为 SearchType，用于复用现有渲染逻辑
  SearchType? get searchType {
    return switch (resourceType) {
      'song' => SearchType.song,
      'artist' => SearchType.artist,
      'playlist' => SearchType.playlist,
      'album' => SearchType.album,
      'mv' => SearchType.video,
      _ => null,
    };
  }
}

class OnlineComprehensiveSearchResult {
  const OnlineComprehensiveSearchResult({
    required this.keyword,
    this.bestMatch = const <BestMatchRecommendItem>[],
    this.song = const OnlineComprehensiveSearchSection<SearchSongInfo>(),
    this.playlist =
        const OnlineComprehensiveSearchSection<Map<String, dynamic>>(),
    this.album = const OnlineComprehensiveSearchSection<Map<String, dynamic>>(),
    this.video = const OnlineComprehensiveSearchSection<Map<String, dynamic>>(),
    this.artist =
        const OnlineComprehensiveSearchSection<Map<String, dynamic>>(),
  });

  final String keyword;
  final List<BestMatchRecommendItem> bestMatch;
  final OnlineComprehensiveSearchSection<SearchSongInfo> song;
  final OnlineComprehensiveSearchSection<Map<String, dynamic>> playlist;
  final OnlineComprehensiveSearchSection<Map<String, dynamic>> album;
  final OnlineComprehensiveSearchSection<Map<String, dynamic>> video;
  final OnlineComprehensiveSearchSection<Map<String, dynamic>> artist;

  bool get hasBestMatch => bestMatch.isNotEmpty;
}
