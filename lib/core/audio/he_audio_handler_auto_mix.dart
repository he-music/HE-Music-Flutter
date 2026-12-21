part of 'he_audio_handler.dart';

final _autoMixLookahead = maximumMixOverlap + const Duration(seconds: 5);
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
  final cancelAnalysis = Completer<void>();
  late final Future<void> preparation;
  _PreparedPlaybackSource? prepared;
  Duration? duration;
  Future<void>? starting;
  Duration cue = Duration.zero;
  bool seeking = false;
  final beats = AutoMixBeatTracker();
  MixTrackRead? trackRead;
  MixProfile? head;
  MixProfile? tail;
  Duration? intro;
  Duration? outro;
  int analysisRevision = 0;
  (LyricDocument, int, Duration)? analyzedLyrics;
  LyricRequest get request => LyricRequest(
    trackId: track.id,
    platform: track.platform,
    localPath: track.path,
  );
}

class _AutoMixFade {
  _AutoMixFade({
    required this.player,
    required this.source,
    required this.start,
    required this.end,
    required this.speed,
    required this.curve,
    required this.rate,
  });

  final AudioPlayer player;
  final _CommittedPlaybackSource source;
  final Duration start;
  final Duration end;
  final double speed;
  final MixCurve curve;
  final double rate;
  int bassStep = 0;
  bool bassRestored = false;
  final elapsed = Stopwatch()..start();
  Timer? timer;
  Future<void>? spectrumTransfer;
  double progress = 0;
  bool updating = false;

  double get incomingGain => sin(curve.position(progress) * pi / 2);
  double get outgoingGain => cos(curve.position(progress) * pi / 2);
}

