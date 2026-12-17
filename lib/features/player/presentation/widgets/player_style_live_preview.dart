import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/player/app_player_style_models.dart';
import '../../../../app/theme/player/app_player_style_registry.dart';
import '../../../../core/audio/audio_spectrum_frame.dart';
import '../../../lyrics/domain/entities/lyric_document.dart';
import '../../../lyrics/domain/entities/lyric_line.dart';
import '../../../lyrics/domain/entities/lyric_request.dart';
import '../../../lyrics/presentation/providers/lyrics_providers.dart';
import '../../domain/entities/player_playback_state.dart';
import '../../domain/entities/player_track.dart';
import '../controllers/player_controller.dart';
import '../controllers/realtime_spectrum_controller.dart';
import '../helpers/player_artwork_helper.dart';
import '../providers/player_providers.dart';
import '../styles/player_style_stage.dart';
import 'cadenza_lyric_page.dart';
import 'fold_lyric_page.dart';
import 'cinema_lyric_page.dart';
import 'monet_lyric_page.dart';
import 'partita_lyric_page.dart';
import 'tilt_lyric_page.dart';
import 'star_tunnel_lyric_page.dart';
import 'kinetic_lyric_page.dart';
import 'fifty_two_hz_lyric_page.dart';
import 'pendolo_lyric_page.dart';
import 'claddagh_lyric_page.dart';
import 'player_backdrop.dart';
import 'player_lyric_page.dart';

/// 播放器样式选择面板中的双屏组合预览。
///
/// 封面页和歌词页都使用固定逻辑画布渲染后整体缩放，避免真实播放器组件
/// 被狭窄约束挤压变形。
class PlayerStyleLivePreview extends StatelessWidget {
  const PlayerStyleLivePreview({
    required this.stageId,
    required this.backdropId,
    required this.lyricsId,
    required this.localeCode,
    this.track,
    this.previewWidth = 96,
    super.key,
  });

  final String stageId;
  final String backdropId;
  final String lyricsId;
  final String localeCode;
  final PlayerTrack? track;
  final double previewWidth;

