import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/audio/song_audio_source.dart';
import '../../../../core/audio/track_replay_gain.dart';
import '../../../../app/app_navigation_service.dart';
import '../../../../app/router/app_router.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../core/device/device_info_provider.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../../my/domain/entities/my_favorite_type.dart';
import '../../../my/presentation/providers/favorite_collection_status_providers.dart';
import '../../../my/presentation/providers/favorite_song_status_providers.dart';
import '../../../my/presentation/providers/my_overview_providers.dart';
import '../../../my/presentation/providers/my_playlist_shelf_providers.dart';
import '../../domain/entities/online_feature_state.dart';
import '../providers/online_providers.dart';

class SongUrlResolution {
  const SongUrlResolution({
    required this.url,
    required this.format,
    this.audioParams,
    this.replayGain,
  });

  final String url;
  final String format;
  final String? audioParams;
  final TrackReplayGain? replayGain;
}

class OnlineController extends Notifier<OnlineFeatureState> {
  int _generation = 0;
  @override
  OnlineFeatureState build() {
    ref.watch(authSessionRevisionProvider);
    ref.watch(appConfigProvider.select((config) => config.apiBaseUrl));
    _generation++;
    return OnlineFeatureState.initial;
  }

  Future<void> login({
    required String username,
    required String password,
  }) async {
    _validateNotEmpty(username, 'Username is required.');
    _validateNotEmpty(password, 'Password is required.');
    await _runAction(() async {
      final client = ref.read(onlineApiClientProvider);
      // 携带设备信息（await 确保首次使用时 Future 已完成）
      final deviceInfo = await ref.read(deviceInfoProvider.future);
      final response = await client.login(
        username: username,
        password: password,
        deviceInfo: deviceInfo.toApiMap(),
      );
      // 尝试提取双 token，回退到单 token
      final accessToken = _extractAccessToken(response);
      if (accessToken == null || accessToken.isEmpty) {
        throw const AppException(
          NetworkFailure('Token missing in login response.'),
        );
      }
      final refreshToken = _extractRefreshToken(response);
      final expiresAt = _extractExpiresAt(response);
      await _completeLoginWithTokens(accessToken, refreshToken, expiresAt);
      state = state.copyWith(message: 'Login success.', clearError: true);
    });
  }

  Future<void> loginWithToken(
    String token, {
    String? refreshToken,
    int? expiresAt,
  }) async {
    _validateNotEmpty(token, 'Token is required.');
    await _runAction(() async {
      await _completeLoginWithTokens(token, refreshToken, expiresAt);
      state = state.copyWith(message: 'Login success.', clearError: true);
    });
  }

  /// 登出：通知后端清除当前设备的 refresh_token，然后清除本地 token 和相关状态。
  Future<void> logout() async {
    final session = ref.read(authSessionRevisionProvider);
    try {
      final client = ref.read(onlineApiClientProvider);
      await client.logout();
    } catch (_) {
      // 登出接口失败不影响本地清理
    }
    if (!ref.mounted || ref.read(authSessionRevisionProvider) != session) {
      return;
    }
    ref.read(appConfigProvider.notifier).clearAuthToken();
    ref.invalidate(onlinePlatformsProvider);
    // 同步清理帐号数据，避免退出后短暂显示上一个帐号的资料。
    ref.read(myOverviewControllerProvider.notifier).clear();
    ref.invalidate(myCreatedPlaylistsProvider);
    ref.invalidate(myFavoritePlaylistsProvider);
    state = OnlineFeatureState.initial;
  }