extension _HeAudioHandlerAutoMix on HeAudioHandler {
  int? _autoMixNextIndex(Duration position, {bool includeEarly = false}) {
    if (!_enableAutoMix || _autoMixFade != null) return null;
    final duration = _duration;
    final remaining = duration == null ? null : duration - position;
    final deadline = _sleepTimerDeadline;
    if (!_playIntent ||
        !_player.playing ||
        _player.processingState != ProcessingState.ready ||
        !_playbackSpeed.isFinite ||
        _playbackSpeed <= 0 ||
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
        remaining == null ||
        remaining <= Duration.zero ||
        (_autoMixCandidate == null &&
            remaining < minimumMixOverlap * _playbackSpeed) ||
        (!includeEarly && remaining > _autoMixLookahead * _playbackSpeed) ||
        _sleepTimerWaitingForTrackEnd ||
        (deadline != null &&
            deadline.difference(_now()) <=
                remaining * (1 / _playbackSpeed) +
                    const Duration(seconds: 1)) ||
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
    if (current.id == next.id && current.platform == next.platform) {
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
    final needsProfile = _currentTrackRead?.duration != _duration;
    var index = _autoMixNextIndex(position, includeEarly: needsProfile);
    if (needsProfile && index != null) {
      final duration = _duration!;
      _currentTrackRead?.cancel();
      _currentTrackRead = _trackReader.schedule(_player.audioSource, duration);
      if (duration - position > _autoMixLookahead * _playbackSpeed) {
        index = null;
      }
    }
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
      final player = _createAutoMixPlayer()
        ..handleAudioSessionActivation = _player.handleAudioSessionActivation;
      final next = _AutoMixCandidate(
        player: player,
        index: index,
        track: _tracks[index],
        generation: _sourceGeneration,
        session: globalTokenHolder.sessionRevision,
        permission: _apiPermissionRevision,
      );
      _autoMixCandidate = next;
      next.preparation = _prepareAutoMix(next);
      if (MpvAudioPlatform.active != null) _setMixSpectrum(true);
      return;
    }
    final incomingDuration = candidate.duration;
    if (incomingDuration == null ||
        candidate.starting != null ||
        candidate.seeking) {
      return;
    }
    final lyrics = (_currentLyricDocument, _currentLyricOffset, _duration!);
    if (candidate.analyzedLyrics != lyrics) {
      candidate.analyzedLyrics = lyrics;
      candidate.outro = analyzeVocals(
        _effectiveLyricDocument,
        _duration!,
      )?.outro;
    }
    final plan = planAutoMix(
      outgoingDuration: _duration!,
      incomingDuration: incomingDuration,
      speed: _playbackSpeed,
      intro: candidate.intro,
      outro: candidate.outro,
      beats: candidate.beats.gridAt(position),
      tail: candidate.tail,
      head: candidate.head,
      outgoingProfile: _currentTrackRead?.profile,
      incomingProfile: candidate.trackRead?.profile,
    );
    if (plan.overlap == Duration.zero) return;
    // Pre-cue the muted deck using the actual plan. If later analysis changes
    // the cue, serialize the seeks before allowing playback to start.
    if (candidate.cue != plan.seek) {
      unawaited(_cueAutoMix(candidate, plan.seek));
      return;
    }
    if (remaining <= plan.overlap + plan.trim) {
      candidate.starting = _startAutoMix(candidate, plan);
    }
  }

  Future<void> _cueAutoMix(_AutoMixCandidate candidate, Duration cue) async {
    candidate.seeking = true;
    try {
      await candidate.player.seek(cue);
      candidate.cue = cue;
      candidate.seeking = false;
    } catch (error) {
      _rejectAutoMix(candidate, error);
    }
  }

  Future<void> _readMixEdge(_AutoMixCandidate candidate, bool tail) async {
    final player = tail ? _player : candidate.player;
    final duration = tail ? _duration : candidate.duration;
    if (duration == null) return;
    try {
      final edge = await _mixProfiles.read(
        player,
        duration,
        tail,
        candidate.session,
        candidate.permission,
        cancelled: candidate.cancelAnalysis.future,
      );
      if (!identical(_autoMixCandidate, candidate) ||
          candidate.starting != null) {
        return;
      }
      if (tail) {
        candidate.tail = edge;
      } else {
        candidate.head = edge;
      }
    } catch (error) {
      _logSourceFailure('auto_mix.analysis.failed', error);
    }
  }

  void _setMixSpectrum(bool target) {
    if (_mixSpectrumTarget == target) return;
    _mixSpectrumTarget = target;
    unawaited(
      _ensureSpectrumCaptureConvergence().catchError((Object error) {
        _logSpectrumFailure('auto_mix.spectrum.failed', error);
      }),
    );
  }

  void _invalidateMixLyrics(String? key) {
    _autoMixVocals.removeWhere(
      (k, _) => key == null || lyricStorageKey(k.$1) == key,
    );
    final candidate = _autoMixCandidate;
    if (candidate == null ||
        candidate.duration == null ||
        (key != null && lyricStorageKey(candidate.request) != key)) {
      return;
    }
    candidate.intro = null;
    unawaited(_analyzeIncoming(candidate));
  }

  Future<void> _analyzeIncoming(_AutoMixCandidate candidate) async {
    final revision = ++candidate.analysisRevision;
    bool current() =>
        identical(_autoMixCandidate, candidate) &&
        candidate.analysisRevision == revision &&
        candidate.starting == null &&
        candidate.session == globalTokenHolder.sessionRevision &&
        candidate.permission == _apiPermissionRevision;
    final request = candidate.request;
    final key = (
      request,
      candidate.duration!,
      candidate.session,
      candidate.permission,
    );
    final cached = _autoMixVocals.remove(key);
    if (cached != null) {
      _autoMixVocals[key] = cached;
      candidate.intro = cached.intro;
      return;
    }
    try {
      final document = await _fetchLyrics(
        trackId: request.trackId,
        platform: request.platform,
        localPath: request.localPath,
        quiet: true,
      ).timeout(const Duration(seconds: 5));
      if (!current() || document.isEmpty) return;
      var correction = 0;
      try {
        correction = await _lyricStore
            .readOffset(request, manual: document.source == LyricSource.manual)
            .timeout(const Duration(seconds: 1));
      } catch (_) {
        // Keep the embedded LRC timing if the local correction is unavailable.
      }
      if (!current()) return;
      final vocals = analyzeVocals(
        document.withAdditionalOffset(correction),
        candidate.duration!,
      );
      if (vocals == null) return;
      candidate.intro = vocals.intro;
      if (_autoMixVocals.length >= 64) {
        _autoMixVocals.remove(_autoMixVocals.keys.first);
      }
      _autoMixVocals[key] = vocals;
    } catch (_) {
      // Optional analysis must not reject a prepared, playable source.
    }
  }

  Future<void> _prepareAutoMix(_AutoMixCandidate candidate) async {
    try {
      unawaited(_readMixEdge(candidate, true));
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
      if (_playbackSpeed != 1) {
        await candidate.player.setSpeed(_playbackSpeed);
        if (!identical(_autoMixCandidate, candidate)) return;
      }
      final source = prepared.plan.source;
      final future =
          _setAudioSourceOverride?.call(source, candidate.player) ??
          candidate.player.setAudioSource(source);
      _sourceNativeFences[source]?.bind(candidate.player, future);
      final duration = await future;
      if (!identical(_autoMixCandidate, candidate)) return;
      if (duration == null || duration <= Duration.zero) {
        _rejectAutoMix(candidate);
        return;
      }
      candidate.duration = duration;
      unawaited(_readMixEdge(candidate, false));
      candidate.trackRead = _trackReader.schedule(
        candidate.player.audioSource,
        duration,
      );
      unawaited(_analyzeIncoming(candidate));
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

  Future<void> _startAutoMix(
    _AutoMixCandidate candidate,
    AutoMixPlan plan,
  ) async {
    final prepared = candidate.prepared!;
    final generation = _sourceGeneration + 1;
    PlaybackSourceLease? lease;
    try {
      final player = candidate.player;
      final period = plan.syncPeriod;
      bool aligned(Duration incoming) =>
          period == null ||
          mixPhaseAligned(
            plan,
            period,
            _duration! - _currentPosition,
            incoming,
          );
      final onTime = aligned(plan.seek);
      var rate = onTime ? plan.rate : 1.0;
      var curve = onTime ? plan.curve : MixCurve.blend;
      if (rate != 1) {
        await player.setSpeed(_playbackSpeed * rate);
        if (!identical(_autoMixCandidate, candidate)) return;
      }
      final started = await player.confirmPlaybackStart(
        () => _playOverride?.call(player) ?? player.play(),
      );
      if (!started ||
          !_ownsAutoMixCandidate(
            candidate,
            _autoMixNextIndex(_currentPosition),
          )) {
        _rejectAutoMix(candidate);
        return;
      }
      // Starting a native deck can itself introduce an offset, even at 1x.
      if (onTime && !aligned(player.position)) {
        curve = MixCurve.blend;
        if (rate != 1) {
          rate = 1;
          await player.setSpeed(_playbackSpeed);
          if (!identical(_autoMixCandidate, candidate)) return;
        }
      }
      if (curve == MixCurve.bassSwap) {
        if (!await _applyDeckBass(player, 24)) curve = MixCurve.blend;
        if (!identical(_autoMixCandidate, candidate)) return;
      }
      lease = await prepared.plan.commit(generation);
      final position = _currentPosition;
      if (lease == null) {
        _rejectAutoMix(candidate);
        return;
      }
      if (!_ownsAutoMixCandidate(candidate, _autoMixNextIndex(position)) ||
          !player.playing ||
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
        end: _duration! - plan.trim > position
            ? _duration! - plan.trim
            : _duration!,
        speed: _playbackSpeed,
        rate: rate,
        curve: curve,
      );
      final transitionId = _beginTransition(preserveAutoMix: true);
      candidate.cancelAnalysis.complete();
      _currentTrackRead?.cancel();
      _currentTrackRead = candidate.trackRead;
      _autoMixCandidate = null;
      _mixSpectrumTarget = false;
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

  Future<bool> _applyDeckBass(AudioPlayer player, double db) async {
    final id = player.platformPlayerId;
    if (id == null) return false;
    try {
      final mpv = MpvAudioPlatform.active;
      if (mpv != null) {
        await mpv.setMixBass(id, db);
      } else {
        await MethodChannel(
          'com.ryanheise.just_audio.methods.$id',
        ).invokeMethod<void>('setMixBass', {'db': db});
      }
      return true;
    } on MissingPluginException {
      return false;
    } catch (error) {
      _logSourceFailure('auto_mix.bass.failed', error);
      return false;
    }
  }

  Future<void> _applyAutoMixVolumes(_AutoMixFade fade) async {
    if (!identical(_autoMixFade, fade) || fade.updating) return;
    if (fade.elapsed.elapsed * fade.speed >= fade.end - fade.start ||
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
    if (fade.curve == MixCurve.bassSwap) {
      final step = ((fade.progress - .375) * 64).round().clamp(0, 16);
      if (step > fade.bassStep) {
        if (fade.bassStep < 8) {
          unawaited(_applyDeckBass(fade.player, min(8, step) * 3.0));
        }
        if (step == 16) {
          // A rejected final EQ write must still be retried at cleanup.
          unawaited(
            _applyDeckBass(_player, 0).then((ok) {
              fade.bassRestored = ok;
            }),
          );
        } else if (step > 8) {
          unawaited(_applyDeckBass(_player, (16 - step) * 3.0));
        }
        fade.bassStep = step;
      }
    }
    final scale = _enableReplayGain
        ? fade.source.replayGain?.scale ?? 1.0
        : 1.0;
    final volume = (_userVolume! * scale).clamp(0.0, 1.0) * fade.outgoingGain;
    fade.updating = true;
    try {
      await Future.wait([
        if (fade.player.volume != volume) fade.player.setVolume(volume),
        _syncSourceVolume(),
      ]);
    } catch (error) {
      if (identical(_autoMixFade, fade)) {
        _logSourceFailure('auto_mix.volume.failed', error);
        _finishAutoMixFade();
      }
    } finally {
      fade.updating = false;
    }
  }

  void _cancelCurrentTrackRead() {
    _currentTrackRead?.cancel();
    _currentTrackRead = null;
  }

  void _cancelAutoMix({bool keepCurrentProfile = false}) {
    if (!keepCurrentProfile) _cancelCurrentTrackRead();
    _cancelAutoMixCandidate();
    _finishAutoMixFade();
  }

  void _cancelAutoMixCandidate() {
    final candidate = _autoMixCandidate;
    if (candidate == null) return;
    _autoMixCandidate = null;
    candidate.cancelAnalysis.complete();
    candidate.trackRead?.cancel();
    _setMixSpectrum(false);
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
    if (fade.curve == MixCurve.bassSwap && !fade.bassRestored) {
      unawaited(_applyDeckBass(_player, 0));
    }
    if (fade.rate != 1) {
      unawaited(
        _player.setSpeed(_playbackSpeed).catchError((Object error) {
          _logSourceFailure('auto_mix.speed.restore.failed', error);
        }),
      );
    }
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
