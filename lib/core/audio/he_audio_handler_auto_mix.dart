part of 'he_audio_handler.dart';

const _autoMixLookahead = Duration(seconds: 30);
const _autoMixFadeDuration = Duration(seconds: 4);
const _autoMixLatestStart = Duration(milliseconds: 3200);
const _autoMixMaxTrackDuration = Duration(minutes: 6);
const _autoMixVolumePeriod = Duration(milliseconds: 50);

class _AutoMixCandidate {
  _AutoMixCandidate({
    required this.player,
    required this.index,
    required this.track,
    required this.generation,
    required this.session,
    required this.permission,
  });

  final AudioPlayer player;
  final int index;
  final AudioTrack track;
  final int generation;
  final int session;
  final int permission;
  late final Future<void> preparation;
  _PreparedPlaybackSource? prepared;
  Duration? duration;
  Future<void>? starting;
}

class _AutoMixFade {
  _AutoMixFade({
    required this.player,
    required this.source,
    required this.start,
    required this.end,
  });

  final AudioPlayer player;
  final _CommittedPlaybackSource source;
  final Duration start;
  final Duration end;
  final elapsed = Stopwatch()..start();
  Timer? timer;
  Future<void>? spectrumTransfer;
  double progress = 0;
  bool updating = false;

  double get incomingGain => sin(progress * pi / 2);
  double get outgoingGain => cos(progress * pi / 2);
}

extension _HeAudioHandlerAutoMix on HeAudioHandler {
  int? _autoMixNextIndex(Duration position) {
    if (!_enableAutoMix || _autoMixFade != null) return null;
    final duration = _duration;
    final remaining = duration == null ? null : duration - position;
    final deadline = _sleepTimerDeadline;
    if (!_playIntent ||
        !_player.playing ||
        _player.processingState != ProcessingState.ready ||
        _playbackSpeed != 1 ||
        _singleLoopEnabled ||
        _isRadioMode ||
        _pendingIndex != null ||
        _desiredIndex != null ||
        _armedSourceGeneration != _sourceGeneration ||
        _committedPlaybackSource?.needsReload != false ||
        _tracks.length < 2 ||
        _committedIndex < 0 ||
        _committedIndex >= _tracks.length ||
        duration == null ||
        duration <= _autoMixFadeDuration * 2 ||
        duration > _autoMixMaxTrackDuration ||
        remaining == null ||
        remaining < _autoMixLatestStart ||
        remaining > _autoMixLookahead ||
        _sleepTimerWaitingForTrackEnd ||
        (deadline != null &&
            deadline.difference(_now()) <=
                remaining + const Duration(seconds: 1)) ||
        (_songListHasMore && _atTraversalEnd)) {
      return null;
    }

    // At the end of a shuffle cycle the normal completion path draws a new
    // order. Within a cycle the next index is already fixed.
    if (_shuffleEnabled && _atTraversalEnd) return null;
    final index = _shuffleEnabled
        ? _shuffleOrder[_shuffleCursor + 1]
        : (_committedIndex + 1) % _tracks.length;
    final current = _tracks[_committedIndex];
    final next = _tracks[index];
    final album = current.album?.trim().toLowerCase();
    if ((current.id == next.id && current.platform == next.platform) ||
        (album != null &&
            album.isNotEmpty &&
            album == next.album?.trim().toLowerCase() &&
            current.artist?.trim().toLowerCase() ==
                next.artist?.trim().toLowerCase())) {
      return null;
    }
    return index;
  }

  bool _ownsAutoMixCandidate(_AutoMixCandidate candidate, int? index) =>
      identical(_autoMixCandidate, candidate) &&
      index == candidate.index &&
      candidate.generation == _sourceGeneration &&
      candidate.session == globalTokenHolder.sessionRevision &&
      candidate.permission == _apiPermissionRevision &&
      identical(_tracks[candidate.index], candidate.track);

