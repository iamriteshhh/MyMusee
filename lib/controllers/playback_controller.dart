import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/library_repository.dart';
import '../data/stats_repository.dart';
import '../models/domain.dart';
import '../services/audio_handler.dart';

class PlaybackController extends ChangeNotifier {
  PlaybackController({
    required this._db,
    required LibraryRepository libraryRepository,
    required StatsRepository statsRepository,
    required MyMuseAudioHandler audioHandler,
    required this._onStatsChanged,
    required this._onUnsupportedTrack,
  })  : _libraryRepo = libraryRepository,
        _statsRepo = statsRepository,
        _handler = audioHandler {
    _bindStreams();
  }

  final AppDatabase _db;
  final LibraryRepository _libraryRepo;
  final StatsRepository _statsRepo;
  final MyMuseAudioHandler _handler;
  final Future<void> Function() _onStatsChanged;
  final Future<void> Function(int trackId) _onUnsupportedTrack;

  PlaySessionTracker _tracker = PlaySessionTracker();
  Future<void> _flushChain = Future<void>.value();
  final List<StreamSubscription<dynamic>> _subs = [];

  List<TrackEntry> _queue = const [];
  TrackEntry? _currentTrack;
  int _currentIndex = -1;
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  RepeatModeOption _repeatMode = RepeatModeOption.off;
  double _volume = 1.0;
  PlaybackNotice? _pendingNotice;
  DateTime _lastPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastFlushedSeconds = 0;

  List<TrackEntry> get queue => _queue;
  TrackEntry? get currentTrack => _currentTrack;
  int get currentIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  Duration get position => positionNotifier.value;

  /// Position ticks several times per second, so it has its own listenable.
  /// The controller itself only notifies when something else changes.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  Duration get duration =>
      _duration > Duration.zero ? _duration : (_currentTrack?.duration ?? Duration.zero);
  RepeatModeOption get repeatMode => _repeatMode;
  double get volume => _volume;
  PlaybackNotice? get pendingNotice => _pendingNotice;

  void clearNotice() {
    _pendingNotice = null;
    notifyListeners();
  }

  void _bindStreams() {
    _subs.add(_handler.queueTracksStream.listen((q) {
      _queue = q;
      _persistQueueState();
      notifyListeners();
    }));

    _subs.add(_handler.currentTrackStream.listen((track) {
      final previous = _currentTrack;
      if (track?.id != previous?.id) {
        _startSession(track);
        _duration = Duration.zero;
        // Not on restore (no previous track), which would lose the saved position.
        if (previous != null) _persistPosition(Duration.zero);
      }
      _currentTrack = track;
      _persistQueueState();
      notifyListeners();
    }));

    _subs.add(_handler.currentIndexStream.listen((idx) {
      _currentIndex = idx;
      notifyListeners();
    }));

    _subs.add(_handler.playbackState.listen((state) {
      if (state.playing == _isPlaying) return;
      _isPlaying = state.playing;
      if (!_isPlaying) {
        _tracker.onPaused();
        _flushActiveSession();
        _persistPosition(_handler.position);
      }
      notifyListeners();
    }));

    _subs.add(_handler.positionStream.listen((pos) {
      positionNotifier.value = pos;
      if (_currentTrack != null && _currentTrack!.id > 0) {
        _tracker.onPositionUpdate(position: pos, isPlaying: _isPlaying);
        final sec = _tracker.accumulated.inSeconds;
        if (sec >= _lastFlushedSeconds + 5) {
          _flushActiveSession();
        }
      }
      if (_isPlaying &&
          DateTime.now().difference(_lastPersistAt).inSeconds >= 5) {
        _persistPosition(pos);
      }
    }));

    _subs.add(_handler.durationStream.listen((dur) {
      _duration = dur;
      _tracker.updateDuration(dur);
      notifyListeners();
    }));

    _subs.add(_handler.seekEventStream.listen((target) {
      _tracker.onSeek(target);
      _persistPosition(target);
    }));

    _subs.add(_handler.completedTrackStream.listen((_) {
      _tracker.onTrackCompleted();
      // The same track may play again (repeat one): that is a new play.
      _startSession(_currentTrack);
    }));

    _subs.add(_handler.repeatModeStream.listen((mode) {
      _repeatMode = mode;
      _db.setStateValue('repeat_mode', mode.name);
      notifyListeners();
    }));

    _subs.add(_handler.volumeStream.listen((v) {
      _volume = v;
      notifyListeners();
    }));

    _subs.add(_handler.noticeStream.listen((notice) async {
      _pendingNotice = notice;
      if (notice.isUnsupported && notice.trackId != null && notice.trackId! > 0) {
        await _onUnsupportedTrack(notice.trackId!);
      }
      notifyListeners();
    }));
  }

