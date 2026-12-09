import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_environment.dart';
import 'package:he_music_flutter/shared/utils/share_link_builder.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppEnvironment.initialize();
  });

  test('buildShareLink should use app api base url and hash route format', () {
    expect(
      buildShareLink(type: 'song', platform: 'kuwo', id: '562317423'),
      'https://example.com/#/song?id=562317423&platform=kuwo',
    );
  });

  test('buildShareLink should trim base url and params', () {
    expect(
      buildShareLink(type: ' song ', platform: ' kuwo ', id: ' 562317423 '),
      'https://example.com/#/song?id=562317423&platform=kuwo',
    );
  });

  for (final resource in ShareLinkResource.values) {
    test('reads and generates ${resource.name} links with encoded values', () {
      final link = buildShareLink(
        type: resource.name,
        id: 'A/B & C',
        platform: 'a+b',
      );
      expect(
        link,
        'https://example.com/#/${resource.name}?id=A%2FB+%26+C&platform=a%2Bb',
      );
      expect(parseShareLink('  $link  '), (
        resource: resource,
        id: 'A/B & C',
        platform: 'a+b',
      ));
    });
  }

  test('accepts a configured base path and its legacy form', () {
    for (final path in ['/app/', '/app']) {
      expect(
        parseShareLink(
          'http://localhost:8080$path#/song?platform=test&id=123',
          baseUrl: 'http://localhost:8080/app',
        ),
        (resource: ShareLinkResource.song, id: '123', platform: 'test'),
      );
    }
  });

  for (final input in [
    'ordinary keyword',
    'https://other.example/#/song?id=123&platform=test',
    'https://example.com@other.example/#/song?id=123&platform=test',
    'https://user@example.com/#/song?id=123&platform=test',
    'https://example.com/other/#/song?id=123&platform=test',
    'https://example.com/#/video?id=123&platform=test',
    'https://example.com/#/song?id=0&platform=test',
    'https://example.com/#/song?id=123&platform=',
    'https://example.com/#/song?id=123&platform=test&platform=other',
    'https://example.com/#/song?id=%FF&platform=test',
  ]) {
    test('does not interpret $input as a share link', () {
      expect(parseShareLink(input), isNull);
    });
  }
}