  void _updateAutoMix(Duration position) {
    final index = _autoMixNextIndex(position);
    var candidate = _autoMixCandidate;
    if (candidate != null && !_ownsAutoMixCandidate(candidate, index)) {
      _cancelAutoMixCandidate();
      candidate = null;
    }
    if (index == null || _failedAutoMixTarget == (_sourceGeneration, index)) {
      return;
    }
    final remaining = _duration! - position;
    if (candidate == null) {
      if (remaining <= _autoMixFadeDuration) return;
      final next = _AutoMixCandidate(
        player: _createAutoMixPlayer(),
        index: index,
        track: _tracks[index],
        generation: _sourceGeneration,
        session: globalTokenHolder.sessionRevision,
        permission: _apiPermissionRevision,
      );
      _autoMixCandidate = next;
      next.preparation = _prepareAutoMix(next);
      return;
    }
    if (candidate.duration != null &&
        candidate.starting == null &&
        remaining <= _autoMixFadeDuration) {
      candidate.starting = _startAutoMix(candidate);
    }
  }

  Future<void> _prepareAutoMix(_AutoMixCandidate candidate) async {
    try {
      final request = await _freezePlaybackRequest(candidate.track);
      if (!identical(_autoMixCandidate, candidate)) return;
      final prepared = await _planPlaybackSource(
        request,
        forceUrlRefresh: false,
        skipCacheLookup: false,
        disableCacheWrite: false,
      );
      candidate.prepared = prepared;
      if (!identical(_autoMixCandidate, candidate)) return;
      await candidate.player.setVolume(0);
      if (!identical(_autoMixCandidate, candidate)) return;
      final source = prepared.plan.source;
      final future =
          _setAudioSourceOverride?.call(source, candidate.player) ??
          candidate.player.setAudioSource(source);
      _sourceNativeFences[source]?.bind(candidate.player, future);
      final duration = await future;
      if (duration == null ||
          duration <= _autoMixFadeDuration * 2 ||
          duration > _autoMixMaxTrackDuration) {
        _rejectAutoMix(candidate);
        return;
      }
      candidate.duration = duration;
    } catch (error) {
      _rejectAutoMix(candidate, error);
    }
  }

  void _rejectAutoMix(_AutoMixCandidate candidate, [Object? error]) {
    if (!identical(_autoMixCandidate, candidate)) return;
    if (error != null) _logSourceFailure('auto_mix.prepare.failed', error);
    _failedAutoMixTarget = (candidate.generation, candidate.index);
    _cancelAutoMixCandidate();
  }

  Future<void> _startAutoMix(_AutoMixCandidate candidate) async {
    final prepared = candidate.prepared!;
    final generation = _sourceGeneration + 1;
    PlaybackSourceLease? lease;
    try {
      lease = await prepared.plan.commit(generation);
      final position = _currentPosition;
      if (lease == null) {
        _rejectAutoMix(candidate);
        return;
      }
      if (!_ownsAutoMixCandidate(candidate, _autoMixNextIndex(position)) ||
          candidate.player.processingState != ProcessingState.ready) {
        _rejectAutoMix(candidate);
        return;
      }

      final previous = _committedPlaybackSource!;
      _userVolume ??= _player.volume;
      final fade = _AutoMixFade(
        player: _player,
        source: previous,
        start: position,
        end: _duration!,
      );
      final transitionId = _beginTransition(preserveAutoMix: true);
      _autoMixCandidate = null;
      _autoMixFade = fade;
      _sourceGeneration = generation;
      _latestVisualizerFftCapture = null;
      _latestVisualizerSourceGeneration = null;
      final committed = _makeCommittedPlaybackSource(
        prepared,
        lease,
        generation: generation,
        transitionId: transitionId,
      );
      lease = null;
      _committedPlaybackSource = committed;
      _stoppedPlaybackPosition = Duration.zero;
      _player = candidate.player;
      _requestPlay(transitionId);
      _commitLoadedTrack(
        index: candidate.index,
        resolved: prepared.resolvedTrack,
        sourceTracks: _tracks,
        generation: generation,
        initialDuration: candidate.duration,
      );
      _bindPrimaryPlayer();
      _primaryPlayers.add(_player);
      fade.spectrumTransfer = _ensureSpectrumCaptureConvergence().catchError((
        Object error,
        StackTrace _,
      ) {
        _logSpectrumFailure('auto_mix.spectrum.transfer_failed', error);
      });
      fade.timer = Timer.periodic(
        _autoMixVolumePeriod,
        (_) => unawaited(_applyAutoMixVolumes(fade)),
      );
      unawaited(_notifyTrackChanged(prepared.resolvedTrack));
      unawaited(_loadLyricsForCurrentTrack(force: true));
      unawaited(_preloadNextTrackUrl(candidate.index));
      unawaited(_watchCommittedSource(prepared, committed));
    } catch (error) {
      _rejectAutoMix(candidate, error);
    } finally {
      try {
        await lease?.dispose();
        await prepared.plan.dispose();
      } catch (error) {
        _logSourceFailure('auto_mix.release.failed', error);
      }
    }
  }

