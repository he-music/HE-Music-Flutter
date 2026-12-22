import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../lyrics/domain/entities/lyric_request.dart';
import '../../domain/song_map.dart';
import '../providers/player_providers.dart';
import '../providers/song_map_provider.dart';
import 'player_progress_bar.dart';
import 'player_song_map.dart';

/// Shared by the player layouts and the fullscreen lyrics controls.
class PlayerFullscreenProgress extends ConsumerWidget {
  const PlayerFullscreenProgress({super.key, required this.onSeek});

  final Future<void> Function(Duration) onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songMapEnabled = ref.watch(
      appConfigProvider.select((config) => config.enableSongMap),
    );
    final progress = ref.watch(
      playerControllerProvider.select(
        (state) =>
            (duration: state.duration, enabled: !state.isTrackTransitioning),
      ),
    );
    final duration = progress.duration;
    final enabled = progress.enabled;
    if (songMapEnabled) {
      final source = ref.watch(
        playerControllerProvider.select((state) {
          final track = state.currentTrack;
          return (
            radio: state.isRadioMode,
            track: track == null
                ? null
                : LyricRequest(
                    trackId: track.id,
                    platform: track.platform,
                    localPath: track.path,
                  ),
          );
        }),
      );
      final track = source.track;
      final detailed =
          enabled &&
          !source.radio &&
          track != null &&
          duration > Duration.zero &&
          duration <= songMapMaximumDuration;
      final terrain = detailed
          ? ref.watch(
              songMapTerrainProvider((track: track, duration: duration)),
            )
          : buildSongMapTerrain(duration);
      final locale = ref.watch(
        appConfigProvider.select((config) => config.localeCode),
      );
      final config = ref.read(appConfigProvider).copyWith(localeCode: locale);
      return _SongMapPosition(
        key: ValueKey((track, duration)),
        terrain: terrain,
        duration: duration,
        enabled: enabled,
        onSeek: onSeek,
        title: AppI18n.t(config, 'settings.song_map'),
        sectionLabel: (kind) => AppI18n.t(
          config,
          'song_map.${kind == SongMapKind.lift ? 'verse' : kind.name}',
        ),
      );
    }
    return _StandardPosition(
      duration: duration,
      enabled: enabled,
      onSeek: onSeek,
    );
  }
}

class _SongMapPosition extends ConsumerStatefulWidget {
  const _SongMapPosition({
    super.key,
    required this.terrain,
    required this.duration,
    required this.enabled,
    required this.onSeek,
    required this.title,
    required this.sectionLabel,
  });

  final SongMapTerrain terrain;
  final Duration duration;
  final bool enabled;
  final Future<void> Function(Duration) onSeek;
  final String title;
  final String Function(SongMapKind) sectionLabel;

  @override
  ConsumerState<_SongMapPosition> createState() => _SongMapPositionState();
}

class _SongMapPositionState extends ConsumerState<_SongMapPosition> {
  late final ValueNotifier<Duration> _position;

  @override
  void initState() {
    super.initState();
    _position = ValueNotifier(ref.read(playerControllerProvider).position);
    ref.listenManual(
      playerControllerProvider.select((state) => state.position),
      (_, next) => _position.value = next,
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerSongMap(
      terrain: widget.terrain,
      duration: widget.duration,
      position: _position,
      enabled: widget.enabled,
      onSeek: widget.onSeek,
      title: widget.title,
      sectionLabel: widget.sectionLabel,
    );
  }
}

class _StandardPosition extends ConsumerWidget {
  const _StandardPosition({
    required this.duration,
    required this.enabled,
    required this.onSeek,
  });

  final Duration duration;
  final bool enabled;
  final Future<void> Function(Duration) onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(
      playerControllerProvider.select(
        (state) => (position: state.position, buffered: state.bufferedPosition),
      ),
    );
    return PlayerProgressBar(
      position: values.position,
      bufferedPosition: values.buffered,
      duration: duration,
      enabled: enabled,
      onSeek: onSeek,
    );
  }
}
