import 'package:flutter/foundation.dart';

/// Built-in identifier for the immutable Liked Songs playlist.
const String kLikedSongsPlaylistId = '__liked_songs__';

/// Repeat modes required by the product brief (shuffle intentionally omitted).
enum RepeatModeOption {
  off,
  all,
  one;

  RepeatModeOption get next => switch (this) {
        RepeatModeOption.off => RepeatModeOption.all,
        RepeatModeOption.all => RepeatModeOption.one,
        RepeatModeOption.one => RepeatModeOption.off,
      };

  String get label => switch (this) {
        RepeatModeOption.off => 'Repeat off',
        RepeatModeOption.all => 'Repeat all',
        RepeatModeOption.one => 'Repeat one',
      };
}

/// Sort orders for Library and Playlists.
enum TrackSortOption {
  titleAsc,
  titleDesc,
  dateAddedNewest,
  dateAddedOldest,
  artistAsc,
  albumAsc,
  durationDesc;

  String get label => switch (this) {
        TrackSortOption.titleAsc => 'Title A–Z',
        TrackSortOption.titleDesc => 'Title Z–A',
        TrackSortOption.dateAddedNewest => 'Date added (newest)',
        TrackSortOption.dateAddedOldest => 'Date added (oldest)',
        TrackSortOption.artistAsc => 'Artist A–Z',
        TrackSortOption.albumAsc => 'Album A–Z',
        TrackSortOption.durationDesc => 'Duration',
      };
}

/// Sort options offered on playlist detail screens (plus manual saved order).
enum PlaylistSortOption {
  manual,
  titleAsc,
  titleDesc,
  dateAddedNewest,
  dateAddedOldest;

  String get label => switch (this) {
        PlaylistSortOption.manual => 'Manual order',
        PlaylistSortOption.titleAsc => 'Title A–Z',
        PlaylistSortOption.titleDesc => 'Title Z–A',
        PlaylistSortOption.dateAddedNewest => 'Date added (newest)',
        PlaylistSortOption.dateAddedOldest => 'Date added (oldest)',
      };
}

enum AppPermissionStatus {
  unknown,
  granted,
  denied,
  permanentlyDenied,
}

enum ThemePreference {
  dark,
  light,
  system,
}

enum RightPanelTab {
  none,
  queue,
  lyrics,
}

enum LibraryTab {
  songs,
  albums,
  artists,
}

/// Effective track model combining scanned `tracks` row + user `track_overrides` + `likes`.
@immutable
class TrackEntry {
  const TrackEntry({
    required this.id,
    required this.sourceUri,
    this.filePath,
    required this.sizeBytes,
    required this.modifiedMs,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.dateAddedMs,
    this.year,
    this.trackNumber,
    this.genre,
    this.embeddedLyrics,
    this.artworkPath,
    this.format,
    required this.isMissing,
    this.isUnsupported = false,
    this.overrideTitle,
    this.overrideArtist,
    this.overrideAlbum,
    this.overrideArtworkPath,
    this.overrideLyrics,
    this.isLiked = false,
    this.playlistItemId,
    this.playlistAddedAtMs,
    this.playlistPosition,
  });

  final int id;
  final String sourceUri;
  final String? filePath;
  final int sizeBytes;
  final int modifiedMs;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int dateAddedMs;
  final int? year;
  final int? trackNumber;
  final String? genre;
  final String? embeddedLyrics;
  final String? artworkPath;
  final String? format;
  final bool isMissing;
  final bool isUnsupported;

  // Overrides saved in `track_overrides`
  final String? overrideTitle;
  final String? overrideArtist;
  final String? overrideAlbum;
  final String? overrideArtworkPath;
  final String? overrideLyrics;

  // Joined metadata
  final bool isLiked;
  final int? playlistItemId;
  final int? playlistAddedAtMs;
  final int? playlistPosition;

  /// Raw values for edit fields and file writing: empty stays empty.
  String get editableTitle => (overrideTitle ?? title).trim();
  String get editableArtist => (overrideArtist ?? artist).trim();
  String get editableAlbum => (overrideAlbum ?? album).trim();

