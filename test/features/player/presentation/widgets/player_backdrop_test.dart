import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_models.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/providers/artist_photo_provider.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_backdrop.dart';
import 'package:mesh_gradient/mesh_gradient.dart';

void main() {
  testWidgets('专辑封面跟随歌曲图片更新和缺图兜底，不请求写真', (tester) async {
    final cache = _TestArtistPhotoCache(
      (_) async => throw StateError('No photo request expected'),
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);
    final first = _validImageProvider();
    final next = _validImageProvider();
    final cover = ValueNotifier<ImageProvider<Object>?>(first);
    addTearDown(cover.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<ImageProvider<Object>?>(
              valueListenable: cover,
              builder: (context, image, _) => PlayerBackdrop(
                backdropKind: AppPlayerBackdropKind.albumCover,
                imageProvider: image,
                track: _track,
                artistPhotoImageProviderBuilder: (_) =>
                    throw StateError('No photo image expected'),
              ),
            ),
          ),
        ),
      ),
    );
    final backdrop = find.byKey(const ValueKey('player-backdrop-album-cover'));
    final image = find.descendant(of: backdrop, matching: find.byType(Image));
    expect(tester.widget<Image>(image).image, same(first));
    expect(tester.widget<Image>(image).fit, BoxFit.cover);
    cover.value = next;
    await tester.pump();
    expect(tester.widget<Image>(image).image, same(next));
    await tester.pump(const Duration(seconds: 20));
    expect(cache.requestedDirections, isEmpty);
    cover.value = null;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(backdrop, findsOneWidget);
    expect(image, findsNothing);
    expect(find.byType(DecoratedBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  test('classic gradient keeps the cover hue recognizable', () {
    final colors = resolveClassicGradientColorsForTest([
      const Color(0xFF1E88E5),
      const Color(0xFF42A5F5),
      const Color(0xFF0D47A1),
    ]);

    expect(colors.length, 4);

    final leading = HSLColor.fromColor(colors.first);
    expect(leading.hue, inInclusiveRange(190, 235));
    expect(leading.saturation, greaterThan(0.18));
    expect(leading.lightness, greaterThan(0.28));
  });

  test('classic gradient derives a complete palette from one seed', () {
    final colors = resolveClassicGradientColorsForTest([
      const Color(0xFF43A047),
    ]);

    expect(colors.length, 4);
    expect(colors.toSet().length, greaterThanOrEqualTo(3));
  });

  test('classic gradient preserves a muted purple mood', () {
    final colors = resolveClassicGradientColorsForTest([
      const Color(0xFFB39AC7),
      const Color(0xFF8F7FA6),
      const Color(0xFF6E678B),
    ]);

    expect(colors.length, 4);

    final averageSaturation =
        colors
            .map((color) => HSLColor.fromColor(color).saturation)
            .reduce((left, right) => left + right) /
        colors.length;
    final averageLightness =
        colors
            .map((color) => HSLColor.fromColor(color).lightness)
            .reduce((left, right) => left + right) /
        colors.length;

    expect(averageSaturation, lessThan(0.55));
    expect(averageLightness, inInclusiveRange(0.28, 0.58));
  });

  test('classic fallback returns a stable cool palette', () {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F8CFF)),
    );

    final colors = fallbackClassicGradientColorsForTest(theme);

    expect(colors.length, 4);
    expect(colors.any((color) => HSLColor.fromColor(color).hue >= 180), isTrue);
  });

  testWidgets('classic backdrop builds without throwing', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayerBackdrop(
            backdropKind: AppPlayerBackdropKind.coverGradient,
            imageProvider: null,
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.byKey(const ValueKey<String>('player-backdrop-cover-gradient')),
      findsOneWidget,
    );
  });

  testWidgets('classic and cassette receive the resolved backdrop palette', (
    tester,
  ) async {
    for (final backdropKind in <AppPlayerBackdropKind>[
      AppPlayerBackdropKind.coverGradient,
      AppPlayerBackdropKind.coverGradient,
    ]) {
      final palettes = <List<Color>>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: PlayerBackdrop(
                backdropKind: backdropKind,
                imageProvider: null,
                onClassicPaletteChanged: palettes.add,
              ),
            ),
          ),
        ),
      );
      await tester.pump(Duration.zero);

      expect(palettes, hasLength(1));
      expect(palettes.single, hasLength(4));
      expect(palettes.single.toSet(), hasLength(4));
    }
  });

  testWidgets(
    'pending cover never republishes the previous palette on rebuild',
    (tester) async {
      final pending = _PendingPaletteImage();
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      final palettes = <List<Color>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<int>(
            valueListenable: revision,
            builder: (context, value, _) => PlayerBackdrop(
              backdropKind: AppPlayerBackdropKind.coverGradient,
              imageProvider: value == 0 ? null : pending,
              onClassicPaletteChanged: (colors) => palettes.add(colors),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(palettes, hasLength(1));
      revision.value = 1;
      await tester.pump();
      revision.value =
          2; // A new callback while the second image is still loading.
      await tester.pump();
      expect(palettes, hasLength(1));
      pending.frame.completeError(StateError('Missing cover'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(palettes, hasLength(2)); // The new cover now has its own fallback.
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('classic reports a new palette after artwork changes', (
    tester,
  ) async {
    final imageProvider = ValueNotifier<ImageProvider<Object>>(
      const AssetImage('assets/skins/classic/preview_light.webp'),
    );
    final palettes = <List<Color>>[];
    addTearDown(imageProvider.dispose);
    Future<void> pumpUntilPaletteCount(int count) async {
      for (var attempt = 0; attempt < 120; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (palettes.length >= count) return;
      }
      throw TestFailure('经典播放器封面色在 6 秒内未完成解析');
    }

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<ImageProvider<Object>>(
              valueListenable: imageProvider,
              builder: (context, value, child) {
                return PlayerBackdrop(
                  backdropKind: AppPlayerBackdropKind.coverGradient,
                  imageProvider: value,
                  onClassicPaletteChanged: palettes.add,
                );
              },
            ),
          ),
        ),
      ),
    );
    await pumpUntilPaletteCount(1);
    final firstPalette = palettes.last;

    imageProvider.value = const AssetImage(
      'assets/skins/city_sound_creator/preview_dark.webp',
    );
    await pumpUntilPaletteCount(2);

    expect(palettes, hasLength(2));
    expect(palettes.last, isNot(equals(firstPalette)));
    await tester.pumpAndSettle();
  });

  testWidgets('fluid backdrop renders a static mesh for reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: PlayerBackdrop(
              backdropKind: AppPlayerBackdropKind.fluid,
              imageProvider: null,
            ),
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);

    expect(
      find.byKey(const ValueKey<String>('player-backdrop-fluid')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-fluid-mesh-static')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-fluid-readability-mask')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cover gradient is the shared backdrop for every stage', (
    tester,
  ) async {
    const backdropKey = 'player-backdrop-cover-gradient';

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: PlayerBackdrop(
              backdropKind: AppPlayerBackdropKind.coverGradient,
              imageProvider: null,
            ),
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);
    await tester.pump(const Duration(seconds: 1));

    final backdrop = find.byKey(const ValueKey<String>(backdropKey));
    expect(backdrop, findsOneWidget);
    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(of: backdrop, matching: find.byType(DecoratedBox)).first,
    );
    final decoration = decoratedBox.decoration as BoxDecoration;
    expect((decoration.gradient as LinearGradient).colors, isNotEmpty);
  });

  testWidgets('fluid backdrop keeps moving until it is disposed', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayerBackdrop(
            backdropKind: AppPlayerBackdropKind.fluid,
            imageProvider: null,
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);

    final initial = tester
        .widget<MeshGradient>(
          find.byKey(const ValueKey<String>('player-fluid-mesh-animated')),
        )
        .points!;
    await tester.pump(const Duration(seconds: 1));
    final later = tester
        .widget<MeshGradient>(
          find.byKey(const ValueKey<String>('player-fluid-mesh-animated')),
        )
        .points!;

    expect(
      List<Offset>.generate(
        initial.length,
        (index) => later[index].position - initial[index].position,
      ).every((offset) => offset.distance > 0.001),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('artist photo cache miss displays the cover while loading', (
    tester,
  ) async {
    final request = Completer<List<String>>();
    final cache = _TestArtistPhotoCache((_) => request.future);
    final container = _createContainer(cache);
    final cover = _validImageProvider();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: cover,
        photoBuilder: (_) => _validImageProvider(),
      ),
    );
    await tester.pump();

    expect(_artistPhotoStateFinder(ArtistPhotoVisualState.loading), findsOne);
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-cover')),
      findsOne,
    );
    final coverImage = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('artist-photo-image-cover')),
        matching: find.byType(Image),
      ),
    );
    expect(coverImage.image, same(cover));

    request.complete(const <String>['photo-a']);
    await tester.pumpAndSettle();

    expect(_artistPhotoStateFinder(ArtistPhotoVisualState.photo), findsOne);
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );
  });

  testWidgets('local tracks use the cover without requesting artist photos', (
    tester,
  ) async {
    final cache = _TestArtistPhotoCache(
      (_) => throw StateError('local tracks must not request artist photos'),
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);
    final localTrack = ValueNotifier<PlayerTrack>(
      const PlayerTrack(
        id: 'local-track',
        title: 'Local track',
        artist: 'Local artist',
        platform: 'local',
      ),
    );
    addTearDown(localTrack.dispose);

    await tester.pumpWidget(
      _buildTrackDynamicArtistBackdrop(container, localTrack),
    );
    await tester.pump();

    expect(
      _artistPhotoStateFinder(ArtistPhotoVisualState.coverFallback),
      findsOne,
    );
    expect(cache.requestedDirections, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty artist photo result displays the full-screen cover', (
    tester,
  ) async {
    final cache = _TestArtistPhotoCache((_) async => const <String>[]);
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _validImageProvider(),
        photoBuilder: (_) => _validImageProvider(),
      ),
    );
    await tester.pump();

    expect(
      _artistPhotoStateFinder(ArtistPhotoVisualState.coverFallback),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-cover')),
      findsOne,
    );
  });

  testWidgets('artist photo request failure displays the full-screen cover', (
    tester,
  ) async {
    final cache = _TestArtistPhotoCache(
      (_) => Future<List<String>>.error(StateError('request failed')),
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _validImageProvider(),
        photoBuilder: (_) => _validImageProvider(),
      ),
    );
    await tester.pump();

    expect(
      _artistPhotoStateFinder(ArtistPhotoVisualState.coverFallback),
      findsOne,
    );
  });

  testWidgets('artist photo decode failure falls back to the cover', (
    tester,
  ) async {
    final cache = _TestArtistPhotoCache(
      (_) async => const <String>['broken-photo'],
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _validImageProvider(),
        photoBuilder: (_) => _invalidImageProvider(),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      _artistPhotoStateFinder(ArtistPhotoVisualState.coverFallback),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-cover')),
      findsOne,
    );
  });

  testWidgets('cover decode failure returns to the neutral gradient', (
    tester,
  ) async {
    final cache = _TestArtistPhotoCache((_) async => const <String>[]);
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _invalidImageProvider(),
        photoBuilder: (_) => _validImageProvider(),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      _artistPhotoStateFinder(ArtistPhotoVisualState.neutralGradient),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-neutral-gradient')),
      findsOne,
    );
  });

  testWidgets('direction change ignores the expired artist photo request', (
    tester,
  ) async {
    final portraitRequest = Completer<List<String>>();
    final landscapeRequest = Completer<List<String>>();
    final cache = _TestArtistPhotoCache(
      (isPortrait) =>
          isPortrait ? portraitRequest.future : landscapeRequest.future,
    );
    final container = _createContainer(cache);
    final isPortrait = ValueNotifier<bool>(true);
    addTearDown(container.dispose);
    addTearDown(isPortrait.dispose);

    await tester.pumpWidget(_buildDynamicArtistBackdrop(container, isPortrait));
    isPortrait.value = false;
    await tester.pump();

    portraitRequest.complete(const <String>['portrait-photo']);
    await tester.pump();
    expect(_artistPhotoStateFinder(ArtistPhotoVisualState.loading), findsOne);
    expect(
      find.byKey(
        const ValueKey<String>('artist-photo-image-photo-portrait-photo'),
      ),
      findsNothing,
    );

    landscapeRequest.complete(const <String>['landscape-photo']);
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey<String>('artist-photo-image-photo-landscape-photo'),
      ),
      findsOne,
    );
    expect(cache.requestedDirections, <bool>[true, false]);
  });

  testWidgets('rapid track changes ignore expired artist photo requests', (
    tester,
  ) async {
    final requests = <String, Completer<List<String>>>{
      'Artist A': Completer<List<String>>(),
      'Artist B': Completer<List<String>>(),
      'Artist C': Completer<List<String>>(),
    };
    final cache = _NamedArtistPhotoCache(requests);
    final container = _createContainer(cache);
    final track = ValueNotifier<PlayerTrack>(_artistTrackA);
    addTearDown(container.dispose);
    addTearDown(track.dispose);

    await tester.pumpWidget(_buildTrackDynamicArtistBackdrop(container, track));
    track.value = _artistTrackB;
    await tester.pump();
    track.value = _artistTrackC;
    await tester.pump();

    requests['Artist A']!.complete(const <String>['photo-a']);
    requests['Artist B']!.complete(const <String>['photo-b']);
    await tester.pump();
    expect(_artistPhotoStateFinder(ArtistPhotoVisualState.loading), findsOne);
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-b')),
      findsNothing,
    );

    requests['Artist C']!.complete(const <String>['photo-c']);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-c')),
      findsOne,
    );
    expect(cache.requestedNames, <String>['Artist A', 'Artist B', 'Artist C']);
  });

  testWidgets('cached index resumes and advances every twelve seconds', (
    tester,
  ) async {
    const cacheKey = 'qq||Artist|true';
    final cache = _TestArtistPhotoCache(
      (_) => throw StateError('cache hit must not request photos'),
      initialCache: const <String, List<String>>{
        cacheKey: <String>['photo-a', 'photo-b'],
      },
      initialIndices: const <String, int>{cacheKey: 1},
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _validImageProvider(),
        photoBuilder: (_) => _validImageProvider(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-b')),
      findsOne,
    );
    expect(cache.requestedDirections, isEmpty);

    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();

    expect(
      container.read(artistPhotoCacheProvider).currentIndices[cacheKey] ?? 0,
      0,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );
  });

  testWidgets('artist photo keeps current image until next image is ready', (
    tester,
  ) async {
    const cacheKey = 'qq||Artist|true';
    final firstPhoto = _validImageProvider();
    final nextPhoto = _validImageProvider();
    final nextPhotoReady = Completer<bool>();
    final cache = _TestArtistPhotoCache(
      (_) => throw StateError('cache hit must not request photos'),
      initialCache: const <String, List<String>>{
        cacheKey: <String>['photo-a', 'photo-b'],
      },
    );
    final container = _createContainer(cache);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildArtistBackdrop(
        container,
        cover: _validImageProvider(),
        photoBuilder: (url) => url == 'photo-a' ? firstPhoto : nextPhoto,
        photoReadyChecker: (url, _) =>
            url == 'photo-a' ? Future<bool>.value(true) : nextPhotoReady.future,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );
    await tester.pump(const Duration(seconds: 12));

    expect(
      container.read(artistPhotoCacheProvider).currentIndices[cacheKey] ?? 0,
      0,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-b')),
      findsNothing,
    );

    nextPhotoReady.complete(true);
    await tester.pumpAndSettle();

    expect(
      container.read(artistPhotoCacheProvider).currentIndices[cacheKey],
      1,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-b')),
      findsOne,
    );
  });

  testWidgets('track change keeps old image until delayed cover is ready', (
    tester,
  ) async {
    final requests = <String, Completer<List<String>>>{
      'Artist A': Completer<List<String>>(),
      'Artist B': Completer<List<String>>(),
      'Artist C': Completer<List<String>>(),
    };
    final cache = _NamedArtistPhotoCache(requests);
    final container = _createContainer(cache);
    final track = ValueNotifier<PlayerTrack>(_artistTrackA);
    final firstCover = _validImageProvider();
    final nextCover = _validImageProvider();
    final lateCover = _validImageProvider();
    final cover = ValueNotifier<ImageProvider<Object>?>(firstCover);
    final nextCoverReady = Completer<bool>();
    final lateCoverReady = Completer<bool>();
    addTearDown(container.dispose);
    addTearDown(track.dispose);
    addTearDown(cover.dispose);

    await tester.pumpWidget(
      _buildTrackAndCoverDynamicArtistBackdrop(
        container,
        track,
        cover,
        coverReadyChecker: (imageProvider) {
          if (identical(imageProvider, nextCover)) {
            return nextCoverReady.future;
          }
          if (identical(imageProvider, lateCover)) {
            return lateCoverReady.future;
          }
          return Future<bool>.value(true);
        },
      ),
    );
    requests['Artist A']!.complete(const <String>['photo-a']);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );

    cover.value = null;
    await tester.pump();
    track.value = _artistTrackB;
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-cover')),
      findsNothing,
    );

    cover.value = nextCover;
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-a')),
      findsOne,
    );

    nextCoverReady.complete(true);
    await tester.pumpAndSettle();

    final coverImage = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('artist-photo-image-cover')),
        matching: find.byType(Image),
      ),
    );
    expect(coverImage.image, same(nextCover));

    requests['Artist B']!.complete(const <String>['photo-b']);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-b')),
      findsOne,
    );

    cover.value = lateCover;
    await tester.pump();
    track.value = _artistTrackC;
    await tester.pump();
    requests['Artist C']!.complete(const <String>['photo-c']);
    await tester.pumpAndSettle();

    lateCoverReady.complete(true);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-photo-photo-c')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey<String>('artist-photo-image-cover')),
      findsNothing,
    );
  });
}

