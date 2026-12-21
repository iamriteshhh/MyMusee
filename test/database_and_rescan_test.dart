import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymuse/data/app_database.dart';
import 'package:mymuse/data/library_repository.dart';
import 'package:mymuse/data/playlist_repository.dart';
import 'package:mymuse/data/stats_repository.dart';
import 'package:mymuse/models/domain.dart';

AppDatabase _openMemoryDb() => AppDatabase(NativeDatabase.memory());

void main() {
  late AppDatabase db;
  late LibraryRepository libRepo;
  late PlaylistRepository plRepo;
  late StatsRepository statsRepo;

  setUp(() {
    db = _openMemoryDb();
    libRepo = LibraryRepository(db);
    plRepo = PlaylistRepository(db, libRepo);
    statsRepo = StatsRepository(db, libRepo);
  });

  tearDown(() => db.close());

  test('initial schema records installed_at_ms and rejects renaming/deleting Liked Songs', () async {
    final installed = await db.getStateValue('installed_at_ms');
    expect(installed, isNotNull);
    expect(db.schemaVersion, 1);

    await expectLater(
      plRepo.renamePlaylist(kLikedSongsPlaylistId, 'Favorites'),
      throwsStateError,
    );
    await expectLater(
      plRepo.deletePlaylist(kLikedSongsPlaylistId),
      throwsStateError,
    );
  });

  test('rescan updates in place, preserves overrides/likes/playlists, and marks missing tracks', () async {
    final r1 = await libRepo.applyRescan(const [
      ScannedAudioFile(
        sourceUri: 'file:///music/song1.mp3',
        filePath: r'D:\Music\song1.mp3',
        sizeBytes: 500000,
        modifiedMs: 1000,
        title: 'Original Title',
        artist: 'Artist A',
        album: 'Album A',
        durationMs: 180000,
        dateAddedMs: 1000,
      ),
      ScannedAudioFile(
        sourceUri: 'file:///music/song2.mp3',
        filePath: r'D:\Music\song2.mp3',
        sizeBytes: 600000,
        modifiedMs: 1000,
        title: 'Vanishing Song',
        artist: 'Artist B',
        album: 'Album B',
        durationMs: 200000,
        dateAddedMs: 1000,
      ),
    ]);
    expect(r1.addedCount, 2);

    final tracks = await libRepo.loadAllTracks();
    final s1 = tracks.firstWhere((t) => t.title == 'Original Title');
    final s2 = tracks.firstWhere((t) => t.title == 'Vanishing Song');

    await libRepo.saveTrackOverrides(
      trackId: s1.id,
      title: 'My Custom Title',
      artist: 'Artist A',
      album: 'Album A',
      updateMetadata: true,
      lyrics: 'Custom verse line',
      updateLyrics: true,
    );
    await plRepo.setLiked(s1.id, true);
    final plId = await plRepo.createPlaylist('Roadtrip');
    await plRepo.addTrackToPlaylist(plId, s1.id);
    await plRepo.addTrackToPlaylist(plId, s2.id);

    // Cancelled scan must NOT mark s2 missing.
    final cancelled = await libRepo.applyRescan(const [
      ScannedAudioFile(
        sourceUri: 'file:///music/song1.mp3',
        filePath: r'D:\Music\song1.mp3',
        sizeBytes: 500500,
        modifiedMs: 2000,
        title: 'Updated Raw Tag',
        artist: 'Artist A',
        album: 'Album A',
        durationMs: 180000,
        dateAddedMs: 1000,
      ),
    ], cancelled: true);
    expect(cancelled.cancelled, isTrue);
    expect((await libRepo.getTrackById(s2.id))!.isMissing, isFalse);

    // Full rescan: s1 updated in place (overrides preserved!), s2 marked missing (still in playlist!)
    final r2 = await libRepo.applyRescan(const [
      ScannedAudioFile(
        sourceUri: 'file:///music/song1.mp3',
        filePath: r'D:\Music\song1.mp3',
        sizeBytes: 500500,
        modifiedMs: 2000,
        title: 'Updated Raw Tag',
        artist: 'Artist A',
        album: 'Album A',
        durationMs: 180000,
        dateAddedMs: 1000,
      ),
    ]);
    expect(r2.updatedCount, 1);
    expect(r2.markedMissingCount, 1);

    final refreshed1 = (await libRepo.getTrackById(s1.id))!;
    expect(refreshed1.displayTitle, 'My Custom Title');
    expect(refreshed1.effectiveLyrics, 'Custom verse line');
    expect(refreshed1.isLiked, isTrue);
    expect(refreshed1.isMissing, isFalse);

    final refreshed2 = (await libRepo.getTrackById(s2.id))!;
    expect(refreshed2.isMissing, isTrue);

    final plTracks = await plRepo.loadPlaylistTracks(plId);
    expect(plTracks.length, 2);
  });

  test('moved file matching auto-relinks exact matches and flags uncertain matches', () async {
    await libRepo.applyRescan(const [
      ScannedAudioFile(
        sourceUri: 'file:///old/exact.mp3',
        filePath: r'D:\Old\exact.mp3',
        sizeBytes: 420000,
        modifiedMs: 1000,
        title: 'Exact Track',
        artist: 'Exact Artist',
        album: 'Exact Album',
        durationMs: 150000,
        dateAddedMs: 1000,
      ),
      ScannedAudioFile(
        sourceUri: 'file:///old/fuzzy.mp3',
        filePath: r'D:\Old\fuzzy.mp3',
        sizeBytes: 330000,
        modifiedMs: 1000,
        title: 'Fuzzy Track',
        artist: 'Fuzzy Artist',
        album: 'Old Album',
        durationMs: 140000,
        dateAddedMs: 1000,
      ),
    ]);

    final initial = await libRepo.loadAllTracks();
    final exactId = initial.firstWhere((t) => t.title == 'Exact Track').id;
    await plRepo.setLiked(exactId, true);

    final report = await libRepo.applyRescan(const [
      // Exact size + duration + title/artist/album -> auto-relink!
      ScannedAudioFile(
        sourceUri: 'file:///new/exact_moved.mp3',
        filePath: r'D:\New\exact_moved.mp3',
        sizeBytes: 420000,
        modifiedMs: 2000,
        title: 'Exact Track',
        artist: 'Exact Artist',
        album: 'Exact Album',
        durationMs: 150000,
        dateAddedMs: 2000,
      ),
      // Different album tag -> uncertain move!
      ScannedAudioFile(
        sourceUri: 'file:///new/fuzzy_moved.mp3',
        filePath: r'D:\New\fuzzy_moved.mp3',
        sizeBytes: 330000,
        modifiedMs: 2000,
        title: 'Fuzzy Track',
        artist: 'Fuzzy Artist',
        album: 'New Album Name',
        durationMs: 140000,
        dateAddedMs: 2000,
      ),
    ]);

    expect(report.autoRelinkedCount, 1);
    expect(report.uncertainMoves.length, 1);

    final exactAfter = (await libRepo.getTrackById(exactId))!;
    expect(exactAfter.sourceUri, 'file:///new/exact_moved.mp3');
    expect(exactAfter.isLiked, isTrue);
    expect(exactAfter.isMissing, isFalse);

    // User confirms uncertain move is the same song.
    await libRepo.resolveMoveCandidate(
      report.uncertainMoves.first,
      linkToExisting: true,
    );
    final allAfter = await libRepo.loadAllTracks();
    expect(allAfter.length, 2);
    expect(allAfter.every((t) => !t.isMissing), isTrue);
  });

  test('playlist save order persists and Sound Capsule caps top 5 tracks/artists', () async {
    final files = List.generate(
      7,
      (i) => ScannedAudioFile(
        sourceUri: 'file:///music/t$i.mp3',
        sizeBytes: 10000 + i,
        modifiedMs: 1000,
        title: 'Track $i',
        artist: 'Artist $i',
        album: 'Album $i',
        durationMs: 120000,
        dateAddedMs: 1000 + i,
      ),
    );
    await libRepo.applyRescan(files);
    final tracks = await libRepo.loadAllTracks();

    final plId = await plRepo.createPlaylist('Study');
    await plRepo.addTrackToPlaylist(plId, tracks[0].id);
    await plRepo.addTrackToPlaylist(plId, tracks[1].id);
    await plRepo.addTrackToPlaylist(plId, tracks[2].id);

    final loaded = await plRepo.loadPlaylistTracks(plId);
    final reversed = loaded.reversed.toList();
    await plRepo.savePlaylistOrder(plId, reversed);
    final reloaded = await plRepo.loadPlaylistTracks(plId);
    expect(reloaded.map((t) => t.id).toList(), reversed.map((t) => t.id).toList());

    // Record listening sessions across 7 tracks in December 2026
    for (int i = 0; i < 7; i++) {
      final plays = i + 1;
      for (int p = 0; p < plays; p++) {
        await statsRepo.upsertSession(
          trackId: tracks[i].id,
          startedAt: DateTime(2026, 12, 21, 12, p),
          localDate: '2026-12-21',
          secondsListened: 60,
          counted: true,
        );
      }
    }
    // Uncounted short listen should add seconds but NOT play count
    await statsRepo.upsertSession(
      trackId: tracks[0].id,
      startedAt: DateTime(2026, 12, 20, 12, 0),
      localDate: '2026-12-20',
      secondsListened: 15,
      counted: false,
    );

    final stats = await statsRepo.loadMonthStats('2026-12');
    expect(stats.topTracks.length, 5);
    expect(stats.topArtists.length, 5);
    expect(stats.topTracks.first.trackId, tracks[6].id);
    expect(stats.topTracks.first.playCount, 7);
    expect(stats.totalPlaysMonth, 28); // 1+2+3+4+5+6+7
    expect(stats.totalSecondsMonth, 28 * 60 + 15);
    final day20 = stats.dailySeries.firstWhere((d) => d.localDate == '2026-12-20');
    expect(day20.seconds, 15);
  });

  test('artist and album notes persist and clear when emptied', () async {
    await libRepo.saveNote(kind: 'artist', entityKey: 'MyMuse Lab', body: 'Warm synth duo');
    expect(
      await libRepo.getNote(kind: 'artist', entityKey: 'mymuse lab'),
      'Warm synth duo',
    );
    await libRepo.saveNote(kind: 'artist', entityKey: 'MyMuse Lab', body: '   ');
    expect(await libRepo.getNote(kind: 'artist', entityKey: 'MyMuse Lab'), isNull);
  });

  test('clearTrackOverrides restores raw tags and addTracksToPlaylist appends in order', () async {
    await libRepo.applyRescan(const [
      ScannedAudioFile(
        sourceUri: 'file:///music/a.mp3',
        sizeBytes: 1000,
        modifiedMs: 1,
        title: 'Raw A',
        artist: 'Artist A',
        album: 'Album A',
        durationMs: 60000,
        dateAddedMs: 10,
      ),
      ScannedAudioFile(
        sourceUri: 'file:///music/b.mp3',
        sizeBytes: 2000,
        modifiedMs: 2,
        title: 'Raw B',
        artist: 'Artist B',
        album: 'Album B',
        durationMs: 60000,
        dateAddedMs: 20,
      ),
    ]);
    final all = await libRepo.loadAllTracks();
    final a = all.firstWhere((t) => t.title == 'Raw A');
    final b = all.firstWhere((t) => t.title == 'Raw B');

    await libRepo.saveTrackOverrides(
      trackId: a.id,
      title: 'Edited A',
      artist: 'Edited Artist',
      album: 'Edited Album',
      updateMetadata: true,
    );
    expect((await libRepo.getTrackById(a.id))!.displayTitle, 'Edited A');

    await libRepo.clearTrackOverrides(a.id);
    final reset = (await libRepo.getTrackById(a.id))!;
    expect(reset.displayTitle, 'Raw A');
    expect(reset.hasUserOverrides, isFalse);

    final plId = await plRepo.createPlaylist('Batch Test');
    await plRepo.addTracksToPlaylist(plId, [b.id, a.id]);
    final plTracks = await plRepo.loadPlaylistTracks(plId);
    expect(plTracks.map((t) => t.id).toList(), [b.id, a.id]);
  });
}
