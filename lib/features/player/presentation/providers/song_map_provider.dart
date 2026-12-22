import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/audio/audio_handler_player_adapter.dart';
import '../../../../core/audio/song_map_energy_reader.dart';
import '../../../lyrics/domain/entities/lyric_request.dart';
import '../../../lyrics/presentation/providers/lyrics_providers.dart';
import '../../domain/song_map.dart';
import 'player_audio_provider.dart';

typedef SongMapInput = ({LyricRequest track, Duration duration});

final _energyReaderProvider = Provider((ref) => SongMapEnergyReader());

final _songMapEnergyProvider = FutureProvider.autoDispose
    .family<List<double>, SongMapInput>((ref, input) async {
      final player = ref.watch(audioPlayerPortProvider);
      if (player is! AudioHandlerPlayerAdapter) return const [];
      final job = ref.read(_energyReaderProvider).start();
      ref.onDispose(job.cancel);
      final uri = await player.songMapFile(input.track);
      return uri == null ? const [] : job.read(uri, input.duration);
    });

final songMapTerrainProvider = Provider.autoDispose
    .family<SongMapTerrain, SongMapInput>((ref, input) {
      final lyric = ref.watch(currentLyricStoreProvider).asData?.value;
      final energy = ref.watch(_songMapEnergyProvider(input)).asData?.value;
      return buildSongMapTerrain(
        input.duration,
        lyrics: lyric?.request == input.track
            ? lyric?.document.asData?.value
            : null,
        energy: energy ?? const [],
        confirmChorusWithEnergy: input.track.localPath?.isNotEmpty ?? false,
      );
    });