  String get displayTitle {
    final value = (overrideTitle ?? title).trim();
    return value.isEmpty ? 'Untitled track' : value;
  }

  String get displayArtist {
    final value = (overrideArtist ?? artist).trim();
    return value.isEmpty ? 'Unknown artist' : value;
  }

  String get displayAlbum {
    final value = (overrideAlbum ?? album).trim();
    return value.isEmpty ? 'Unknown album' : value;
  }

  String? get effectiveArtworkPath {
    if (overrideArtworkPath != null && overrideArtworkPath!.isNotEmpty) {
      return overrideArtworkPath;
    }
    if (artworkPath != null && artworkPath!.isNotEmpty) {
      return artworkPath;
    }
    return null;
  }

  String? get effectiveLyrics {
    if (overrideLyrics != null) {
      return overrideLyrics!.trim().isEmpty ? null : overrideLyrics;
    }
    if (embeddedLyrics != null && embeddedLyrics!.trim().isNotEmpty) {
      return embeddedLyrics;
    }
    return null;
  }

  bool get hasUserOverrides =>
      overrideTitle != null ||
      overrideArtist != null ||
      overrideAlbum != null ||
      overrideArtworkPath != null ||
      overrideLyrics != null;

  Duration get duration => Duration(milliseconds: durationMs < 0 ? 0 : durationMs);

  /// Best local path to hand to TagLib or File operations.
  String get localPathOrUri => (filePath != null && filePath!.isNotEmpty) ? filePath! : sourceUri;

  TrackEntry copyWith({
    bool? isLiked,
    bool? isUnsupported,
    bool? isMissing,
    String? sourceUri,
    String? filePath,
    String? overrideTitle,
    String? overrideArtist,
    String? overrideAlbum,
    String? overrideArtworkPath,
    String? overrideLyrics,
    int? playlistItemId,
    int? playlistAddedAtMs,
    int? playlistPosition,
  }) {
    return TrackEntry(
      id: id,
      sourceUri: sourceUri ?? this.sourceUri,
      filePath: filePath ?? this.filePath,
      sizeBytes: sizeBytes,
      modifiedMs: modifiedMs,
      title: title,
      artist: artist,
      album: album,
      durationMs: durationMs,
      dateAddedMs: dateAddedMs,
      year: year,
      trackNumber: trackNumber,
      genre: genre,
      embeddedLyrics: embeddedLyrics,
      artworkPath: artworkPath,
      format: format,
      isMissing: isMissing ?? this.isMissing,
      isUnsupported: isUnsupported ?? this.isUnsupported,
      overrideTitle: overrideTitle ?? this.overrideTitle,
      overrideArtist: overrideArtist ?? this.overrideArtist,
      overrideAlbum: overrideAlbum ?? this.overrideAlbum,
      overrideArtworkPath: overrideArtworkPath ?? this.overrideArtworkPath,
      overrideLyrics: overrideLyrics ?? this.overrideLyrics,
      isLiked: isLiked ?? this.isLiked,
      playlistItemId: playlistItemId ?? this.playlistItemId,
      playlistAddedAtMs: playlistAddedAtMs ?? this.playlistAddedAtMs,
      playlistPosition: playlistPosition ?? this.playlistPosition,
    );
  }
}

@immutable
class AlbumSummary {
  const AlbumSummary({
    required this.name,
    required this.artist,
    required this.trackCount,
    required this.totalDurationMs,
    this.artworkPath,
  });

  final String name;
  final String artist;
  final int trackCount;
  final int totalDurationMs;
  final String? artworkPath;
}

@immutable
class ArtistSummary {
  const ArtistSummary({
    required this.name,
    required this.trackCount,
    required this.albumCount,
    this.artworkPath,
  });

  final String name;
  final int trackCount;
  final int albumCount;
  final String? artworkPath;
}

