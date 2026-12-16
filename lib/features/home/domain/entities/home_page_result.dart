import 'home_page_section.dart';

class HomePageResult {
  const HomePageResult({
    required this.sections,
    required this.hasMore,
    this.lastId,
  });

  final List<HomePageSection> sections;
  final bool hasMore;

  /// 下一页请求需要原样带回的不透明游标，为空表示没有更多或首次请求。
  final String? lastId;
}
