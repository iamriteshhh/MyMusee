import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'controllers/library_controller.dart';
import 'controllers/playback_controller.dart';
import 'controllers/playlist_controller.dart';
import 'controllers/stats_controller.dart';
import 'controllers/theme_controller.dart';
import 'data/app_database.dart';
import 'data/library_repository.dart';
import 'data/playlist_repository.dart';
import 'data/stats_repository.dart';
import 'services/artwork_cache.dart';
import 'services/audio_handler.dart';
import 'services/folder_picker.dart';
import 'services/library_scanner.dart';
import 'services/tag_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase.defaults();
  final libraryRepo = LibraryRepository(db);
  final playlistRepo = PlaylistRepository(db, libraryRepo);
  final statsRepo = StatsRepository(db, libraryRepo);

  final artworkCache = ArtworkCache();
  final tagService = TagService(artworkCache);
  final scanner = LibraryScannerService(tagService, artworkCache);
  final picker = FolderPickerService();

  final audioHandler = await AudioService.init<MyMuseAudioHandler>(
    builder: MyMuseAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.mymuse.mymuse.channel.audio',
      androidNotificationChannelName: 'MyMuse playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  final themeController = ThemeController(db);
  final statsController = StatsController(statsRepo);

  late final LibraryController libraryController;
  late final PlaybackController playbackController;

  playbackController = PlaybackController(
    db: db,
    libraryRepository: libraryRepo,
    statsRepository: statsRepo,
    audioHandler: audioHandler,
    onStatsChanged: statsController.load,
    onUnsupportedTrack: (trackId) => libraryController.markUnsupported(trackId),
  );

  libraryController = LibraryController(
    db: db,
    repository: libraryRepo,
    scanner: scanner,
    picker: picker,
    tagService: tagService,
    artworkCache: artworkCache,
    onTracksUpdated: playbackController.syncLatestTracks,
  );

  final playlistController = PlaylistController(
    playlistRepo,
    picker,
    artworkCache,
    onLikesChanged: libraryController.reloadTracks,
  );

  await themeController.load();
  await libraryController.initialize();
  await playlistController.loadAll();
  await statsController.load();
  await playbackController.restoreState();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider.value(value: libraryController),
        ChangeNotifierProvider.value(value: playbackController),
        ChangeNotifierProvider.value(value: playlistController),
        ChangeNotifierProvider.value(value: statsController),
      ],
      child: const MyMuseApp(),
    ),
  );
}