Finder _artistPhotoStateFinder(ArtistPhotoVisualState state) {
  return find.byKey(ValueKey<String>('artist-photo-state-${state.name}'));
}

ProviderContainer _createContainer(ArtistPhotoCache cache) {
  return ProviderContainer(
    overrides: [artistPhotoCacheProvider.overrideWith(() => cache)],
  );
}

Widget _buildArtistBackdrop(
  ProviderContainer container, {
  required ImageProvider<Object>? cover,
  required ArtistPhotoImageProviderBuilder photoBuilder,
  ArtistPhotoImageReadyChecker photoReadyChecker = _photoIsReady,
  ArtistPhotoCoverImageReadyChecker coverReadyChecker = _coverIsReady,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: PlayerBackdrop(
          backdropKind: AppPlayerBackdropKind.artistPhoto,
          imageProvider: cover,
          track: _track,
          isPortrait: true,
          artistPhotoImageProviderBuilder: photoBuilder,
          artistPhotoImageReadyChecker: photoReadyChecker,
          artistPhotoCoverImageReadyChecker: coverReadyChecker,
        ),
      ),
    ),
  );
}

Widget _buildDynamicArtistBackdrop(
  ProviderContainer container,
  ValueNotifier<bool> isPortrait,
) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: isPortrait,
          builder: (context, value, child) {
            return PlayerBackdrop(
              backdropKind: AppPlayerBackdropKind.artistPhoto,
              imageProvider: _validImageProvider(),
              track: _track,
              isPortrait: value,
              artistPhotoImageProviderBuilder: (_) => _validImageProvider(),
              artistPhotoImageReadyChecker: _photoIsReady,
              artistPhotoCoverImageReadyChecker: _coverIsReady,
            );
          },
        ),
      ),
    ),
  );
}

