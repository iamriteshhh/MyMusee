import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/domain.dart';
import 'app_database.dart';
import 'library_repository.dart';

/// Repository for Playlists, manual track order, Save-this-order, and immutable Liked Songs.
class PlaylistRepository {
  PlaylistRepository(this.db, this.libraryRepository);

  final AppDatabase db;
  final LibraryRepository libraryRepository;
  static const _uuid = Uuid();

  Future<List<PlaylistSummary>> loadPlaylists() async {
    final likesRows = await db.select(db.likes).get();
    final likedSummary = PlaylistSummary(
      id: kLikedSongsPlaylistId,
      name: 'Liked Songs',
      trackCount: likesRows.length,
      createdAtMs: 0,
      isSystem: true,
    );

    final userPlaylists = await (db.select(db.playlists)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAtMs)]))
        .get();

    final items = await db.select(db.playlistItems).get();
    final counts = <String, int>{};
    for (final item in items) {
      counts[item.playlistId] = (counts[item.playlistId] ?? 0) + 1;
    }

    return [
      likedSummary,
      for (final p in userPlaylists)
        PlaylistSummary(
          id: p.id,
          name: p.name,
          imagePath: p.imagePath,
          trackCount: counts[p.id] ?? 0,
          createdAtMs: p.createdAtMs,
          isSystem: p.isSystem,
        ),
    ];
  }

  Future<List<TrackEntry>> loadPlaylistTracks(String playlistId) async {
    final allTracks = await libraryRepository.loadAllTracks();
    final byId = {for (final t in allTracks) t.id: t};

    if (playlistId == kLikedSongsPlaylistId) {
      final likes = await (db.select(db.likes)
            ..orderBy([(t) => OrderingTerm.desc(t.likedAtMs)]))
          .get();
      final result = <TrackEntry>[];
      for (int i = 0; i < likes.length; i++) {
        final t = byId[likes[i].trackId];
        if (t != null) {
          result.add(
            t.copyWith(
              isLiked: true,
              playlistAddedAtMs: likes[i].likedAtMs,
              playlistPosition: i,
            ),
          );
        }
      }
      return result;
    }

    final rows = await (db.select(db.playlistItems)
          ..where((t) => t.playlistId.equals(playlistId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    final result = <TrackEntry>[];
    for (final row in rows) {
      final t = byId[row.trackId];
      if (t != null) {
        result.add(
          t.copyWith(
            playlistItemId: row.id,
            playlistAddedAtMs: row.addedAtMs,
            playlistPosition: row.position,
          ),
        );
      }
    }
    return result;
  }

  Future<String> createPlaylist(String name, {String? imagePath}) async {
    final id = _uuid.v4();
    await db.into(db.playlists).insert(
          PlaylistsCompanion.insert(
            id: id,
            name: name.trim(),
            imagePath: Value(imagePath),
            createdAtMs: DateTime.now().millisecondsSinceEpoch,
            isSystem: const Value(false),
          ),
        );
    return id;
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    if (playlistId == kLikedSongsPlaylistId) {
      throw StateError('Liked Songs cannot be renamed.');
    }
    await (db.update(db.playlists)..where((t) => t.id.equals(playlistId)))
        .write(PlaylistsCompanion(name: Value(newName.trim())));
  }

  Future<void> setPlaylistImage(String playlistId, String? imagePath) async {
    if (playlistId == kLikedSongsPlaylistId) {
      throw StateError('Liked Songs image cannot be changed.');
    }
    await (db.update(db.playlists)..where((t) => t.id.equals(playlistId)))
        .write(PlaylistsCompanion(imagePath: Value(imagePath)));
  }

  Future<void> deletePlaylist(String playlistId) async {
    if (playlistId == kLikedSongsPlaylistId) {
      throw StateError('Liked Songs cannot be deleted.');
    }
    await (db.delete(db.playlists)..where((t) => t.id.equals(playlistId))).go();
  }

  Future<void> addTrackToPlaylist(String playlistId, int trackId) async {
    if (playlistId == kLikedSongsPlaylistId) {
      await setLiked(trackId, true);
      return;
    }
    final existing = await (db.select(db.playlistItems)
          ..where((t) => t.playlistId.equals(playlistId)))
        .get();
    final nextPos = existing.isEmpty
        ? 0
        : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) + 1;
    await db.into(db.playlistItems).insert(
          PlaylistItemsCompanion.insert(
            playlistId: playlistId,
            trackId: trackId,
            position: nextPos,
            addedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> addTracksToPlaylist(String playlistId, List<int> trackIds) async {
    if (trackIds.isEmpty) return;
    if (playlistId == kLikedSongsPlaylistId) {
      for (final id in trackIds) {
        await setLiked(id, true);
      }
      return;
    }
    final existing = await (db.select(db.playlistItems)
          ..where((t) => t.playlistId.equals(playlistId)))
        .get();
    var nextPos = existing.isEmpty
        ? 0
        : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) + 1;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction(() async {
      for (final id in trackIds) {
        await db.into(db.playlistItems).insert(
              PlaylistItemsCompanion.insert(
                playlistId: playlistId,
                trackId: id,
                position: nextPos++,
                addedAtMs: now,
              ),
            );
      }
    });
  }

  Future<void> removePlaylistItem({
    required String playlistId,
    required TrackEntry entry,
  }) async {
    if (playlistId == kLikedSongsPlaylistId) {
      await setLiked(entry.id, false);
      return;
    }
    if (entry.playlistItemId != null) {
      await (db.delete(db.playlistItems)
            ..where((t) => t.id.equals(entry.playlistItemId!)))
          .go();
    } else {
      await (db.delete(db.playlistItems)
            ..where(
              (t) =>
                  t.playlistId.equals(playlistId) & t.trackId.equals(entry.id),
            ))
          .go();
    }
    await _normalizePositions(playlistId);
  }

  /// Persists the exact supplied order as the permanent manual order for a user playlist.
  Future<void> savePlaylistOrder(
    String playlistId,
    List<TrackEntry> orderedEntries,
  ) async {
    if (playlistId == kLikedSongsPlaylistId) return;
    await db.transaction(() async {
      for (int i = 0; i < orderedEntries.length; i++) {
        final item = orderedEntries[i];
        if (item.playlistItemId != null) {
          await (db.update(db.playlistItems)
                ..where((t) => t.id.equals(item.playlistItemId!)))
              .write(PlaylistItemsCompanion(position: Value(i)));
        }
      }
    });
  }

  Future<bool> toggleLike(int trackId) async {
    final existing = await (db.select(db.likes)
          ..where((t) => t.trackId.equals(trackId)))
        .getSingleOrNull();
    final nowLiked = existing == null;
    await setLiked(trackId, nowLiked);
    return nowLiked;
  }

  Future<void> setLiked(int trackId, bool liked) async {
    if (liked) {
      await db.into(db.likes).insertOnConflictUpdate(
            LikesCompanion.insert(
              trackId: Value(trackId),
              likedAtMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
    } else {
      await (db.delete(db.likes)..where((t) => t.trackId.equals(trackId))).go();
    }
  }

  Future<void> _normalizePositions(String playlistId) async {
    final remaining = await (db.select(db.playlistItems)
          ..where((t) => t.playlistId.equals(playlistId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    await db.transaction(() async {
      for (int i = 0; i < remaining.length; i++) {
        await (db.update(db.playlistItems)
              ..where((t) => t.id.equals(remaining[i].id)))
            .write(PlaylistItemsCompanion(position: Value(i)));
      }
    });
  }
}