  @override
  Widget build(BuildContext context) {
    final previewTrack = track ?? _demoTrack;
    return ProviderScope(
      overrides: [
        playerControllerProvider.overrideWith(
          () => _PreviewPlayerController(previewTrack),
        ),
        realtimeSpectrumControllerProvider.overrideWith(
          _PreviewSpectrumController.new,
        ),
      ],
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Flexible(
            child: _PreviewPane(
              width: previewWidth,
              label: AppI18n.tByLocaleCode(
                localeCode,
                'player.style.preview.cover',
              ),
              frameKey: const ValueKey<String>(
                'player-style-live-preview-cover-frame',
              ),
              child: _CoverStagePreview(
                key: const ValueKey<String>('player-style-preview-cover'),
                track: previewTrack,
                stageId: stageId,
                backdropId: backdropId,
                demoImageBackdrop: track == null,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: _PreviewPane(
              width: previewWidth,
              label: AppI18n.tByLocaleCode(
                localeCode,
                'player.style.preview.lyrics',
              ),
              frameKey: const ValueKey<String>(
                'player-style-live-preview-lyrics-frame',
              ),
              child: _LyricStagePreview(
                key: const ValueKey<String>('player-style-preview-lyrics'),
                track: previewTrack,
                backdropId: backdropId,
                demoImageBackdrop: track == null,
                lyricsId: lyricsId,
                localeCode: localeCode,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const PlayerTrack _demoTrack = PlayerTrack(
  id: 'preview-track',
  title: '城市回声',
  artist: '林诺',
  album: '信号房间',
  platform: 'preview',
);

/// 预览用模拟频谱控制器：输出固定波形，不依赖播放器音频。
class _PreviewSpectrumController extends RealtimeSpectrumController {
  @override
  RealtimeSpectrumState build() {
    final bands = List<double>.generate(AudioSpectrumFrame.bandCount, (index) {
      final base = math.sin(index * 0.42).abs();
      final detail = math.cos(index * 0.17 + 0.6).abs();
      return (0.16 + base * detail * 0.72 + (index % 7) * 0.03).clamp(0.0, 1.0);
    }, growable: false);
    return RealtimeSpectrumState(
      status: RealtimeSpectrumStatus.running,
      bands: List<double>.unmodifiable(bands),
    );
  }

  @override
  void setConsumerVisible(bool visible) {}
}

/// 预览用播放控制器：返回固定播放位置，避免接入真实音频引擎。
class _PreviewPlayerController extends PlayerController {
  _PreviewPlayerController(this.track);

  final PlayerTrack track;

  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(<PlayerTrack>[track]).copyWith(
      position: const Duration(seconds: 6),
      duration: track.duration ?? const Duration(minutes: 3, seconds: 48),
    );
  }

  @override
  Future<void> initialize() async {}
}

const LyricDocument _demoLyricDocument = LyricDocument(
  lines: <LyricLine>[
    LyricLine(
      start: Duration(seconds: 0),
      end: Duration(seconds: 4),
      text: '城市回声',
    ),
    LyricLine(
      start: Duration(seconds: 4),
      end: Duration(seconds: 9),
      text: '玻璃天台',
      translation: 'Glass Rooftop',
    ),
    LyricLine(
      start: Duration(seconds: 9),
      end: Duration(seconds: 14),
      text: '低频大厅',
      translation: 'Low Frequency Hall',
      tokens: <LyricToken>[
        LyricToken(
          text: '低频',
          startOffset: Duration.zero,
          duration: Duration(seconds: 1),
        ),
        LyricToken(
          text: '大厅',
          startOffset: Duration(seconds: 1),
          duration: Duration(seconds: 4),
        ),
      ],
    ),
    LyricLine(start: Duration(seconds: 14), text: '信号房间'),
  ],
);

const Duration _demoLyricPosition = Duration(seconds: 6);
const LyricRequest _demoLyricRequest = LyricRequest(
  trackId: 'preview-track',
  platform: 'preview',
);

class _PreviewBackdrop extends ConsumerWidget {
  const _PreviewBackdrop({
    required this.backdropKind,
    required this.imageProvider,
    required this.track,
    required this.demoImageBackdrop,
  });

  final AppPlayerBackdropKind backdropKind;
  final ImageProvider<Object>? imageProvider;
  final PlayerTrack track;
  final bool demoImageBackdrop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (demoImageBackdrop && backdropKind.supportsLyricBrightness) {
      final albumCover = backdropKind == AppPlayerBackdropKind.albumCover;
      return Image.asset(
        AppPlayerBackdropRegistry.instance
            .resolve(
              albumCover
                  ? AppPlayerBackdropRegistry.albumCoverId
                  : AppPlayerBackdropRegistry.artistPhotoId,
            )
            .metadata
            .previewAsset,
        key: ValueKey<String>(
          albumCover
              ? 'player-style-demo-album-cover'
              : 'player-style-demo-artist-photo',
        ),
        fit: BoxFit.cover,
      );
    }
    return PlayerBackdrop(
      backdropKind: backdropKind,
      appearance: ref.watch(
        appConfigProvider.select((s) => s.playerAppearance),
      ),
      imageProvider: imageProvider,
      track: track,
      isPortrait: true,
    );
  }
}

class _CoverStagePreview extends StatelessWidget {
  const _CoverStagePreview({
    required this.track,
    required this.stageId,
    required this.backdropId,
    this.demoImageBackdrop = false,
    super.key,
  });

  final PlayerTrack track;
  final String stageId;
  final String backdropId;
  final bool demoImageBackdrop;

  @override
  Widget build(BuildContext context) {
    final stage = AppPlayerStageRegistry.instance.resolve(stageId);
    final backdrop = AppPlayerBackdropRegistry.instance.resolve(backdropId);
    final imageProvider = artworkProvider(track.artworkUrl, track.artworkBytes);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _PreviewBackdrop(
          backdropKind: backdrop.backdropKind,
          imageProvider: imageProvider,
          track: track,
          demoImageBackdrop: demoImageBackdrop,
        ),
        PlayerStyleStage(
          stageKind: stage.stageKind,
          track: track,
          maxWidth: stage.stageMaxWidth,
        ),
      ],
    );
  }
}

class _LyricStagePreview extends StatelessWidget {
  const _LyricStagePreview({
    required this.track,
    required this.backdropId,
    this.demoImageBackdrop = false,
    required this.lyricsId,
    required this.localeCode,
    super.key,
  });

  final PlayerTrack track;
  final String backdropId;
  final bool demoImageBackdrop;
  final String lyricsId;
  final String localeCode;

  @override
  Widget build(BuildContext context) {
    final backdrop = AppPlayerBackdropRegistry.instance.resolve(backdropId);
    final lyrics = AppPlayerLyricsRegistry.instance.resolve(lyricsId);
    final imageProvider = artworkProvider(track.artworkUrl, track.artworkBytes);
    final emptyText = AppI18n.tByLocaleCode(localeCode, 'player.lyrics.empty');
    return ProviderScope(
      overrides: [
        currentLyricDocumentProvider.overrideWithValue(
          const AsyncData<LyricDocument>(_demoLyricDocument),
        ),
        displayedLyricDocumentProvider.overrideWithValue(
          const AsyncData<LyricDocument>(_demoLyricDocument),
        ),
        currentLyricRequestProvider.overrideWithValue(_demoLyricRequest),
        lyricPositionProvider.overrideWithValue(
          lyrics.lyricsKind == AppPlayerLyricsKind.kinetic
              ? const Duration(milliseconds: 9700)
              : _demoLyricPosition,
        ),
        lyricPlaybackActiveProvider.overrideWithValue(false),
      ],
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _PreviewBackdrop(
            backdropKind: backdrop.backdropKind,
            imageProvider: imageProvider,
            track: track,
            demoImageBackdrop: demoImageBackdrop,
          ),
          _buildLyricHost(lyrics.lyricsKind, emptyText),
        ],
      ),
    );
  }

  Widget _buildLyricHost(AppPlayerLyricsKind kind, String emptyText) {
    return switch (kind) {
      AppPlayerLyricsKind.legacy => PlayerLyricPage(
        emptyText: emptyText,
        onSeek: null,
        artworkUrl: track.artworkUrl,
        artworkBytes: track.artworkBytes,
        center: false,
      ),
      AppPlayerLyricsKind.monet => MonetLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.fold => FoldLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.cinema => CinemaLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.partita => PartitaLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
        breathingEnabled: true,
      ),
      AppPlayerLyricsKind.cadenza => CadenzaLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.tilt => TiltLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.starTunnel => StarTunnelLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.kinetic => KineticLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.fiftyTwoHz => const FiftyTwoHzLyricPage(),
      AppPlayerLyricsKind.pendolo => PendoloLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
      AppPlayerLyricsKind.claddagh => CladdaghLyricPage(
        emptyText: emptyText,
        onSeek: null,
        palette: null,
      ),
    };
  }
}

class _PreviewPane extends StatelessWidget {
  const _PreviewPane({
    required this.width,
    required this.label,
    required this.frameKey,
    required this.child,
  });

