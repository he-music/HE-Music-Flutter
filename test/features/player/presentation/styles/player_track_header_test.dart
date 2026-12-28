import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/core/audio/local_audio_metadata_reader.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_quality_option.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_audio_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/player/presentation/styles/player_playback_status_row.dart';
import 'package:he_music_flutter/features/player/presentation/styles/player_track_header.dart';
import 'package:he_music_flutter/shared/widgets/app_sheet_close_button.dart';

void main() {
  for (final engine in AppPlaybackEngine.values) {
    testWidgets(
      'playback badges reflect active engine and source: ${engine.name}',
      (tester) async {
        final sources = StreamController<({String id, String? platform})?>();
        addTearDown(sources.close);
        await tester.pumpWidget(
          _buildHeaderApp(
            _RadioHeaderController.new,
            width: 180,
            activeEngine: engine,
            locallyDecryptingTracks: sources.stream,
          ),
        );
        final mpv = find.text('MPV');
        final radio = find.byIcon(Icons.radio_rounded);
        final unlocked = find.byIcon(Icons.lock_open_rounded);
        expect(
          mpv,
          engine == AppPlaybackEngine.mpv ? findsOneWidget : findsNothing,
        );
        expect(radio, findsOneWidget);
        expect(unlocked, findsNothing);

        sources.add((id: 'track-1', platform: null));
        await tester.pumpAndSettle();
        expect(unlocked, findsOneWidget);
        expect(radio, findsOneWidget);
        expect(tester.takeException(), isNull);

        sources.add((id: 'track-1', platform: 'qq'));
        await tester.pumpAndSettle();
        expect(unlocked, findsNothing);

        sources.add((id: 'track-1', platform: null));
        await tester.pumpAndSettle();
        expect(unlocked, findsOneWidget);
        sources.add(null);
        await tester.pumpAndSettle();
        expect(unlocked, findsNothing);
      },
    );
  }

  testWidgets(
    'playback status tap shows file metadata, not requested quality',
    (tester) async {
      final controller = _AudioStatusController();
      final paths = <String>[];
      await tester.pumpWidget(
        _buildHeaderApp(
          () => controller,
          width: 320,
          textScaler: TextScaler.linear(2),
          readLocalMetadata: (path) async {
            paths.add(path);
            return const LocalAudioMetadata(bitrate: 932, sampleRate: 44100);
          },
        ),
      );
      await tester.pumpAndSettle();

      final status = find.byKey(const ValueKey('player-playback-status'));
      final audio = find.byKey(const ValueKey('player-playback-audio'));
      final artist = find.byKey(const ValueKey('player-artist-slot'));
      final bitrate = find.textContaining('932 kbps', findRichText: true);
      final sampleRate = find.textContaining('44.1 kHz', findRichText: true);
      expect(
        tester.getTopLeft(status).dy,
        greaterThan(tester.getTopLeft(artist).dy),
      );
      expect(tester.getSize(audio).height, greaterThanOrEqualTo(44));
      expect(find.text('FLAC · 932 kbps'), findsOneWidget);
      expect(bitrate, findsOneWidget);
      expect(sampleRate, findsNothing);

      await tester.tap(audio);
      await tester.pumpAndSettle();
      expect(bitrate, findsNWidgets(2));
      expect(sampleRate, findsOneWidget);
      expect(find.textContaining('320 kbps', findRichText: true), findsNothing);
      expect(tester.takeException(), isNull);

      controller.playRemoteTrack();
      await tester.pumpAndSettle();
      expect(status, findsNothing);
      expect(bitrate, findsNothing);
      expect(paths, ['/music/download.flac']);
    },
  );

  testWidgets('native audio badge uses only the current track format', (
    tester,
  ) async {
    final tracks = StreamController<PlaybackTrackAudioInfo?>();
    addTearDown(tracks.close);
    final controller = _AudioStatusController(startOnline: true);
    await tester.pumpWidget(
      _buildHeaderApp(() => controller, playbackAudioInfo: tracks.stream),
    );
    const audio = (
      codec: 'AAC',
      bitrateKbps: 256,
      sampleRateHz: 44100,
      approximateBitrate: false,
    );
    tracks.add((id: 'online', platform: 'wy', audio: audio));
    await tester.pumpAndSettle();
    final badge = find.text('AAC · 256 kbps');
    expect(badge, findsNothing);

    tracks.add((id: 'online', platform: 'qq', audio: audio));
    await tester.pumpAndSettle();
    expect(badge, findsOneWidget);
    expect(find.text('MPV'), findsNothing);
    expect(find.text('44.1 kHz'), findsNothing);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.text('44.1 kHz'), findsOneWidget);
    expect(find.textContaining('320 kbps'), findsNothing);

    tracks.add(null);
    await tester.pumpAndSettle();
    expect(badge, findsNothing);
    expect(find.text('44.1 kHz'), findsNothing);
  });

  testWidgets('MPV, decryption and audio badges open the same live sheet', (
    tester,
  ) async {
    final tracks = StreamController<PlaybackTrackAudioInfo?>();
    addTearDown(tracks.close);
    final controller = _AudioStatusController(startOnline: true);
    await tester.pumpWidget(
      _buildHeaderApp(
        () => controller,
        activeEngine: AppPlaybackEngine.mpv,
        locallyDecryptingTracks: Stream.value((id: 'online', platform: 'qq')),
        playbackAudioInfo: tracks.stream,
        readLocalMetadata: (_) async =>
            const LocalAudioMetadata(bitrate: 932, sampleRate: 44100),
      ),
    );
    expect(find.text('MPV'), findsOneWidget);
    const audio = (
      codec: 'aac',
      bitrateKbps: 246,
      sampleRateHz: 48000,
      approximateBitrate: true,
    );
    tracks.add((id: 'online', platform: 'qq', audio: audio));
    await tester.pumpAndSettle();
    final inline = find.text('AAC · ≈246 kbps');
    final audioBadge = find.byKey(const ValueKey('player-playback-audio'));
    final mpvBadge = find.byKey(const ValueKey('player-playback-mpv'));
    final decryptionBadge = find.byKey(
      const ValueKey('player-playback-decryption'),
    );
    final sheet = find.byType(BottomSheet);
    Finder detail(String text) =>
        find.descendant(of: sheet, matching: find.text(text));
    expect(inline, findsOneWidget);
    expect(find.textContaining('320 kbps'), findsNothing);
    expect(find.byIcon(Icons.code_rounded), findsNothing);
    expect(find.text('48 kHz'), findsNothing);
    expect(
      tester.getTopRight(mpvBadge).dx,
      lessThan(tester.getTopLeft(audioBadge).dx),
    );
    for (final badge in [mpvBadge, decryptionBadge, audioBadge]) {
      final ink = tester.widget<Ink>(
        find.descendant(of: badge, matching: find.byType(Ink)),
      );
      expect((ink.decoration! as BoxDecoration).border, isNotNull);
      final tapArea = tester.widget<InkWell>(
        find.descendant(of: badge, matching: find.byType(InkWell)),
      );
      expect(tapArea.splashFactory, NoSplash.splashFactory);
      expect(
        tapArea.overlayColor!.resolve({WidgetState.pressed}),
        Colors.transparent,
      );
      expect(tapArea.overlayColor!.resolve({WidgetState.focused}), isNull);

      await tester.tap(badge);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(detail('播放信息'), findsOneWidget);
      expect(detail('MPV'), findsOneWidget);
      expect(detail('本地解密'), findsOneWidget);
      expect(detail('AAC'), findsOneWidget);
      expect(detail('≈246 kbps'), findsOneWidget);
      expect(detail('48 kHz'), findsOneWidget);
      expect(detail('文件后缀'), findsNothing);
      await tester.tap(find.byType(AppSheetCloseButton));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    }

    await tester.tap(audioBadge);
    await tester.pumpAndSettle();
    controller.playLocalTrack();
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(inline, findsNothing);
    expect(detail('AAC'), findsNothing);
    expect(detail('本地解密'), findsNothing);
    expect(detail('48 kHz'), findsNothing);
    expect(detail('文件后缀'), findsOneWidget);
    expect(detail('FLAC'), findsOneWidget);
    expect(detail('932 kbps'), findsOneWidget);
    await tester.tap(find.byType(AppSheetCloseButton));
    await tester.pumpAndSettle();
    expect(find.text('MPV'), findsOneWidget);
  });

  testWidgets('playback badges scroll without wrapping at large text sizes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHeaderApp(
        _AudioStatusController.new,
        width: 180,
        textScaler: TextScaler.linear(3),
        activeEngine: AppPlaybackEngine.mpv,
        readLocalMetadata: (_) async =>
            const LocalAudioMetadata(bitrate: 932, sampleRate: 44100),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('player-playback-status'));
    final audioLabel = find.text('FLAC · 932 kbps');
    final labelRight = tester.getTopRight(audioLabel).dx;
    expect(labelRight, greaterThan(tester.getTopRight(row).dx));
    final rowHeight = tester.getSize(row).height;

    await tester.drag(row, const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopRight(audioLabel).dx, lessThan(labelRight));
    expect(tester.getSize(row).height, rowHeight);
    expect(tester.takeException(), isNull);

    await tester.tap(audioLabel);
    await tester.pumpAndSettle();
    expect(find.text('播放信息'), findsOneWidget);
    expect(find.text('44.1 kHz'), findsOneWidget);
    expect(find.byType(AppSheetCloseButton).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop playback badges open a sheet on click, not hover', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHeaderApp(
        _RadioHeaderController.new,
        activeEngine: AppPlaybackEngine.mpv,
      ),
    );
    final mpv = find.byKey(const ValueKey('player-playback-mpv'));
    final radio = find.byKey(const ValueKey('player-playback-radio'));
    final playbackInfoTitle = find.text('播放信息');
    final radioDetails = find.textContaining(
      RegExp(r'电台模式|Radio mode'),
      findRichText: true,
    );
    expect(playbackInfoTitle, findsNothing);
    expect(radioDetails, findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(mpv));
    await tester.pumpAndSettle();
    expect(playbackInfoTitle, findsNothing);
    expect(radioDetails, findsNothing);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(radio, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(playbackInfoTitle, findsNothing);
    expect(radioDetails, findsWidgets);
  });

  for (final layout in [
    PlayerTrackHeaderLayout.mobileLandscape,
    PlayerTrackHeaderLayout.cassetteLabel,
  ]) {
    testWidgets('compact header shows playback badges only on cassette labels: '
        '${layout.name}', (tester) async {
      final cassette = layout == PlayerTrackHeaderLayout.cassetteLabel;
      await tester.pumpWidget(
        _buildHeaderApp(
          _RadioHeaderController.new,
          width: cassette ? 180 : 360,
          height: cassette ? 38 : null,
          layout: layout,
          activeEngine: AppPlaybackEngine.mpv,
          locallyDecryptingTracks: Stream.value((
            id: 'track-1',
            platform: null,
          )),
        ),
      );
      await tester.pump();

      final badges = cassette ? findsOneWidget : findsNothing;
      expect(find.text('MPV'), findsNothing);
      expect(find.byIcon(Icons.code_rounded), badges);
      expect(find.byIcon(Icons.lock_open_rounded), badges);
      expect(find.byIcon(Icons.radio_rounded), badges);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in <double>[1.3, 2, 3]) {
    testWidgets('metadata fits a narrow header at text scale $scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildHeaderApp(
          _ShortArtistController.new,
          width: 260,
          artistSlotWidth: 176,
          textScaler: TextScaler.linear(scale),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final header = tester.getRect(
        find.byKey(const ValueKey<String>('player-track-header')),
      );
      final artist = tester.getRect(
        find.byKey(const ValueKey<String>('player-artist-slot')),
      );
      final quality = tester.getRect(
        find.byKey(const ValueKey<String>('player-quality-badge')),
      );
      final speed = tester.getRect(
        find.byKey(const ValueKey<String>('player-speed-badge')),
      );
      expect(artist.height, greaterThan(20));
      expect(artist.bottom, lessThanOrEqualTo(header.bottom));
      expect(quality.left, greaterThan(artist.right));
      expect(speed.right, lessThanOrEqualTo(header.right));
      expect(speed.bottom, lessThanOrEqualTo(header.bottom));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
  testWidgets('short artist stays static inside the fixed metadata slot', (
    tester,
  ) async {
    await tester.pumpWidget(_buildHeaderApp(_ShortArtistController.new));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-artist-static')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-artist-marquee')),
      findsNothing,
    );

    final slotRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-artist-slot')),
    );
    final qualityRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
    );
    final speedRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-speed-badge')),
    );
    expect(qualityRect.left, greaterThan(slotRect.right));
    expect(speedRect.left, greaterThan(qualityRect.right));

    final title = tester.widget<Text>(
      find.byKey(const ValueKey<String>('player-track-title')),
    );
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(find.text('不应显示的专辑'), findsNothing);
  });

  testWidgets(
    'tappable artist invokes its callback without resizing the slot',
    (tester) async {
      var tapCount = 0;
      await tester.pumpWidget(
        _buildHeaderApp(
          _ShortArtistController.new,
          onOpenArtist: () => tapCount++,
        ),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('player-artist-action')),
      );

      expect(tapCount, 1);
      expect(
        tester.getSize(
          find.byKey(const ValueKey<String>('player-artist-slot')),
        ),
        const Size(100, 20),
      );
    },
  );

  testWidgets('long artist uses marquee without resizing the slot', (
    tester,
  ) async {
    await tester.pumpWidget(_buildHeaderApp(_LongArtistController.new));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-artist-marquee')),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('player-artist-slot'))),
      const Size(100, 20),
    );

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('pending header displays target metadata in a fixed slot', (
    tester,
  ) async {
    await tester.pumpWidget(_buildHeaderApp(_PendingHeaderController.new));
    await tester.pump();

    expect(find.text('目标歌曲'), findsOneWidget);
    expect(find.text('目标歌手'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-track-preparing-indicator')),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('player-track-header'))),
      const Size(300, PlayerTrackHeader.layoutHeight),
    );
    expect(
      tester.getSize(
        find.byKey(const ValueKey<String>('player-track-preparing-slot')),
      ),
      const Size(26, 18),
    );
    expect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('player-speed-badge')),
      findsOneWidget,
    );
  });

  testWidgets(
    'mobile landscape combines title and artist without quality or speed badges',
    (tester) async {
      await tester.pumpWidget(
        _buildHeaderApp(
          _ShortArtistController.new,
          width: 600,
          layout: PlayerTrackHeaderLayout.mobileLandscape,
        ),
      );
      await tester.pump();

      expect(find.text('一首很长但必须省略的歌曲标题 - 歌手'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('player-landscape-track-static')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('player-landscape-track-marquee')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-artist-slot')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-quality-badge')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-speed-badge')),
        findsNothing,
      );
      final headerRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-track-header')),
      );
      final titleRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-landscape-track-static')),
      );
      expect(
        titleRect.left - headerRect.left,
        PlayerTrackHeader.mobileLandscapeContentInset,
      );
    },
  );

  testWidgets('cassette label fits title artist quality and speed', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHeaderApp(
        _ShortArtistController.new,
        width: 260,
        height: 44,
        layout: PlayerTrackHeaderLayout.cassetteLabel,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-cassette-track-header')),
      findsOneWidget,
    );
    expect(find.text('一首很长但必须省略的歌曲标题'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-cassette-artist')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-speed-badge')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'overflowing mobile landscape metadata pauses five seconds at its start',
    (tester) async {
      await tester.pumpWidget(
        _buildHeaderApp(
          _LongArtistController.new,
          width: 180,
          layout: PlayerTrackHeaderLayout.mobileLandscape,
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('player-landscape-track-static')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-landscape-track-marquee')),
        findsOneWidget,
      );

      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const ValueKey<String>('player-landscape-track-scroll')),
      );
      final controller = scroll.controller!;
      expect(controller.offset, 0);

      await tester.pump(const Duration(seconds: 4));
      expect(controller.offset, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(controller.offset, 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.offset, greaterThan(0));

      await tester.pump(const Duration(seconds: 60));
      expect(controller.offset, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}

Widget _buildHeaderApp(
  PlayerController Function() controllerFactory, {
  double width = 300,
  double artistSlotWidth = 100,
  TextScaler textScaler = TextScaler.noScaling,
  double? height,
  PlayerTrackHeaderLayout layout = PlayerTrackHeaderLayout.standard,
  AppPlaybackEngine activeEngine = AppPlaybackEngine.native,
  Stream<({String id, String? platform})?>? locallyDecryptingTracks,
  Stream<PlaybackTrackAudioInfo?>? playbackAudioInfo,
  Future<LocalAudioMetadata?> Function(String)? readLocalMetadata,
  VoidCallback? onOpenArtist,
}) {
  return ProviderScope(
    overrides: [
      playerControllerProvider.overrideWith(controllerFactory),
      activePlaybackEngineProvider.overrideWithValue(activeEngine),
      locallyDecryptingTrackProvider.overrideWith(
        (ref) => locallyDecryptingTracks ?? const Stream.empty(),
      ),
      playbackAudioInfoProvider.overrideWith(
        (ref) => playbackAudioInfo ?? const Stream.empty(),
      ),
      if (readLocalMetadata != null)
        localPlaybackMetadataProvider.overrideWith(
          (ref, path) => readLocalMetadata(path),
        ),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: height,
          child: PlayerTrackHeader(
            noTrackText: 'No track',
            artistSlotWidth: artistSlotWidth,
            onOpenArtist: onOpenArtist,
            onOpenQuality: _noop,
            onOpenSpeed: _noop,
            layout: layout,
          ),
        ),
      ),
    ),
  );
}

void _noop() {}

class _AudioStatusController extends PlayerController {
  _AudioStatusController({this.startOnline = false});

  final bool startOnline;

  @override
  PlayerPlaybackState build() => PlayerPlaybackState.initial(const [
    PlayerTrack(
      id: 'download',
      title: '一首很长但必须省略的歌曲标题',
      artist: '歌手',
      path: '/music/download.flac',
      platform: 'qq',
      format: 'flac',
      bitrate: 320,
    ),
    PlayerTrack(
      id: 'online',
      title: 'Online',
      platform: 'qq',
      format: 'flac',
      bitrate: 320,
    ),
  ]).copyWith(currentIndex: startOnline ? 1 : 0);

  void playRemoteTrack() => state = state.copyWith(currentIndex: 1);
  void playLocalTrack() => state = state.copyWith(currentIndex: 0);
}

abstract class _HeaderController extends PlayerController {
  String get artist;

  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(<PlayerTrack>[
      PlayerTrack(
        id: 'track-1',
        title: '一首很长但必须省略的歌曲标题',
        artist: artist,
        album: '不应显示的专辑',
      ),
    ]).copyWith(
      speed: 1.25,
      currentAvailableQualities: const <PlayerQualityOption>[
        PlayerQualityOption(
          name: 'SQ',
          quality: 500,
          format: 'flac',
          url: 'https://example.com/song.flac',
        ),
      ],
      currentSelectedQualityName: 'SQ',
    );
  }
}

class _ShortArtistController extends _HeaderController {
  @override
  String get artist => '歌手';
}

class _RadioHeaderController extends _ShortArtistController {
  @override
  PlayerPlaybackState build() => super.build().copyWith(isRadioMode: true);
}

class _LongArtistController extends _HeaderController {
  @override
  String get artist => '一位名字非常非常长并且会溢出固定槽位的歌手';
}

class _PendingHeaderController extends PlayerController {
  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(const <PlayerTrack>[
      PlayerTrack(id: 'current', title: '当前歌曲', artist: '当前歌手'),
      PlayerTrack(id: 'target', title: '目标歌曲', artist: '目标歌手'),
    ]).copyWith(
      requestedTrackIndex: 1,
      requestedTransitionId: 7,
      currentAvailableQualities: const <PlayerQualityOption>[
        PlayerQualityOption(
          name: 'SQ',
          quality: 500,
          format: 'flac',
          url: 'https://example.com/song.flac',
        ),
      ],
      currentSelectedQualityName: 'SQ',
    );
  }
}
