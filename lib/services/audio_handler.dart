import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../models/domain.dart';

/// Notice emitted when playback skips a missing or unsupported file.
class PlaybackNotice {
  const PlaybackNotice({
    required this.message,
    this.trackId,
    this.isUnsupported = false,
  });

  final String message;
  final int? trackId;
  final bool isUnsupported;
}

/// Single owner of playback and the active queue across both Android and Windows.
/// Library rescans never interrupt or mutate the player directly.
class MyMuseAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  MyMuseAudioHandler() {
    _init();
  }

  final AudioPlayer _player = AudioPlayer(maxSkipsOnError: 0);
  final List<TrackEntry> _tracks = <TrackEntry>[];
  int _currentIndex = -1;
  RepeatModeOption _repeatMode = RepeatModeOption.off;
  bool _handlingTransition = false;
  bool _wasPlayingBeforeInterruption = false;

  final StreamController<List<TrackEntry>> _queueTracksController =
      StreamController<List<TrackEntry>>.broadcast();
  final StreamController<TrackEntry?> _currentTrackController =
      StreamController<TrackEntry?>.broadcast();
  final StreamController<int> _currentIndexController =
      StreamController<int>.broadcast();
  final StreamController<RepeatModeOption> _repeatController =
      StreamController<RepeatModeOption>.broadcast();
  final StreamController<PlaybackNotice> _noticeController =
      StreamController<PlaybackNotice>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<int> _completedTrackController =
      StreamController<int>.broadcast();
  final StreamController<Duration> _seekEventController =
      StreamController<Duration>.broadcast();
  final StreamController<double> _volumeController =
      StreamController<double>.broadcast();

  Stream<List<TrackEntry>> get queueTracksStream => _queueTracksController.stream;
  Stream<TrackEntry?> get currentTrackStream => _currentTrackController.stream;
  Stream<int> get currentIndexStream => _currentIndexController.stream;
  Stream<RepeatModeOption> get repeatModeStream => _repeatController.stream;
  Stream<PlaybackNotice> get noticeStream => _noticeController.stream;
  Stream<Duration> get positionStream => _positionController.stream;
  Stream<Duration> get durationStream => _durationController.stream;
  Stream<int> get completedTrackStream => _completedTrackController.stream;
  Stream<Duration> get seekEventStream => _seekEventController.stream;
  Stream<double> get volumeStream => _volumeController.stream;

  List<TrackEntry> get queueTracks => List.unmodifiable(_tracks);
  TrackEntry? get currentTrack =>
      (_currentIndex >= 0 && _currentIndex < _tracks.length)
          ? _tracks[_currentIndex]
          : null;
  int get currentIndex => _currentIndex;
  RepeatModeOption get repeatOption => _repeatMode;
  bool get isPlaying => _player.playing;
  Duration get position => _player.position;
  Duration get duration => _player.duration ?? currentTrack?.duration ?? Duration.zero;
  double get volume => _player.volume;

  Future<void> _init() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      session.becomingNoisyEventStream.listen((_) {
        if (_player.playing) {
          pause();
        }
      });
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.35);
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              _wasPlayingBeforeInterruption = _player.playing;
              if (_player.playing) {
                pause();
              }
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
            case AudioInterruptionType.pause:
              if (_wasPlayingBeforeInterruption) {
                _wasPlayingBeforeInterruption = false;
                play();
              }
            case AudioInterruptionType.unknown:
              _wasPlayingBeforeInterruption = false;
          }
        }
      });
    } catch (_) {
      // Desktop platforms may not expose full audio_session hooks; playback remains active.
    }

    _player.playbackEventStream.listen(_broadcastPlaybackState);
    _player.playingStream.listen((_) => _broadcastPlaybackState(_player.playbackEvent));
    _player.positionStream.listen((pos) {
      _positionController.add(pos);
    });
    _player.durationStream.listen((dur) {
      if (dur != null && dur > Duration.zero) {
        _durationController.add(dur);
        final item = currentTrack;
        if (item != null) {
          mediaItem.add(_toMediaItem(item, overrideDuration: dur));
        }
      }
    });
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !_handlingTransition) {
        _handleTrackCompleted();
      }
    });
    _player.errorStream.listen((err) {
      final current = currentTrack;
      final name = current != null ? current.displayTitle : 'audio file';
      _noticeController.add(
        PlaybackNotice(
          trackId: current?.id,
          isUnsupported: true,
          message: 'Cannot play "$name": ${err.message ?? "Unsupported or inaccessible format"}',
        ),
      );
      _advanceSkippingUnplayable(fromIndex: _currentIndex);
    });
  }

  /// Replaces the queue with `tracks` and starts playing at `startIndex` (or restores paused state).
  Future<void> playQueue(
    List<TrackEntry> tracks, {
    int startIndex = 0,
    bool autoPlay = true,
    Duration initialPosition = Duration.zero,
  }) async {
    _tracks
      ..clear()
      ..addAll(tracks);
    _emitQueue();

    if (_tracks.isEmpty) {
      _currentIndex = -1;
      _emitCurrentTrack();
      await _player.stop();
      return;
    }

    final safeStart = startIndex.clamp(0, _tracks.length - 1);
    final playableIdx = _findPlayableIndex(safeStart, forward: true);
    if (playableIdx == -1) {
      _currentIndex = -1;
      _emitCurrentTrack();
      _noticeController.add(
        const PlaybackNotice(
          message: 'All tracks in this list are missing or unavailable.',
        ),
      );
      await _player.stop();
      return;
    }

    await _loadTrackAtIndex(
      playableIdx,
      autoPlay: autoPlay,
      initialPosition: initialPosition,
    );
  }

  /// Adds a track to the end of the active queue (used by swipe-left & menus).
  Future<int> enqueueEnd(TrackEntry track) async {
    _tracks.add(track);
    final insertedAt = _tracks.length - 1;
    _emitQueue();
    if (_currentIndex == -1) {
      await _loadTrackAtIndex(insertedAt, autoPlay: true);
    }
    return insertedAt;
  }

  /// Inserts a track immediately after the currently playing item ("Play next").
  Future<int> enqueueNext(TrackEntry track) async {
    final insertIndex = _currentIndex < 0
        ? 0
        : (_currentIndex + 1).clamp(0, _tracks.length);
    _tracks.insert(insertIndex, track);
    _emitQueue();
    if (_currentIndex == -1) {
      await _loadTrackAtIndex(0, autoPlay: true);
    }
    return insertIndex;
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    final removingCurrent = index == _currentIndex;
    _tracks.removeAt(index);

    if (_tracks.isEmpty) {
      _currentIndex = -1;
      _emitQueue();
      _emitCurrentTrack();
      await _player.stop();
      return;
    }

    if (removingCurrent) {
      final nextIdx = index.clamp(0, _tracks.length - 1);
      final wasPlaying = _player.playing;
      _currentIndex = nextIdx;
      _emitQueue();
      await _loadTrackAtIndex(nextIdx, autoPlay: wasPlaying);
    } else {
      if (index < _currentIndex) {
        _currentIndex -= 1;
      }
      _emitQueue();
      _currentIndexController.add(_currentIndex);
    }
  }

  /// Moves the item at [oldIndex] directly to [targetIndex] (post-removal index).
  void moveQueueItem(int oldIndex, int targetIndex) {
    if (oldIndex < 0 || oldIndex >= _tracks.length) return;
    final target = targetIndex.clamp(0, _tracks.length - 1);
    if (oldIndex == target) return;

    final moved = _tracks.removeAt(oldIndex);
    _tracks.insert(target, moved);

    if (_currentIndex == oldIndex) {
      _currentIndex = target;
    } else if (oldIndex < _currentIndex && target >= _currentIndex) {
      _currentIndex -= 1;
    } else if (oldIndex > _currentIndex && target <= _currentIndex) {
      _currentIndex += 1;
    }

    _emitQueue();
    _currentIndexController.add(_currentIndex);
  }

  /// Inserts a track at an explicit queue index (used for Undo after queue removal).
  void insertQueueItemAt(int index, TrackEntry track) {
    final target = index.clamp(0, _tracks.length);
    _tracks.insert(target, track);
    if (_currentIndex >= target) {
      _currentIndex += 1;
    }
    _emitQueue();
  }

  /// Clears all tracks from the active queue and stops playback.
  Future<void> clearQueue() async {
    _tracks.clear();
    _currentIndex = -1;
    _emitQueue();
    _emitCurrentTrack();
    await _player.stop();
  }

  /// Refreshes metadata inside the active queue after edits/rescans without interrupting audio.
  void refreshTrackMetadata(List<TrackEntry> latestTracks) {
    final byId = {for (final t in latestTracks) t.id: t};
    bool changed = false;
    for (int i = 0; i < _tracks.length; i++) {
      final updated = byId[_tracks[i].id];
      if (updated != null) {
        _tracks[i] = updated;
        changed = true;
      }
    }
    if (changed) {
      _emitQueue();
      final curr = currentTrack;
      if (curr != null) {
        _currentTrackController.add(curr);
        mediaItem.add(_toMediaItem(curr, overrideDuration: _player.duration));
      }
    }
  }

  Future<void> setRepeatOption(RepeatModeOption mode) async {
    _repeatMode = mode;
    _repeatController.add(mode);
    _broadcastPlaybackState(_player.playbackEvent);
  }

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    await _player.setVolume(clamped);
    _volumeController.add(clamped);
  }

  /// Plays a single standalone file URI/path for Phase 0 diagnostic verification.
  Future<void> playDiagnosticFile(String pathOrUri, {required String title}) async {
    final track = TrackEntry(
      id: -1,
      sourceUri: pathOrUri.startsWith('content://')
          ? pathOrUri
          : Uri.file(pathOrUri).toString(),
      filePath: pathOrUri.startsWith('content://') ? null : pathOrUri,
      sizeBytes: 0,
      modifiedMs: 0,
      title: title,
      artist: 'Phase 0 Diagnostic',
      album: 'MyMuse Check',
      durationMs: 0,
      dateAddedMs: DateTime.now().millisecondsSinceEpoch,
      isMissing: false,
    );
    await playQueue([track], startIndex: 0, autoPlay: true);
  }

  @override
  Future<void> play() async {
    if (currentTrack == null && _tracks.isNotEmpty) {
      final playable = _findPlayableIndex(0, forward: true);
      if (playable != -1) {
        await _loadTrackAtIndex(playable, autoPlay: true);
      }
      return;
    }
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    _seekEventController.add(position);
    await _player.seek(position);
    _positionController.add(position);
    _broadcastPlaybackState(_player.playbackEvent);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    final target = _tracks[index];
    if (_isFileDefinitelyMissing(target)) {
      _noticeController.add(
        PlaybackNotice(
          trackId: target.id,
          message: 'Missing file skipped: "${target.displayTitle}".',
        ),
      );
      await _advanceSkippingUnplayable(fromIndex: index);
      return;
    }
    await _loadTrackAtIndex(index, autoPlay: true);
  }

  @override
  Future<void> skipToNext() async {
    if (_tracks.isEmpty) return;
    if (_repeatMode == RepeatModeOption.one) {
      final next = _currentIndex + 1;
      if (next < _tracks.length) {
        await _loadTrackAtIndex(next, autoPlay: true);
      } else {
        await _loadTrackAtIndex(0, autoPlay: true);
      }
      return;
    }
    await _advanceSkippingUnplayable(fromIndex: _currentIndex);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_tracks.isEmpty) return;
    if (_player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    var idx = _currentIndex - 1;
    if (idx < 0) {
      if (_repeatMode == RepeatModeOption.all) {
        idx = _tracks.length - 1;
      } else {
        await seek(Duration.zero);
        return;
      }
    }
    final playable = _findPlayableIndex(idx, forward: false);
    if (playable != -1) {
      await _loadTrackAtIndex(playable, autoPlay: true);
    } else {
      await seek(Duration.zero);
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mapped = switch (repeatMode) {
      AudioServiceRepeatMode.one => RepeatModeOption.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group =>
        RepeatModeOption.all,
      AudioServiceRepeatMode.none => RepeatModeOption.off,
    };
    await setRepeatOption(mapped);
  }

  Future<void> _handleTrackCompleted() async {
    final current = currentTrack;
    if (current != null) {
      _completedTrackController.add(current.id);
    }
    if (_repeatMode == RepeatModeOption.one && _currentIndex >= 0) {
      _handlingTransition = true;
      try {
        await seek(Duration.zero);
        await _player.play();
      } finally {
        _handlingTransition = false;
      }
      return;
    }
    await _advanceSkippingUnplayable(fromIndex: _currentIndex);
  }

  Future<void> _advanceSkippingUnplayable({required int fromIndex}) async {
    if (_handlingTransition || _tracks.isEmpty) return;
    _handlingTransition = true;
    try {
      for (int offset = 1; offset <= _tracks.length; offset++) {
        final rawNext = fromIndex + offset;
        int candidate;
        if (rawNext < _tracks.length) {
          candidate = rawNext;
        } else if (_repeatMode == RepeatModeOption.all) {
          candidate = rawNext % _tracks.length;
        } else {
          await _player.pause();
          await _player.seek(Duration.zero);
          return;
        }
        final track = _tracks[candidate];
        if (_isFileDefinitelyMissing(track) || track.isUnsupported) {
          continue;
        }
        await _loadTrackAtIndex(candidate, autoPlay: true);
        return;
      }
      _noticeController.add(
        const PlaybackNotice(
          message: 'No playable tracks remain in the queue.',
        ),
      );
      await _player.stop();
    } finally {
      _handlingTransition = false;
    }
  }

  Future<void> _loadTrackAtIndex(
    int index, {
    required bool autoPlay,
    Duration initialPosition = Duration.zero,
  }) async {
    final track = _tracks[index];
    if (_isFileDefinitelyMissing(track)) {
      _noticeController.add(
        PlaybackNotice(
          trackId: track.id,
          message: 'Skipped missing file: "${track.displayTitle}".',
        ),
      );
      return;
    }

    _currentIndex = index;
    _emitCurrentTrack();

    final uri = _resolvePlayableUri(track);
    try {
      await _player.setAudioSource(
        AudioSource.uri(uri, tag: _toMediaItem(track)),
        initialPosition: initialPosition,
      );
      mediaItem.add(_toMediaItem(track, overrideDuration: _player.duration));
      if (autoPlay) {
        await _player.play();
      }
    } on PlayerException catch (e) {
      final name = track.filePath != null
          ? p.basename(track.filePath!)
          : track.displayTitle;
      _noticeController.add(
        PlaybackNotice(
          trackId: track.id,
          isUnsupported: true,
          message: 'Unsupported or unreadable file "$name": ${e.message ?? "codec error"}',
        ),
      );
      if (autoPlay && _tracks.length > 1) {
        await _advanceSkippingUnplayable(fromIndex: index);
      }
    } catch (e) {
      final name = track.filePath != null
          ? p.basename(track.filePath!)
          : track.displayTitle;
      _noticeController.add(
        PlaybackNotice(
          trackId: track.id,
          isUnsupported: true,
          message: 'Could not open "$name": $e',
        ),
      );
      if (autoPlay && _tracks.length > 1) {
        await _advanceSkippingUnplayable(fromIndex: index);
      }
    }
  }

  int _findPlayableIndex(int start, {required bool forward}) {
    if (_tracks.isEmpty) return -1;
    final step = forward ? 1 : -1;
    for (int i = 0; i < _tracks.length; i++) {
      final idx = (start + (i * step)) % _tracks.length;
      final normalized = idx < 0 ? idx + _tracks.length : idx;
      if (!_isFileDefinitelyMissing(_tracks[normalized]) &&
          !_tracks[normalized].isUnsupported) {
        return normalized;
      }
    }
    return -1;
  }

  bool _isFileDefinitelyMissing(TrackEntry track) {
    if (track.isMissing) return true;
    final fp = track.filePath;
    if (fp != null && fp.isNotEmpty && !Platform.isAndroid) {
      return !File(fp).existsSync();
    }
    return false;
  }

  Uri _resolvePlayableUri(TrackEntry track) {
    if (track.sourceUri.startsWith('content://') ||
        track.sourceUri.startsWith('file://')) {
      return Uri.parse(track.sourceUri);
    }
    return Uri.file(track.localPathOrUri);
  }

  MediaItem _toMediaItem(TrackEntry track, {Duration? overrideDuration}) {
    final art = track.effectiveArtworkPath;
    return MediaItem(
      id: '${track.id}',
      title: track.displayTitle,
      artist: track.displayArtist,
      album: track.displayAlbum,
      duration: overrideDuration ?? track.duration,
      artUri: (art != null && art.isNotEmpty) ? Uri.file(art) : null,
      extras: {'sourceUri': track.sourceUri},
    );
  }

  void _emitQueue() {
    _queueTracksController.add(List.unmodifiable(_tracks));
    queue.add([for (final t in _tracks) _toMediaItem(t)]);
    _currentIndexController.add(_currentIndex);
  }

  void _emitCurrentTrack() {
    final curr = currentTrack;
    _currentTrackController.add(curr);
    _currentIndexController.add(_currentIndex);
    mediaItem.add(curr != null ? _toMediaItem(curr) : null);
  }

  void _broadcastPlaybackState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.playPause,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentIndex >= 0 ? _currentIndex : null,
        repeatMode: switch (_repeatMode) {
          RepeatModeOption.off => AudioServiceRepeatMode.none,
          RepeatModeOption.all => AudioServiceRepeatMode.all,
          RepeatModeOption.one => AudioServiceRepeatMode.one,
        },
      ),
    );
  }

  Future<void> disposePlayer() async {
    await _player.dispose();
    await _queueTracksController.close();
    await _currentTrackController.close();
    await _currentIndexController.close();
    await _repeatController.close();
    await _noticeController.close();
    await _positionController.close();
    await _durationController.close();
    await _completedTrackController.close();
    await _seekEventController.close();
    await _volumeController.close();
  }
}
