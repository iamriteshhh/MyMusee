/// Pure formatting and sorting utilities shared across UI, services, and tests.
library;

import '../../models/domain.dart';

String formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final mm = minutes.toString().padLeft(2, '0');
    return '$hours:$mm:$ss';
  }
  return '$minutes:$ss';
}

String formatRemaining(Duration position, Duration total) {
  final remaining = total - position;
  if (remaining.isNegative) return '-0:00';
  return '-${formatDuration(remaining)}';
}

String formatLocalDateKey(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String formatMonthKey(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  return '$y-$m';
}

String formatMonthLabel(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;
  final year = int.tryParse(parts[0]) ?? 2026;
  final month = int.tryParse(parts[1]) ?? 1;
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final idx = (month - 1).clamp(0, 11);
  return '${names[idx]} $year';
}

String formatShortDate(int millis) {
  if (millis <= 0) return '—';
  final dt = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

String formatMinutesSummary(double minutes) {
  if (minutes < 1 && minutes > 0) return '< 1 min';
  final rounded = minutes.round();
  if (rounded >= 60) {
    final h = rounded ~/ 60;
    final m = rounded % 60;
    return m == 0 ? '$h hr' : '$h hr $m min';
  }
  return '$rounded min';
}

/// Pure, deterministic track sorting function for both Library and unit tests.
List<TrackEntry> sortTracks(List<TrackEntry> input, TrackSortOption sort) {
  final list = List<TrackEntry>.from(input);
  int cmpText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  list.sort((a, b) {
    final primary = switch (sort) {
      TrackSortOption.titleAsc => cmpText(a.displayTitle, b.displayTitle),
      TrackSortOption.titleDesc => cmpText(b.displayTitle, a.displayTitle),
      TrackSortOption.dateAddedNewest => b.dateAddedMs.compareTo(a.dateAddedMs),
      TrackSortOption.dateAddedOldest => a.dateAddedMs.compareTo(b.dateAddedMs),
      TrackSortOption.artistAsc => cmpText(a.displayArtist, b.displayArtist),
      TrackSortOption.albumAsc => cmpText(a.displayAlbum, b.displayAlbum),
      TrackSortOption.durationDesc => b.durationMs.compareTo(a.durationMs),
    };
    if (primary != 0) return primary;
    final titleTie = cmpText(a.displayTitle, b.displayTitle);
    if (titleTie != 0) return titleTie;
    return a.id.compareTo(b.id);
  });
  return list;
}

/// Pure playlist view sorting. When `sort == manual`, keeps `playlistPosition`.
List<TrackEntry> sortPlaylistTracks(
  List<TrackEntry> input,
  PlaylistSortOption sort,
) {
  final list = List<TrackEntry>.from(input);
  int cmpText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  list.sort((a, b) {
    final primary = switch (sort) {
      PlaylistSortOption.manual =>
        (a.playlistPosition ?? 0).compareTo(b.playlistPosition ?? 0),
      PlaylistSortOption.titleAsc => cmpText(a.displayTitle, b.displayTitle),
      PlaylistSortOption.titleDesc => cmpText(b.displayTitle, a.displayTitle),
      PlaylistSortOption.dateAddedNewest =>
        (b.playlistAddedAtMs ?? b.dateAddedMs)
            .compareTo(a.playlistAddedAtMs ?? a.dateAddedMs),
      PlaylistSortOption.dateAddedOldest =>
        (a.playlistAddedAtMs ?? a.dateAddedMs)
            .compareTo(b.playlistAddedAtMs ?? b.dateAddedMs),
    };
    if (primary != 0) return primary;
    final titleTie = cmpText(a.displayTitle, b.displayTitle);
    if (titleTie != 0) return titleTie;
    return a.id.compareTo(b.id);
  });
  return list;
}

/// Extracts a clean display title from a filename when ID3/Vorbis tags are empty.
String fallbackTitleFromPath(String pathOrUri) {
  final isUri = pathOrUri.contains('://');
  final normalized = pathOrUri.replaceAll('\\', '/');
  final last = normalized.split('/').last.split('?').first;
  String decoded = last;
  if (isUri) {
    try {
      decoded = Uri.decodeComponent(last);
    } catch (_) {
      decoded = last;
    }
  }
  final dot = decoded.lastIndexOf('.');
  if (dot > 0) {
    return decoded.substring(0, dot).trim();
  }
  return decoded.trim();
}
