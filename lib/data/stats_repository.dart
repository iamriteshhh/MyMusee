import 'package:drift/drift.dart';

import '../models/domain.dart';
import '../ui/utils/formatters.dart';
import 'app_database.dart';
import 'library_repository.dart';

/// Pure session tracker enforcing the MyMuse play-count rule:
/// - A play counts after 30 seconds of actual playback, OR when a shorter track finishes.
/// - Seeking forward or backward does NOT count as listened time.
class PlaySessionTracker {
  PlaySessionTracker({this.minCountSeconds = 30});

  final int minCountSeconds;

  int? _trackId;
  int? _sessionRowId;
  Duration _trackDuration = Duration.zero;
  DateTime? _startedAt;
  String _localDate = '';
  Duration _accumulated = Duration.zero;
  Duration? _lastPosition;
  bool _counted = false;

  int? get activeTrackId => _trackId;
  int? get sessionRowId => _sessionRowId;
  Duration get accumulated => _accumulated;
  bool get counted => _counted;
  String get localDate => _localDate;
  DateTime? get startedAt => _startedAt;

  bool get hasPendingData =>
      _trackId != null && (_accumulated.inMilliseconds > 0 || _counted);

  void startTrack({
    required int trackId,
    required Duration trackDuration,
    required DateTime now,
    Duration initialPosition = Duration.zero,
  }) {
    _trackId = trackId;
    _sessionRowId = null;
    _trackDuration = trackDuration;
    _startedAt = now;
    _localDate = formatLocalDateKey(now);
    _accumulated = Duration.zero;
    _lastPosition = initialPosition;
    _counted = false;
  }

  void attachRowId(int rowId) {
    _sessionRowId = rowId;
  }

  /// Called on playback position ticks. Only continuous forward progress (<= 2s per tick)
  /// counts as actual listening time; jumps are ignored as seeks.
  void onPositionUpdate({
    required Duration position,
    required bool isPlaying,
  }) {
    if (_trackId == null) return;
    if (!isPlaying) {
      _lastPosition = position;
      return;
    }
    final prev = _lastPosition;
    _lastPosition = position;
    if (prev == null) return;

    final delta = position - prev;
    if (delta > Duration.zero && delta <= const Duration(seconds: 2)) {
      _accumulated += delta;
      _evaluateCountRule(completed: false);
    }
  }

  /// Explicit seek hook resets the reference position so seeking forward never counts.
  void onSeek(Duration newPosition) {
    _lastPosition = null;
  }

  /// Called when playback pauses or stalls so elapsed wall time isn't credited.
  void onPaused() {
    _lastPosition = null;
  }

  /// Called when the track reaches its natural end.
  void onTrackCompleted() {
    if (_trackId == null) return;
    _evaluateCountRule(completed: true);
  }

  void updateDuration(Duration duration) {
    if (duration > Duration.zero) {
      _trackDuration = duration;
    }
  }

  void reset() {
    _trackId = null;
    _sessionRowId = null;
    _trackDuration = Duration.zero;
    _startedAt = null;
    _localDate = '';
    _accumulated = Duration.zero;
    _lastPosition = null;
    _counted = false;
  }

  void _evaluateCountRule({required bool completed}) {
    if (_counted) return;
    final threshold = Duration(seconds: minCountSeconds);
    if (_accumulated >= threshold) {
      _counted = true;
      return;
    }
    // Shorter track rule: completes naturally with real listening time > 0.
    if (completed &&
        _trackDuration > Duration.zero &&
        _trackDuration < threshold &&
        _accumulated > Duration.zero) {
      _counted = true;
    }
  }
}

/// Repository for `play_sessions` and Sound Capsule monthly summaries.
class StatsRepository {
  StatsRepository(this.db, this.libraryRepository);

  final AppDatabase db;
  final LibraryRepository libraryRepository;

  Future<int> upsertSession({
    int? existingRowId,
    required int trackId,
    required DateTime startedAt,
    required String localDate,
    required int secondsListened,
    required bool counted,
  }) async {
    if (existingRowId != null) {
      await (db.update(db.playSessions)
            ..where((t) => t.id.equals(existingRowId)))
          .write(
        PlaySessionsCompanion(
          secondsListened: Value(secondsListened),
          counted: Value(counted),
        ),
      );
      return existingRowId;
    }
    return db.into(db.playSessions).insert(
          PlaySessionsCompanion.insert(
            trackId: trackId,
            startedAtMs: startedAt.millisecondsSinceEpoch,
            localDate: localDate,
            secondsListened: Value(secondsListened),
            counted: Value(counted),
          ),
        );
  }