@immutable
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    this.imagePath,
    required this.trackCount,
    required this.createdAtMs,
    required this.isSystem,
  });

  final String id;
  final String name;
  final String? imagePath;
  final int trackCount;
  final int createdAtMs;
  final bool isSystem;
}

/// Raw audio file discovered by Android MediaStore or Windows folder walk.
@immutable
class ScannedAudioFile {
  const ScannedAudioFile({
    required this.sourceUri,
    this.filePath,
    required this.sizeBytes,
    required this.modifiedMs,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.dateAddedMs,
    this.year,
    this.trackNumber,
    this.genre,
    this.embeddedLyrics,
    this.artworkPath,
    this.format,
  });

  final String sourceUri;
  final String? filePath;
  final int sizeBytes;
  final int modifiedMs;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int dateAddedMs;
  final int? year;
  final int? trackNumber;
  final String? genre;
  final String? embeddedLyrics;
  final String? artworkPath;
  final String? format;
}

/// Uncertain moved-file candidate awaiting user confirmation during rescan.
@immutable
class MoveMatchCandidate {
  const MoveMatchCandidate({
    required this.missingTrack,
    required this.candidateFile,
    required this.reason,
  });

  final TrackEntry missingTrack;
  final ScannedAudioFile candidateFile;
  final String reason;
}

@immutable
class RescanReport {
  const RescanReport({
    required this.addedCount,
    required this.updatedCount,
    required this.autoRelinkedCount,
    required this.markedMissingCount,
    required this.uncertainMoves,
    required this.cancelled,
  });

  final int addedCount;
  final int updatedCount;
  final int autoRelinkedCount;
  final int markedMissingCount;
  final List<MoveMatchCandidate> uncertainMoves;
  final bool cancelled;
}

@immutable
class ScanProgress {
  const ScanProgress({
    required this.isScanning,
    required this.foundCount,
    required this.processedCount,
    this.currentLabel = '',
  });

  const ScanProgress.idle()
      : isScanning = false,
        foundCount = 0,
        processedCount = 0,
        currentLabel = '';

  final bool isScanning;
  final int foundCount;
  final int processedCount;
  final String currentLabel;
}

@immutable
class DailyListeningPoint {
  const DailyListeningPoint({
    required this.localDate,
    required this.seconds,
  });

  final String localDate;
  final int seconds;

  double get minutes => seconds / 60.0;
}

@immutable
class TopTrackStat {
  const TopTrackStat({
    required this.trackId,
    required this.title,
    required this.artist,
    this.artworkPath,
    required this.playCount,
    required this.totalSeconds,
  });

  final int trackId;
  final String title;
  final String artist;
  final String? artworkPath;
  final int playCount;
  final int totalSeconds;
}

@immutable
class TopArtistStat {
  const TopArtistStat({
    required this.artist,
    required this.playCount,
    required this.totalSeconds,
  });

  final String artist;
  final int playCount;
  final int totalSeconds;
}

@immutable
class SoundCapsuleStats {
  const SoundCapsuleStats({
    required this.monthKey,
    required this.totalSecondsMonth,
    required this.totalPlaysMonth,
    required this.todaySeconds,
    this.mostActiveDate,
    this.mostActiveSeconds = 0,
    required this.dailySeries,
    required this.topTracks,
    required this.topArtists,
    required this.installedAtMs,
  });

  final String monthKey; // YYYY-MM
  final int totalSecondsMonth;
  final int totalPlaysMonth;
  final int todaySeconds;
  final String? mostActiveDate;
  final int mostActiveSeconds;
  final List<DailyListeningPoint> dailySeries;
  final List<TopTrackStat> topTracks;
  final List<TopArtistStat> topArtists;
  final int installedAtMs;

  double get totalMinutesMonth => totalSecondsMonth / 60.0;
  double get todayMinutes => todaySeconds / 60.0;
}

@immutable
class TagWriteResult {
  const TagWriteResult({
    required this.success,
    required this.message,
  });

  final bool success;
  final String message;
}