Widget _buildTrackDynamicArtistBackdrop(
  ProviderContainer container,
  ValueNotifier<PlayerTrack> track,
) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<PlayerTrack>(
          valueListenable: track,
          builder: (context, value, child) {
            return PlayerBackdrop(
              backdropKind: AppPlayerBackdropKind.artistPhoto,
              imageProvider: _validImageProvider(),
              track: value,
              isPortrait: true,
              artistPhotoImageProviderBuilder: (_) => _validImageProvider(),
              artistPhotoImageReadyChecker: _photoIsReady,
              artistPhotoCoverImageReadyChecker: _coverIsReady,
            );
          },
        ),
      ),
    ),
  );
}

Widget _buildTrackAndCoverDynamicArtistBackdrop(
  ProviderContainer container,
  ValueNotifier<PlayerTrack> track,
  ValueNotifier<ImageProvider<Object>?> cover, {
  required ArtistPhotoCoverImageReadyChecker coverReadyChecker,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<PlayerTrack>(
          valueListenable: track,
          builder: (context, trackValue, child) {
            return ValueListenableBuilder<ImageProvider<Object>?>(
              valueListenable: cover,
              builder: (context, coverValue, child) {
                return PlayerBackdrop(
                  backdropKind: AppPlayerBackdropKind.artistPhoto,
                  imageProvider: coverValue,
                  track: trackValue,
                  isPortrait: true,
                  artistPhotoImageProviderBuilder: (_) => _validImageProvider(),
                  artistPhotoImageReadyChecker: _photoIsReady,
                  artistPhotoCoverImageReadyChecker: coverReadyChecker,
                );
              },
            );
          },
        ),
      ),
    ),
  );
}

