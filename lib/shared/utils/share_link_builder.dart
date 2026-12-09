import '../../app/config/app_environment.dart';

enum ShareLinkResource { song, album, playlist, artist, ranking }

typedef ShareLinkTarget = ({
  ShareLinkResource resource,
  String id,
  String platform,
});

Uri _canonicalBase(Uri base) =>
    base.replace(path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/');

String buildShareLink({
  required String type,
  required String platform,
  required String id,
}) {
  final base = _canonicalBase(Uri.parse(AppEnvironment.apiBaseUrl.trim()));
  final normalizedType = type.trim().replaceAll(RegExp(r'^/+|/+$'), '');
  final normalizedPlatform = platform.trim();
  final normalizedId = id.trim();
  final query = Uri(
    queryParameters: <String, String>{
      'id': normalizedId,
      'platform': normalizedPlatform,
    },
  ).query;
  return base.replace(fragment: '/$normalizedType?$query').toString();
}

ShareLinkTarget? parseShareLink(String input, {String? baseUrl}) {
  final url = Uri.tryParse(input.trim());
  final base = Uri.tryParse((baseUrl ?? AppEnvironment.apiBaseUrl).trim());
  if (url == null ||
      base == null ||
      (url.scheme != 'http' && url.scheme != 'https') ||
      url.scheme != base.scheme ||
      url.host.isEmpty ||
      base.host.isEmpty ||
      url.authority.contains('@') ||
      url.origin != base.origin ||
      (url.path != _canonicalBase(base).path && url.path != base.path) ||
      url.query != base.query) {
    return null;
  }

  final fragment = url.fragment;
  final queryStart = fragment.indexOf('?');
  if (!fragment.startsWith('/') || queryStart == -1) return null;
  final route = fragment.substring(1, queryStart);
  final resource = ShareLinkResource.values
      .where((type) => type.name == route)
      .firstOrNull;
  if (resource == null) return null;

  try {
    final query = Uri.parse(
      '?${fragment.substring(queryStart + 1)}',
    ).queryParametersAll;
    final ids = query['id'];
    final platforms = query['platform'];
    if (ids?.length != 1 || platforms?.length != 1) return null;
    final id = ids!.single;
    final platform = platforms!.single;
    if (id.trim().isEmpty || id == '0' || platform.trim().isEmpty) return null;
    return (resource: resource, id: id, platform: platform);
  } on FormatException {
    return null;
  }
}
