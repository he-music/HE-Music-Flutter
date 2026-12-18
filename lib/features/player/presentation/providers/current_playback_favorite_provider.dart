import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../shared/utils/favorite_song_key.dart';
import '../../../my/presentation/providers/favorite_song_status_providers.dart';
import 'player_providers.dart';

typedef CurrentPlaybackFavorite = ({
  String id,
  String platform,
  bool liked,
  int authRevision,
});

final currentPlaybackFavoriteProvider = Provider<CurrentPlaybackFavorite?>((
  ref,
) {
  if (!ref.watch(
    appConfigProvider.select(
      (config) => config.authToken?.trim().isNotEmpty ?? false,
    ),
  )) {
    return null;
  }
  final song = ref.watch(
    playerControllerProvider.select((state) {
      final track = state.currentTrack;
      final id = track?.id.trim() ?? '';
      final platform = track?.platform?.trim() ?? '';
      if (state.isTrackTransitioning ||
          id.isEmpty ||
          platform.isEmpty ||
          platform == 'local') {
        return null;
      }
      return (id: id, platform: platform);
    }),
  );
  if (song == null) return null;
  final key = buildFavoriteSongKey(songId: song.id, platform: song.platform);
  final liked = ref.watch(
    favoriteSongStatusProvider.select(
      (status) => status.ready ? status.songKeys.contains(key) : null,
    ),
  );
  return liked == null
      ? null
      : (
          id: song.id,
          platform: song.platform,
          liked: liked,
          authRevision: ref.watch(authSessionRevisionProvider),
        );
});