ImageProvider<Object> _validImageProvider() {
  return MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
      '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );
}

ImageProvider<Object> _invalidImageProvider() {
  return MemoryImage(Uint8List.fromList(const <int>[0, 1, 2, 3]));
}

Future<bool> _photoIsReady(
  String _,
  ImageProvider<Object> imageProvider,
) async {
  return true;
}

Future<bool> _coverIsReady(ImageProvider<Object> imageProvider) async {
  return true;
}

const PlayerTrack _track = PlayerTrack(
  id: 'track-a',
  title: 'Track A',
  artist: 'Artist',
  platform: 'qq',
);

const PlayerTrack _artistTrackA = PlayerTrack(
  id: 'track-a',
  title: 'Track A',
  artist: 'Artist A',
  platform: 'qq',
);
const PlayerTrack _artistTrackB = PlayerTrack(
  id: 'track-b',
  title: 'Track B',
  artist: 'Artist B',
  platform: 'qq',
);
const PlayerTrack _artistTrackC = PlayerTrack(
  id: 'track-c',
  title: 'Track C',
  artist: 'Artist C',
  platform: 'qq',
);

class _TestArtistPhotoCache extends ArtistPhotoCache {
  _TestArtistPhotoCache(
    this.loader, {
    this.initialCache = const <String, List<String>>{},
    this.initialIndices = const <String, int>{},
  });

