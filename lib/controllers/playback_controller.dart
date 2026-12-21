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

  final PlaySessionTracker _tracker = PlaySessionTracker();
  final List<StreamSubscription<dynamic>> _subs = [];

  List<TrackEntry> _queue = const [];
  TrackEntry? _currentTrack;
  int _currentIndex = -1;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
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
  Duration get position => _position;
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

    _subs.add(_handler.currentTrackStream.listen((track) async {
      final prevId = _tracker.activeTrackId;
      if (track?.id != prevId) {
        await _flushActiveSession();
        if (track != null && track.id > 0) {
          _tracker.startTrack(
            trackId: track.id,
            trackDuration: track.duration,
            now: DateTime.now(),
          );
          _lastFlushedSeconds = 0;
        } else {
          _tracker.reset();
        }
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
      final wasPlaying = _isPlaying;
      _isPlaying = state.playing;
      if (wasPlaying && !_isPlaying) {
        _tracker.onPaused();
        _flushActiveSession();
      }
      notifyListeners();
    }));

    _subs.add(_handler.positionStream.listen((pos) {
      _position = pos;
      if (_currentTrack != null && _currentTrack!.id > 0) {
        _tracker.onPositionUpdate(position: pos, isPlaying: _isPlaying);
        final sec = _tracker.accumulated.inSeconds;
        if (sec >= _lastFlushedSeconds + 5) {
          _flushActiveSession();
        }
      }
      final now = DateTime.now();
      if (now.difference(_lastPersistAt).inSeconds >= 5) {
        _lastPersistAt = now;
        _db.setStateValue('queue_position_ms', '${pos.inMilliseconds}');
      }
      notifyListeners();
    }));

    _subs.add(_handler.durationStream.listen((dur) {
      _duration = dur;
      _tracker.updateDuration(dur);
      notifyListeners();
    }));

    _subs.add(_handler.seekEventStream.listen((target) {
      _tracker.onSeek(target);
    }));

    _subs.add(_handler.completedTrackStream.listen((_) async {
      _tracker.onTrackCompleted();
      await _flushActiveSession();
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
      if (tracks.isEmpty) return;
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

  Future<void> _flushActiveSession() async {
    if (!_tracker.hasPendingData) return;
    final trackId = _tracker.activeTrackId;
    final startedAt = _tracker.startedAt;
    if (trackId == null || startedAt == null || trackId <= 0) return;

    final secs = _tracker.accumulated.inSeconds;
    if (secs <= 0 && !_tracker.counted) return;

    final rowId = await _statsRepo.upsertSession(
      existingRowId: _tracker.sessionRowId,
      trackId: trackId,
      startedAt: startedAt,
      localDate: _tracker.localDate,
      secondsListened: secs,
      counted: _tracker.counted,
    );
    _tracker.attachRowId(rowId);
    _lastFlushedSeconds = secs;
    await _onStatsChanged();
  }

  Future<void> _persistQueueState() async {
    final ids = [for (final t in _queue) if (t.id > 0) t.id];
    await _db.setStateValue('queue_track_ids', jsonEncode(ids));
    await _db.setStateValue('queue_index', '$_currentIndex');
  }

  @override
  void dispose() {
    _flushActiveSession();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
