import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_playback_engine.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/player/app_player_style_bottom_sheet.dart';
import '../../../../core/audio/local_audio_metadata_reader.dart';
import '../../../../shared/widgets/app_sheet_header.dart';
import '../providers/player_audio_provider.dart';
import '../providers/player_providers.dart';
import 'player_metadata_badge.dart';

final localPlaybackMetadataProvider = FutureProvider.autoDispose
    .family<LocalAudioMetadata?, String>((ref, path) {
      return const LocalAudioMetadataReader().read(path, fetchLyrics: false);
    });

final _playbackStatusProvider = Provider.autoDispose((ref) {
  final source = ref.watch(
    playerControllerProvider.select(
      (state) => (
        radio: state.isRadioMode,
        hasTrack: state.displayTrack != null,
        track: state.isTrackTransitioning ? null : state.currentTrack,
      ),
    ),
  );
  final track = source.track;
  final platform = track?.platform?.trim();
  final key = track == null
      ? null
      : (id: track.id, platform: platform == '' ? null : platform);
  final decryptsLocally =
      key != null &&
      ref.watch(
        locallyDecryptingTrackProvider.select((state) => state.value == key),
      );
  final usesMpv =
      source.hasTrack &&
      ref.watch(activePlaybackEngineProvider) == AppPlaybackEngine.mpv;
  final mpv = usesMpv && key != null
      ? ref.watch(
          mpvPlaybackAudioInfoProvider.select((state) {
            final info = state.value;
            return info?.id == key.id && info?.platform == key.platform
                ? info?.audio
                : null;
          }),
        )
      : null;
  // Queue bitrate can be the requested quality, even for downloaded tracks.
  final path = track?.path?.trim();
  final local = path == null || path.isEmpty
      ? null
      : ref.watch(localPlaybackMetadataProvider(path)).value;
  final suffix = mpv?.codec != null || local == null || path == null
      ? ''
      : p.extension(path).toUpperCase();
  final bitrate = mpv?.bitrateKbps ?? local?.bitrate;
  final sampleRate = mpv?.sampleRateHz ?? local?.sampleRate;
  final approximate = mpv?.approximateBitrate == true ? '≈' : '';
  return (
    radio: source.radio,
    decryptsLocally: decryptsLocally,
    usesMpv: usesMpv,
    codec: mpv?.codec?.toUpperCase(),
    extension: suffix.isEmpty ? null : suffix.substring(1),
    bitrate: bitrate != null && bitrate > 0
        ? '$approximate$bitrate kbps'
        : null,
    sampleRate: sampleRate != null && sampleRate > 0
        ? '${sampleRate % 1000 == 0 ? sampleRate ~/ 1000 : sampleRate / 1000} kHz'
        : null,
  );
});

typedef _PlaybackStatus = ({
  bool radio,
  bool decryptsLocally,
  bool usesMpv,
  String? codec,
  String? extension,
  String? bitrate,
  String? sampleRate,
});

bool _hasStatus(_PlaybackStatus status) =>
    status.radio ||
    status.decryptsLocally ||
    status.usesMpv ||
    _hasAudioDetails(status);

bool _hasAudioDetails(_PlaybackStatus status) =>
    status.codec != null ||
    status.extension != null ||
    status.bitrate != null ||
    status.sampleRate != null;

class PlayerPlaybackStatusRow extends ConsumerWidget {
  const PlayerPlaybackStatusRow({super.key});

  static double _height(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(10) + 8).clamp(
        44.0,
        double.infinity,
      );

  static double watchHeight(BuildContext context, WidgetRef ref) =>
      ref.watch(_playbackStatusProvider.select(_hasStatus))
      ? _height(context)
      : 0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(_playbackStatusProvider);
    if (!_hasStatus(status)) return const SizedBox.shrink();

    final locale = ref.watch(appConfigProvider.select((s) => s.localeCode));
    String t(String key) => AppI18n.tByLocaleCode(locale, key);
    final audioLabel = [
      ?(status.codec ?? status.extension),
      ?status.bitrate,
    ].join(' · ');
    void showPlaybackInfo() => _showDetails(
      context,
      t('player.status.playback_info'),
      const _PlaybackInfoDetails(),
    );

    PlayerMetadataBadge badge({
      required String key,
      required String label,
      IconData? icon,
      VoidCallback? onTap,
    }) => PlayerMetadataBadge(
      key: ValueKey(key),
      label: label,
      icon: icon,
      largeTapTarget: true,
      showPressFeedback: false,
      onTap: onTap ?? showPlaybackInfo,
    );
    return SizedBox(
      key: const ValueKey('player-playback-status'),
      height: _height(context),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (status.radio)
              badge(
                key: 'player-playback-radio',
                label: t('player.status.radio'),
                icon: Icons.radio_rounded,
                onTap: () => _showDetails(
                  context,
                  t('player.status.radio'),
                  Text(t('player.status.radio_details')),
                ),
              ),
            if (status.decryptsLocally)
              badge(
                key: 'player-playback-decryption',
                label: t('player.status.decryption'),
                icon: Icons.lock_open_rounded,
              ),
            if (status.usesMpv) badge(key: 'player-playback-mpv', label: 'MPV'),
            if (_hasAudioDetails(status))
              badge(
                key: 'player-playback-audio',
                label: audioLabel.isEmpty
                    ? t('player.status.audio')
                    : audioLabel,
              ),
          ],
        ),
      ),
    );
  }
}

class _PlaybackInfoDetails extends ConsumerWidget {
  const _PlaybackInfoDetails();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(_playbackStatusProvider);
    final locale = ref.watch(appConfigProvider.select((s) => s.localeCode));
    String t(String key) => AppI18n.tByLocaleCode(locale, key);
    final details = [
      if (status.usesMpv) ('settings.playback_engine', 'MPV'),
      if (status.decryptsLocally)
        ('player.status.decryption_method', t('player.status.decryption')),
      if (status.codec case final codec?) ('player.status.codec', codec),
      if (status.extension case final extension?)
        ('player.status.file_extension', extension),
      if (status.bitrate case final bitrate?)
        ('player.status.bitrate', bitrate),
      if (status.sampleRate case final sampleRate?)
        ('player.status.sample_rate', sampleRate),
    ];
    if (details.isEmpty) {
      return Text(t('player.status.playback_info_unavailable'));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        for (final (label, value) in details)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: Text(t(label))),
              Expanded(child: Text(value, textAlign: TextAlign.end)),
            ],
          ),
      ],
    );
  }
}

void _showDetails(BuildContext context, String title, Widget details) {
  showPlayerStyledBottomSheet<void>(
    context: context,
    fitContent: true,
    builder: (context) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSheetHeader(title: title),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: details,
            ),
          ),
        ],
      ),
    ),
  );
}