  Future<SoundCapsuleStats> loadMonthStats(String monthKey) async {
    final installedStr = await db.getStateValue('installed_at_ms');
    final installedAtMs =
        int.tryParse(installedStr ?? '') ?? DateTime.now().millisecondsSinceEpoch;

    final sessions = await (db.select(db.playSessions)
          ..where((t) => t.localDate.like('$monthKey-%')))
        .get();

    final tracks = await libraryRepository.loadAllTracks();
    final trackMap = {for (final t in tracks) t.id: t};

    final dailyTotals = <String, int>{};
    final trackPlays = <int, int>{};
    final trackSeconds = <int, int>{};
    final artistPlays = <String, int>{};
    final artistSeconds = <String, int>{};

    int totalSeconds = 0;
    int totalPlays = 0;

    for (final s in sessions) {
      totalSeconds += s.secondsListened;
      dailyTotals[s.localDate] =
          (dailyTotals[s.localDate] ?? 0) + s.secondsListened;
      if (s.counted) {
        totalPlays += 1;
        trackPlays[s.trackId] = (trackPlays[s.trackId] ?? 0) + 1;
      }
      trackSeconds[s.trackId] =
          (trackSeconds[s.trackId] ?? 0) + s.secondsListened;

      final t = trackMap[s.trackId];
      final artistName = t?.displayArtist ?? 'Unknown artist';
      if (s.counted) {
        artistPlays[artistName] = (artistPlays[artistName] ?? 0) + 1;
      }
      artistSeconds[artistName] =
          (artistSeconds[artistName] ?? 0) + s.secondsListened;
    }

    // Build full calendar daily series for the selected month.
    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final dailySeries = List.generate(daysInMonth, (idx) {
      final day = (idx + 1).toString().padLeft(2, '0');
      final key = '$monthKey-$day';
      return DailyListeningPoint(
        localDate: key,
        seconds: dailyTotals[key] ?? 0,
      );
    });

    final topTracks = trackPlays.entries.map((e) {
      final t = trackMap[e.key];
      return TopTrackStat(
        trackId: e.key,
        title: t?.displayTitle ?? 'Deleted track',
        artist: t?.displayArtist ?? 'Unknown artist',
        artworkPath: t?.effectiveArtworkPath,
        playCount: e.value,
        totalSeconds: trackSeconds[e.key] ?? 0,
      );
    }).toList()
      ..sort((a, b) {
        final cmp = b.playCount.compareTo(a.playCount);
        return cmp != 0 ? cmp : b.totalSeconds.compareTo(a.totalSeconds);
      });

    final topArtists = artistPlays.entries.map((e) {
      return TopArtistStat(
        artist: e.key,
        playCount: e.value,
        totalSeconds: artistSeconds[e.key] ?? 0,
      );
    }).toList()
      ..sort((a, b) {
        final cmp = b.playCount.compareTo(a.playCount);
        return cmp != 0 ? cmp : b.totalSeconds.compareTo(a.totalSeconds);
      });

    final todayKey = formatLocalDateKey(DateTime.now());
    final todayRows = await (db.select(db.playSessions)
          ..where((t) => t.localDate.equals(todayKey)))
        .get();
    final todaySeconds =
        todayRows.fold<int>(0, (sum, r) => sum + r.secondsListened);

    String? mostActiveDate;
    int mostActiveSeconds = 0;
    dailyTotals.forEach((date, secs) {
      if (secs > mostActiveSeconds) {
        mostActiveSeconds = secs;
        mostActiveDate = date;
      }
    });

    return SoundCapsuleStats(
      monthKey: monthKey,
      totalSecondsMonth: totalSeconds,
      totalPlaysMonth: totalPlays,
      todaySeconds: todaySeconds,
      mostActiveDate: mostActiveDate,
      mostActiveSeconds: mostActiveSeconds,
      dailySeries: dailySeries,
      topTracks: topTracks.take(5).toList(),
      topArtists: topArtists.take(5).toList(),
      installedAtMs: installedAtMs,
    );
  }

  Future<List<String>> availableMonths() async {
    final rows = await db.select(db.playSessions).get();
    final set = <String>{formatMonthKey(DateTime.now())};
    for (final r in rows) {
      if (r.localDate.length >= 7) {
        set.add(r.localDate.substring(0, 7));
      }
    }
    final list = set.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }
}
