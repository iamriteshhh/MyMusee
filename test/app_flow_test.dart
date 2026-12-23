import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mymuse/controllers/library_controller.dart';
import 'package:mymuse/controllers/playback_controller.dart';
import 'package:mymuse/controllers/playlist_controller.dart';
import 'package:mymuse/controllers/stats_controller.dart';
import 'package:mymuse/controllers/theme_controller.dart';
import 'package:mymuse/data/app_database.dart';
import 'package:mymuse/data/library_repository.dart';
import 'package:mymuse/data/playlist_repository.dart';
import 'package:mymuse/data/stats_repository.dart';
import 'package:mymuse/models/domain.dart';
import 'package:mymuse/services/artwork_cache.dart';
import 'package:mymuse/services/audio_handler.dart';
import 'package:mymuse/services/folder_picker.dart';
import 'package:mymuse/services/library_scanner.dart';
import 'package:mymuse/services/tag_service.dart';
import 'package:mymuse/theme/mymuse_theme.dart';
import 'package:mymuse/ui/screens/desktop_shell.dart';
import 'package:mymuse/ui/screens/phone_shell.dart';
import 'package:mymuse/ui/widgets/now_playing_sheet.dart';
import 'package:provider/provider.dart';

import 'fake_audio_platform.dart';

/// The whole app below the widgets, on an in-memory database and a fake player.
class TestApp {
  final platform = FakeAudioPlatform.install();
  final db = AppDatabase(NativeDatabase.memory());
  late final libraryRepo = LibraryRepository(db);
  late final playlistRepo = PlaylistRepository(db, libraryRepo);
  late final statsRepo = StatsRepository(db, libraryRepo);
  final handler = MyMuseAudioHandler();
  final artwork = ArtworkCache();
  late final stats = StatsController(statsRepo);
  late final theme = ThemeController(db);
  late final PlaylistController playlists = PlaylistController(
    playlistRepo,
    FolderPickerService(),
    artwork,
    onLikesChanged: () => library.reloadTracks(),
  );
  late final PlaybackController playback = PlaybackController(
    db: db,
    libraryRepository: libraryRepo,
    statsRepository: statsRepo,
    audioHandler: handler,
    onStatsChanged: stats.load,
    onUnsupportedTrack: (id) => library.markUnsupported(id),
  );
  late final LibraryController library = LibraryController(
    db: db,
    repository: libraryRepo,
    scanner: LibraryScannerService(TagService(artwork), artwork),
    picker: FolderPickerService(),
    tagService: TagService(artwork),
    artworkCache: artwork,
    onTracksUpdated: (tracks) {
      playback.syncLatestTracks(tracks);
      unawaited(playlists.refresh());
    },
  );

  static Future<TestApp> create({int songs = 3}) async {
    final app = TestApp();
    await app.libraryRepo
        .applyRescan([for (int i = 1; i <= songs; i++) scannedSong(i)]);
    await app.library.initialize();
    await app.stats.load();
    await settle();
    return app;
  }

  Widget widget(Widget home) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: playback),
          ChangeNotifierProvider.value(value: playlists),
          ChangeNotifierProvider.value(value: stats),
        ],
        child: MaterialApp(theme: MyMuseTheme.dark(), home: home),
      );
}

