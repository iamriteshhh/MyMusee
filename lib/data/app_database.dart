import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Scanned audio files discovered from Android MediaStore or Windows folders.
class Tracks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get sourceUri => text().unique()();
  TextColumn get filePath => text().nullable()();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  IntColumn get modifiedMs => integer().withDefault(const Constant(0))();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get artist => text().withDefault(const Constant(''))();
  TextColumn get album => text().withDefault(const Constant(''))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get dateAddedMs => integer()();
  IntColumn get year => integer().nullable()();
  IntColumn get trackNumber => integer().nullable()();
  TextColumn get genre => text().nullable()();
  TextColumn get embeddedLyrics => text().nullable()();
  TextColumn get artworkPath => text().nullable()();
  TextColumn get format => text().nullable()();
  BoolColumn get isMissing => boolean().withDefault(const Constant(false))();
  BoolColumn get isUnsupported => boolean().withDefault(const Constant(false))();
}

/// User-edited metadata, artwork, and plain-text lyrics (app-only until user writes to file).
class TrackOverrides extends Table {
  IntColumn get trackId => integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text().nullable()();
  TextColumn get artist => text().nullable()();
  TextColumn get album => text().nullable()();
  TextColumn get artworkPath => text().nullable()();
  TextColumn get lyrics => text().nullable()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

class Playlists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get imagePath => text().nullable()();
  IntColumn get createdAtMs => integer()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PlaylistItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get playlistId => text().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get trackId => integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get addedAtMs => integer()();
}

class Likes extends Table {
  IntColumn get trackId => integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get likedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

/// User-written artist and album notes ("About this music").
/// `kind` is either `'artist'` or `'album'`.
class Notes extends Table {
  TextColumn get kind => text()();
  TextColumn get entityKey => text()();
  TextColumn get body => text()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {kind, entityKey};
}

/// Individual listening sessions used to compute Sound Capsule stats privately on-device.
class PlaySessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get trackId => integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get startedAtMs => integer()();
  TextColumn get localDate => text()(); // YYYY-MM-DD in local time
  IntColumn get secondsListened => integer().withDefault(const Constant(0))();
  BoolColumn get counted => boolean().withDefault(const Constant(false))();
}

/// Key-value persisted app state: queue track IDs, queue index, position, repeat mode, folders, theme, install timestamp.
class AppState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Tracks,
    TrackOverrides,
    Playlists,
    PlaylistItems,
    Likes,
    Notes,
    PlaySessions,
    AppState,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.defaults()
      : super(
          driftDatabase(
            name: 'mymuse_library',
            native: const DriftNativeOptions(shareAcrossIsolates: false),
          ),
        );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('PRAGMA foreign_keys = ON;');
          await _ensureInitialDefaults();
        },
        onUpgrade: (m, from, to) async {
          // Schema evolution hooks go here for future releases.
          await customStatement('PRAGMA foreign_keys = ON;');
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await _ensureInitialDefaults();
        },
      );

  Future<void> _ensureInitialDefaults() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = await (select(appState)
          ..where((t) => t.key.equals('installed_at_ms')))
        .getSingleOrNull();
    if (existing == null) {
      await into(appState).insertOnConflictUpdate(
        AppStateCompanion.insert(
          key: 'installed_at_ms',
          value: '$now',
        ),
      );
    }
  }

  Future<String?> getStateValue(String key) async {
    final row = await (select(appState)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setStateValue(String key, String value) async {
    await into(appState).insertOnConflictUpdate(
      AppStateCompanion.insert(key: key, value: value),
    );
  }
}