  Future<void> _applyAutoMixVolumes(_AutoMixFade fade) async {
    if (!identical(_autoMixFade, fade) || fade.updating) return;
    if (fade.elapsed.elapsed >= _autoMixFadeDuration ||
        !fade.player.playing ||
        fade.player.processingState == ProcessingState.completed ||
        fade.player.position >= fade.end) {
      _finishAutoMixFade();
      return;
    }
    fade.progress =
        ((fade.player.position - fade.start).inMicroseconds /
                (fade.end - fade.start).inMicroseconds)
            .clamp(fade.progress, 1.0);
    final scale = _enableReplayGain
        ? fade.source.replayGain?.scale ?? 1.0
        : 1.0;
    final volume = (_userVolume! * scale).clamp(0.0, 1.0) * fade.outgoingGain;
    fade.updating = true;
    try {
      await Future.wait([fade.player.setVolume(volume), _syncSourceVolume()]);
    } catch (error) {
      if (identical(_autoMixFade, fade)) {
        _logSourceFailure('auto_mix.volume.failed', error);
        _finishAutoMixFade();
      }
    } finally {
      fade.updating = false;
    }
  }

  void _cancelAutoMix() {
    _cancelAutoMixCandidate();
    _finishAutoMixFade();
  }

  void _cancelAutoMixCandidate() {
    final candidate = _autoMixCandidate;
    if (candidate == null) return;
    _autoMixCandidate = null;
    _trackAutoMixCleanup(() async {
      try {
        try {
          await candidate.player.stop();
        } catch (error) {
          _logSourceFailure('auto_mix.stop.failed', error);
        }
        await candidate.preparation;
        await candidate.starting;
        await candidate.prepared?.plan.dispose();
      } finally {
        await candidate.player.dispose();
      }
    });
  }

  void _finishAutoMixFade() {
    final fade = _autoMixFade;
    if (fade == null) return;
    _autoMixFade = null;
    fade.timer?.cancel();
    _trackAutoMixCleanup(() async {
      try {
        // Silence the old deck immediately, then let the visualizer finish
        // detaching before the native player is released.
        try {
          await fade.player.pause();
        } finally {
          await fade.spectrumTransfer;
          await fade.player.stop();
        }
      } finally {
        try {
          await _disposeCommittedPlaybackSource(fade.source, needsReload: true);
        } finally {
          await fade.player.dispose();
        }
      }
    });
    unawaited(_syncSourceVolume());
  }

  void _trackAutoMixCleanup(Future<void> Function() cleanup) {
    late final Future<void> future;
    future = cleanup()
        .catchError((Object error, StackTrace _) {
          _logSourceFailure('auto_mix.release.failed', error);
        })
        .whenComplete(() => _autoMixCleanup.remove(future));
    _autoMixCleanup.add(future);
  }
}