  /// Restores last queue, position, and repeat mode on app restart without auto-playing.
  Future<void> restoreState() async {
    final repeatRaw = await _db.getStateValue('repeat_mode');
    final repeat = RepeatModeOption.values.firstWhere(
      (r) => r.name == repeatRaw,
      orElse: () => RepeatModeOption.off,
    );
    await _handler.setRepeatOption(repeat);

    final idsJson = await _db.getStateValue('queue_track_ids');
    if (idsJson == null || idsJson.isEmpty) return;
    try {
      final ids = (jsonDecode(idsJson) as List<dynamic>).cast<int>();
      final tracks = await _libraryRepo.getTracksByIds(ids);
      // The user may already have started a song while this was loading.
      if (tracks.isEmpty || _handler.currentTrack != null) return;
      final savedIndex =
          int.tryParse(await _db.getStateValue('queue_index') ?? '0') ?? 0;
      final savedPosMs =
          int.tryParse(await _db.getStateValue('queue_position_ms') ?? '0') ?? 0;
      await _handler.playQueue(
        tracks,
        startIndex: savedIndex.clamp(0, tracks.length - 1),
        autoPlay: false,
        initialPosition: Duration(milliseconds: savedPosMs),
      );
    } catch (_) {
      // Ignore corrupt persisted state cleanly.
    }
  }

  Future<void> playFromList(List<TrackEntry> tracks, int index) {
    return _handler.playQueue(tracks, startIndex: index, autoPlay: true);
  }

  Future<int> addToQueue(TrackEntry track) => _handler.enqueueEnd(track);

  Future<int> playNext(TrackEntry track) => _handler.enqueueNext(track);

  Future<void> removeFromQueue(int index) => _handler.removeAt(index);

  void insertIntoQueueAt(int index, TrackEntry track) =>
      _handler.insertQueueItemAt(index, track);

  Future<void> clearQueue() => _handler.clearQueue();

  void reorderQueue(int oldIndex, int newIndex) =>
      _handler.moveQueueItem(oldIndex, newIndex);

  Future<void> skipToQueueIndex(int index) => _handler.skipToQueueItem(index);

  Future<void> togglePlayPause() =>
      _isPlaying ? _handler.pause() : _handler.play();

  Future<void> next() => _handler.skipToNext();

  Future<void> previous() => _handler.skipToPrevious();

  Future<void> seek(Duration position) => _handler.seek(position);

  Future<void> cycleRepeat() => _handler.setRepeatOption(_repeatMode.next);

  Future<void> setVolume(double value) => _handler.setVolume(value);

  Future<void> playDiagnosticFile(String pathOrUri, {required String title}) =>
      _handler.playDiagnosticFile(pathOrUri, title: title);

  void syncLatestTracks(List<TrackEntry> tracks) {
    _handler.refreshTrackMetadata(tracks);
  }

  /// Saves the running session and starts a fresh one for [track].
  void _startSession(TrackEntry? track) {
    _flushActiveSession();
    _tracker = PlaySessionTracker();
    _lastFlushedSeconds = 0;
    if (track != null && track.id > 0) {
      _tracker.startTrack(
        trackId: track.id,
        trackDuration: track.duration,
        now: DateTime.now(),
      );
    }
  }

  /// Writes run one after another: two parallel first writes of one session
  /// would insert two rows and count the play twice.
  Future<void> _flushActiveSession() {
    final tracker = _tracker;
    _lastFlushedSeconds = tracker.accumulated.inSeconds;
    return _flushChain = _flushChain
        .then((_) => _writeSession(tracker))
        .catchError((Object e) => debugPrint('Saving listening stats failed: $e'));
  }

  Future<void> _writeSession(PlaySessionTracker tracker) async {
    if (!tracker.hasPendingData) return;
    final trackId = tracker.activeTrackId;
    final startedAt = tracker.startedAt;
    if (trackId == null || startedAt == null || trackId <= 0) return;

    final secs = tracker.accumulated.inSeconds;
    if (secs <= 0 && !tracker.counted) return;

    final rowId = await _statsRepo.upsertSession(
      existingRowId: tracker.sessionRowId,
      trackId: trackId,
      startedAt: startedAt,
      localDate: tracker.localDate,
      secondsListened: secs,
      counted: tracker.counted,
    );
    tracker.attachRowId(rowId);
    await _onStatsChanged();
  }

  void _persistPosition(Duration position) {
    _lastPersistAt = DateTime.now();
    _db.setStateValue('queue_position_ms', '${position.inMilliseconds}');
  }

  Future<void> _persistQueueState() async {
    final ids = [for (final t in _queue) if (t.id > 0) t.id];
    await _db.setStateValue('queue_track_ids', jsonEncode(ids));
    await _db.setStateValue('queue_index', '${_handler.currentIndex}');
  }

  @override
  void dispose() {
    _flushActiveSession();
    for (final s in _subs) {
      s.cancel();
    }
    positionNotifier.dispose();
    super.dispose();
  }
}