Future<void> settle([int ms = 100]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    // The default test font draws every glyph as a wide square.
    final fonts = Directory(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
    );
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('${fonts.path}/Roboto-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  test('repeat one counts every finished play exactly once', () async {
    final app = await TestApp.create();
    await app.handler.setRepeatOption(RepeatModeOption.one);
    await app.playback.playFromList(app.library.sortedTracks, 0);
    for (int play = 0; play < 2; play++) {
      await settle(400);
      app.platform.player.complete();
      await settle();
    }
    final rows = await app.db.select(app.db.playSessions).get();
    expect(rows.where((r) => r.counted).length, 2);
  });

  test('restart resumes the saved song and position', () async {
    final app = await TestApp.create();
    await app.playback.playFromList(app.library.sortedTracks, 1);
    await app.playback.seek(const Duration(seconds: 3));
    await app.handler.pause();
    await settle();
    final savedId = app.playback.currentTrack!.id;

    final again = PlaybackController(
      db: app.db,
      libraryRepository: app.libraryRepo,
      statsRepository: app.statsRepo,
      audioHandler: MyMuseAudioHandler(),
      onStatsChanged: () async {},
      onUnsupportedTrack: (_) async {},
    );
    await again.restoreState();
    await settle();
    expect(again.currentTrack!.id, savedId);
    expect(again.isPlaying, isFalse);
    expect(
      int.parse((await app.db.getStateValue('queue_position_ms'))!),
      greaterThanOrEqualTo(3000),
    );
  });

  test('placeholders and unchanged tags are not stored as edits', () async {
    final app = await TestApp.create(songs: 0);
    await app.libraryRepo.applyRescan([scannedSong(1, artist: '')]);
    await app.library.reloadTracks();
    final track = app.library.allTracks.single;
    expect(track.displayArtist, 'Unknown artist');
    expect(track.editableArtist, '');

    await app.library.saveMetadataAppOnly(
      trackId: track.id,
      title: 'New title',
      artist: track.editableArtist,
      album: track.editableAlbum,
    );
    final saved = app.library.allTracks.single;
    expect(saved.overrideTitle, 'New title');
    expect(saved.overrideArtist, isNull);
    expect(saved.overrideAlbum, isNull);
  });

  test('cleared lyrics stay cleared and a rescan retries unsupported files',
      () async {
    final app = await TestApp.create(songs: 1);
    final id = app.library.allTracks.single.id;
    await app.libraryRepo.syncTrackBaseTagsAfterFileWrite(
      trackId: id,
      title: 'T',
      artist: 'A',
      album: 'B',
      lyrics: 'embedded words',
      sizeBytes: 1,
      modifiedMs: 1,
    );
    await app.library.markUnsupported(id);
    await app.library.saveLyricsAppOnly(trackId: id, lyrics: '');
    expect(app.library.allTracks.single.effectiveLyrics, isNull);
    expect(app.library.allTracks.single.isUnsupported, isTrue);

    await app.libraryRepo.applyRescan([scannedSong(1)]);
    await app.library.reloadTracks();
    expect(app.library.allTracks.single.isUnsupported, isFalse);
  });

  test('an open playlist follows likes and removals made elsewhere', () async {
    final app = await TestApp.create();
    final id = await app.playlists.createPlaylist('Mix');
    final songs = app.library.sortedTracks;
    await app.playlists.addTracksToPlaylist(id, [for (final t in songs) t.id]);

    await app.playlists.toggleLike(songs.first.id);
    await settle();
    expect(app.playlists.tracksFor(id).first.isLiked, isTrue);

    await app.library.removeMissingTrack(songs.first);
    await settle();
    expect(app.playlists.tracksFor(id).length, 2);
    expect(app.playlists.findById(id)!.trackCount, 2);
  });

  test('one unreadable folder does not hide the rest of the library', () async {
    final root = await Directory.systemTemp.createTemp('mymuse_scan');
    final locked = await Directory('${root.path}/a_locked').create();
    await Directory('${root.path}/b/c').create(recursive: true);
    await File('${root.path}/one.mp3').writeAsString('x');
    await File('${root.path}/b/c/two.flac').writeAsString('x');
    await File('${root.path}/b/notes.txt').writeAsString('x');
    final user = Platform.environment['USERNAME']!;
    final path = locked.path.replaceAll('/', r'\');
    Process.runSync('icacls', [path, '/deny', '$user:(RD)']);
    addTearDown(() {
      Process.runSync('icacls', [path, '/remove:d', user]);
      root.deleteSync(recursive: true);
    });
    expect(() => locked.listSync(), throwsA(isA<FileSystemException>()));

    final artwork = ArtworkCache();
    final result = await LibraryScannerService(TagService(artwork), artwork)
        .scan(folders: [root.path]);
    expect(
      {for (final f in result.files) f.filePath!.split(RegExp(r'[\\/]')).last},
      {'one.mp3', 'two.flac'},
    );
  }, skip: !Platform.isWindows);

  Future<TestApp> pumpApp(WidgetTester tester, Size size, Widget home) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final app = (await tester.runAsync(() async {
      final app = await TestApp.create(songs: 20);
      await app.playback.playFromList(app.library.sortedTracks, 0);
      await app.handler.pause();
      await settle();
      return app;
    }))!;
    await tester.pumpWidget(app.widget(home));
    await tester.pump(const Duration(milliseconds: 400));
    return app;
  }

  for (final width in [680.0, 760.0, 900.0, 1280.0]) {
    testWidgets('desktop layout fits a $width px window', (tester) async {
      await pumpApp(tester, Size(width, 600), const DesktopShell());
      expect(tester.takeException(), isNull);
      for (final tip in ['Queue panel (Q)', 'Lyrics panel (L)']) {
        await tester.tap(find.byTooltip(tip));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: tip);
      }
      for (final icon in [Icons.search_rounded, Icons.settings_outlined]) {
        await tester.tap(find.byIcon(icon).first);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: '$icon');
      }
    });
  }

  for (final size in const [Size(320, 568), Size(360, 740), Size(640, 340)]) {
    testWidgets('phone screens fit $size', (tester) async {
      await pumpApp(tester, size, const PhoneShell());
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Next track'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, size, NowPlayingSheet(onOpenDetails: (_) {}));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('system back closes a playlist, then returns to Library',
      (tester) async {
    await pumpApp(tester, const Size(360, 740), const PhoneShell());
    await tester.tap(find.text('Playlists'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Liked Songs'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to playlists'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to playlists'), findsNothing);
    expect(find.text('New'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Sort songs'), findsOneWidget);
  });
}