  final Future<List<String>> Function(bool isPortrait) loader;
  final Map<String, List<String>> initialCache;
  final Map<String, int> initialIndices;
  final List<bool> requestedDirections = <bool>[];

  @override
  ArtistPhotoCacheState build() {
    return ArtistPhotoCacheState(
      cache: initialCache.map(
        (key, urls) => MapEntry(
          key,
          ArtistPhotoCacheEntry(urls: urls, cachedAt: DateTime.now()),
        ),
      ),
      currentIndices: initialIndices,
    );
  }

  @override
  Future<List<String>> fetchPhotos({
    required String platform,
    List<String> ids = const <String>[],
    List<String> names = const <String>[],
    bool isPortrait = false,
  }) async {
    requestedDirections.add(isPortrait);
    final urls = await loader(isPortrait);
    final key = buildCacheKey(platform, ids, names, isPortrait);
    state = ArtistPhotoCacheState(
      cache: <String, ArtistPhotoCacheEntry>{
        ...state.cache,
        key: ArtistPhotoCacheEntry(urls: urls, cachedAt: DateTime.now()),
      },
      currentIndices: state.currentIndices,
    );
    return urls;
  }
}

class _NamedArtistPhotoCache extends ArtistPhotoCache {
  _NamedArtistPhotoCache(this.requests);

  final Map<String, Completer<List<String>>> requests;
  final List<String> requestedNames = <String>[];

  @override
  Future<List<String>> fetchPhotos({
    required String platform,
    List<String> ids = const <String>[],
    List<String> names = const <String>[],
    bool isPortrait = false,
  }) async {
    final name = names.single;
    requestedNames.add(name);
    final urls = await requests[name]!.future;
    final key = buildCacheKey(platform, ids, names, isPortrait);
    state = ArtistPhotoCacheState(
      cache: <String, ArtistPhotoCacheEntry>{
        ...state.cache,
        key: ArtistPhotoCacheEntry(urls: urls, cachedAt: DateTime.now()),
      },
      currentIndices: state.currentIndices,
    );
    return urls;
  }
}

class _PendingPaletteImage extends ImageProvider<_PendingPaletteImage> {
  final frame = Completer<ImageInfo>();

  @override
  Future<_PendingPaletteImage> obtainKey(
    ImageConfiguration configuration,
  ) async => this;

  @override
  ImageStreamCompleter loadImage(
    _PendingPaletteImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(frame.future);
}
