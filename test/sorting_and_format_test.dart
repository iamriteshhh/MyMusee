import 'package:flutter_test/flutter_test.dart';
import 'package:mymuse/models/domain.dart';
import 'package:mymuse/ui/utils/formatters.dart';

TrackEntry _makeTrack({
  required int id,
  required String title,
  String artist = 'Artist',
  String album = 'Album',
  int durationMs = 180000,
  int dateAddedMs = 1000,
  int? playlistPosition,
  int? playlistAddedAtMs,
}) {
  return TrackEntry(
    id: id,
    sourceUri: 'file:///music/$id.mp3',
    sizeBytes: 1000,
    modifiedMs: 1000,
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    dateAddedMs: dateAddedMs,
    isMissing: false,
    playlistPosition: playlistPosition,
    playlistAddedAtMs: playlistAddedAtMs,
  );
}

void main() {
  group('Sorting and repeat modes', () {
    final sample = [
      _makeTrack(
        id: 1,
        title: 'Zephyr',
        artist: 'Beta',
        album: 'Gamma',
        durationMs: 240000,
        dateAddedMs: 100,
        playlistPosition: 1,
        playlistAddedAtMs: 200,
      ),
      _makeTrack(
        id: 2,
        title: 'alpha',
        artist: 'Charlie',
        album: 'Alpha',
        durationMs: 90000,
        dateAddedMs: 300,
        playlistPosition: 0,
        playlistAddedAtMs: 100,
      ),
      _makeTrack(
        id: 3,
        title: '夜明け',
        artist: 'Alpha',
        album: 'Beta',
        durationMs: 180000,
        dateAddedMs: 200,
        playlistPosition: 2,
        playlistAddedAtMs: 300,
      ),
    ];

    test('sortTracks handles title A-Z, Z-A, newest, oldest, artist, album, duration', () {
      expect(
        sortTracks(sample, TrackSortOption.titleAsc).map((t) => t.id).toList(),
        [2, 1, 3],
      );
      expect(
        sortTracks(sample, TrackSortOption.titleDesc).map((t) => t.id).toList(),
        [3, 1, 2],
      );
      expect(
        sortTracks(sample, TrackSortOption.dateAddedNewest).map((t) => t.id).toList(),
        [2, 3, 1],
      );
      expect(
        sortTracks(sample, TrackSortOption.dateAddedOldest).map((t) => t.id).toList(),
        [1, 3, 2],
      );
      expect(
        sortTracks(sample, TrackSortOption.artistAsc).map((t) => t.id).toList(),
        [3, 1, 2],
      );
      expect(
        sortTracks(sample, TrackSortOption.albumAsc).map((t) => t.id).toList(),
        [2, 3, 1],
      );
      expect(
        sortTracks(sample, TrackSortOption.durationDesc).map((t) => t.id).toList(),
        [1, 3, 2],
      );
    });

    test('sortPlaylistTracks preserves manual order vs view sorts', () {
      expect(
        sortPlaylistTracks(sample, PlaylistSortOption.manual).map((t) => t.id).toList(),
        [2, 1, 3],
      );
      expect(
        sortPlaylistTracks(sample, PlaylistSortOption.dateAddedNewest).map((t) => t.id).toList(),
        [3, 1, 2],
      );
      expect(
        sortPlaylistTracks(sample, PlaylistSortOption.dateAddedOldest).map((t) => t.id).toList(),
        [2, 1, 3],
      );
    });

    test('RepeatModeOption cycles off -> all -> one -> off', () {
      expect(RepeatModeOption.off.next, RepeatModeOption.all);
      expect(RepeatModeOption.all.next, RepeatModeOption.one);
      expect(RepeatModeOption.one.next, RepeatModeOption.off);
    });

    test('duration and path formatters handle edge cases and Unicode', () {
      expect(formatDuration(const Duration(seconds: 65)), '1:05');
      expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(
        formatRemaining(const Duration(seconds: 20), const Duration(seconds: 65)),
        '-0:45',
      );
      expect(
        formatRemaining(const Duration(seconds: 90), const Duration(seconds: 65)),
        '-0:00',
      );
      expect(fallbackTitleFromPath(r'C:\Music\夜明け (Dawn).flac'), '夜明け (Dawn)');
      expect(fallbackTitleFromPath(r'C:\Music\100% Pure.mp3'), '100% Pure');
      expect(
        fallbackTitleFromPath('file:///music/%E5%A4%9C%E6%98%8E%E3%81%91.flac'),
        '夜明け',
      );
      expect(formatLocalDateKey(DateTime(2026, 4, 7, 23, 59)), '2026-04-07');
    });
  });
}