  Future<void> fetchProfile() async {
    _requireLogin();
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      final profile = await client.fetchProfile();
      await Future.wait<void>(<Future<void>>[
        ref.read(favoriteSongStatusProvider.notifier).refresh(),
        ref.read(favoriteCollectionStatusProvider.notifier).refresh(),
      ]);
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        profile: profile,
        message: 'Profile fetched.',
        clearError: true,
      );
    });
  }

  Future<void> searchMusic({
    required String keyword,
    required String platform,
    String type = 'song',
  }) async {
    _validateNotEmpty(keyword, 'Keyword is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      final normalizedType = type.trim().toLowerCase();
      final results = normalizedType == 'song'
          ? (await client.searchSongs(
              keyword: keyword,
              platform: platform,
            )).items
          : (await client.searchMusic(
              keyword: keyword,
              platform: platform,
              type: type,
            )).items;
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        searchResults: results,
        message: 'Search completed: ${results.length} items.',
        clearError: true,
      );
    });
  }

  Future<String> fetchSongUrl({
    required String songId,
    required String platform,
    int? quality,
    String? format,
  }) async {
    final resolution = await resolveSongUrl(
      songId: songId,
      platform: platform,
      quality: quality,
      format: format,
    );
    return resolution.url;
  }

  Future<SongUrlResolution> resolveSongUrl({
    required String songId,
    required String platform,
    int? quality,
    String? format,
  }) async {
    _validateNotEmpty(songId, 'Song id is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    final client = ref.read(onlineApiClientProvider);
    final payload = await client.fetchSongUrl(
      songId: songId,
      platform: platform,
      quality: quality,
      format: format,
    );
    final source = SongAudioSource.fromPayload(
      payload,
      requestedFormat: format ?? 'mp3',
    );
    return SongUrlResolution(
      url: source.url,
      format: source.format,
      audioParams: source.audioParams,
      replayGain: source.replayGain,
    );
  }

  Future<String> createPlaylist(String name) async {
    _requireLogin();
    _validateNotEmpty(name, 'Playlist name is required.');
    return _runAction<String>(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      final response = await client.createPlaylist(name);
      if (!ref.mounted || generation != _generation) {
        throw StateError('Account session changed');
      }
      final id = '${response['id'] ?? ''}'.trim();
      if (id.isEmpty) {
        throw const FormatException('Created playlist response is missing id.');
      }
      state = state.copyWith(message: 'Playlist created.', clearError: true);
      return id;
    });
  }

  Future<void> togglePlaylistFavorite({
    required String playlistId,
    required String platform,
    required bool like,
    String? name,
    String? cover,
    String? creator,
  }) async {
    _requireLogin();
    _validateNotEmpty(playlistId, 'Playlist id is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      await client.togglePlaylistFavorite(
        playlistId: playlistId,
        platform: platform,
        like: like,
        name: name,
        cover: cover,
        creator: creator,
      );
      if (!ref.mounted || generation != _generation) return;
      final status = ref.read(favoriteCollectionStatusProvider.notifier);
      if (like) {
        status.add(
          type: MyFavoriteType.playlists,
          id: playlistId,
          platform: platform,
        );
      } else {
        status.remove(
          type: MyFavoriteType.playlists,
          id: playlistId,
          platform: platform,
        );
      }
      final action = like ? 'favorited' : 'unfavorited';
      state = state.copyWith(message: 'Playlist $action.', clearError: true);
    });
  }

  Future<void> toggleSongFavorite({
    required String songId,
    required String platform,
    required bool like,
  }) async {
    _requireLogin();
    _validateNotEmpty(songId, 'Song id is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      await client.toggleSongFavorite(
        songId: songId,
        platform: platform,
        like: like,
      );
      if (!ref.mounted || generation != _generation) return;
      final status = ref.read(favoriteSongStatusProvider.notifier);
      if (like) {
        status.addSong(songId: songId, platform: platform);
      } else {
        status.removeSong(songId: songId, platform: platform);
      }
      ref.invalidate(myCreatedPlaylistsProvider);
      await ref.read(myOverviewControllerProvider.notifier).refresh();
      final action = like ? 'favorited' : 'unfavorited';
      state = state.copyWith(message: 'Song $action.', clearError: true);
    });
  }

  Future<void> toggleAlbumFavorite({
    required String albumId,
    required String platform,
    required bool like,
    String? name,
    String? cover,
    List<Map<String, dynamic>>? artists,
  }) async {
    _requireLogin();
    _validateNotEmpty(albumId, 'Album id is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      await client.toggleAlbumFavorite(
        albumId: albumId,
        platform: platform,
        like: like,
        name: name,
        cover: cover,
        artists: artists,
      );
      if (!ref.mounted || generation != _generation) return;
      final status = ref.read(favoriteCollectionStatusProvider.notifier);
      if (like) {
        status.add(
          type: MyFavoriteType.albums,
          id: albumId,
          platform: platform,
        );
      } else {
        status.remove(
          type: MyFavoriteType.albums,
          id: albumId,
          platform: platform,
        );
      }
      final action = like ? 'favorited' : 'unfavorited';
      state = state.copyWith(message: 'Album $action.', clearError: true);
    });
  }

  Future<void> toggleArtistFavorite({
    required String artistId,
    required String platform,
    required bool like,
    String? name,
    String? cover,
  }) async {
    _requireLogin();
    _validateNotEmpty(artistId, 'Artist id is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      await client.toggleArtistFavorite(
        artistId: artistId,
        platform: platform,
        like: like,
        name: name,
        cover: cover,
      );
      if (!ref.mounted || generation != _generation) return;
      final status = ref.read(favoriteCollectionStatusProvider.notifier);
      if (like) {
        status.add(
          type: MyFavoriteType.artists,
          id: artistId,
          platform: platform,
        );
      } else {
        status.remove(
          type: MyFavoriteType.artists,
          id: artistId,
          platform: platform,
        );
      }
      final action = like ? 'favorited' : 'unfavorited';
      state = state.copyWith(message: 'Artist $action.', clearError: true);
    });
  }

  Future<void> fetchComments({
    required String resourceId,
    required String resourceType,
    required String platform,
  }) async {
    _validateNotEmpty(resourceId, 'Resource id is required.');
    _validateNotEmpty(resourceType, 'Resource type is required.');
    _validateNotEmpty(platform, 'Platform is required.');
    await _runAction(() async {
      final generation = _generation;
      final client = ref.read(onlineApiClientProvider);
      final comments = await client.fetchComments(
        resourceId: resourceId,
        resourceType: resourceType,
        platform: platform,
      );
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        comments: comments,
        message: 'Comments loaded: ${comments.length} items.',
        clearError: true,
      );
    });
  }

  Future<T> _runAction<T>(Future<T> Function() action) async {
    final generation = _generation;
    state = state.copyWith(loading: true, clearMessage: true, clearError: true);
    try {
      return await action();
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(error: error.toString());
      }
      rethrow;
    } finally {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(loading: false);
      }
    }
  }

  /// 提取 access_token：优先新格式，回退到旧格式 token 字段。
  String? _extractAccessToken(Map<String, dynamic> response) {
    final accessToken = response['access_token'];
    if (accessToken is String && accessToken.trim().isNotEmpty) {
      return accessToken.trim();
    }
    return _findToken(response);
  }

  String? _extractRefreshToken(Map<String, dynamic> response) {
    final refreshToken = response['refresh_token'];
    if (refreshToken is String && refreshToken.trim().isNotEmpty) {
      return refreshToken.trim();
    }
    return null;
  }

  int? _extractExpiresAt(Map<String, dynamic> response) {
    final expiresAt = response['expires_at'];
    if (expiresAt is int) return expiresAt;
    return null;
  }

  String? _findToken(Map<String, dynamic> response) {
    final direct = response['token'];
    if (direct is String) {
      return direct;
    }
    final data = response['data'];
    if (data is Map) {
      final value = data['token'];
      if (value is String) {
        return value;
      }
    }
    return null;
  }

  Future<void> _completeLoginWithTokens(
    String accessToken,
    String? refreshToken,
    int? expiresAt,
  ) async {
    final configController = ref.read(appConfigProvider.notifier);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      configController.setTokens(accessToken, refreshToken, expiresAt ?? 0);
    } else {
      configController.setAuthToken(accessToken);
    }
    ref.invalidate(onlinePlatformsProvider);
    await Future.wait<void>(<Future<void>>[
      ref.read(favoriteSongStatusProvider.notifier).refresh(),
      ref.read(favoriteCollectionStatusProvider.notifier).refresh(),
    ]);
  }

  void _requireLogin() {
    if (ref.read(appConfigProvider).authToken?.isNotEmpty == true) return;
    final router = ref.read(appRouterProvider);
    final location = router.routeInformationProvider.value.uri.toString();
    if (Uri.parse(location).path != AppRoutes.login) {
      router.push<void>(buildLoginLocation(location));
    }
    throw const AppException(ValidationFailure('请先登录'));
  }

  void _validateNotEmpty(String input, String message) {
    if (input.trim().isNotEmpty) {
      return;
    }
    throw AppException(ValidationFailure(message));
  }
}