  final double width;
  final String label;
  final Key frameKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _PreviewPhoneFrame(frameKey: frameKey, width: width, child: child),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

class _PreviewPhoneFrame extends StatelessWidget {
  const _PreviewPhoneFrame({
    required this.frameKey,
    required this.width,
    required this.child,
  });

  static const Size _logicalSize = Size(360, 640);
  final double width;

  final Key frameKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mediaQuery = MediaQuery.of(context);
    return RepaintBoundary(
      key: frameKey,
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF101313),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: theme.colorScheme.outlineVariant),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: theme.colorScheme.shadow.withValues(alpha: 0.16),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox.fromSize(
                    size: _logicalSize,
                    child: MediaQuery(
                      data: mediaQuery.copyWith(
                        size: _logicalSize,
                        padding: EdgeInsets.zero,
                        viewPadding: EdgeInsets.zero,
                        viewInsets: EdgeInsets.zero,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-size production composition used to export the style picker assets.
class PlayerStyleComponentPreview extends StatelessWidget {
  const PlayerStyleComponentPreview({
    required this.axis,
    required this.optionId,
    this.artistPhotoPreviewImage,
    this.albumCoverPreviewImage,
    super.key,
  });

  final String axis;
  final String optionId;
  final ImageProvider<Object>? artistPhotoPreviewImage;
  final ImageProvider<Object>? albumCoverPreviewImage;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        playerControllerProvider.overrideWith(
          () => _PreviewPlayerController(_demoTrack),
        ),
        realtimeSpectrumControllerProvider.overrideWith(
          _PreviewSpectrumController.new,
        ),
      ],
      child: switch (axis) {
        'stage' => _CoverStagePreview(
          track: _demoTrack,
          stageId: optionId,
          backdropId: AppPlayerBackdropRegistry.coverGradientId,
        ),
        'backdrop' =>
          optionId == AppPlayerBackdropRegistry.artistPhotoId &&
                  artistPhotoPreviewImage != null
              ? Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Image(image: artistPhotoPreviewImage!, fit: BoxFit.cover),
                    ColoredBox(color: Colors.black.withValues(alpha: 0.20)),
                  ],
                )
              : PlayerBackdrop(
                  backdropKind: AppPlayerBackdropRegistry.instance
                      .resolve(optionId)
                      .backdropKind,
                  imageProvider: albumCoverPreviewImage,
                  track: _demoTrack,
                  isPortrait: true,
                ),
        _ => _LyricStagePreview(
          track: _demoTrack,
          backdropId: AppPlayerBackdropRegistry.coverGradientId,
          lyricsId: optionId,
          localeCode: 'zh',
        ),
      },
    );
  }
}
