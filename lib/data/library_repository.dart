import 'package:drift/drift.dart';

import '../models/domain.dart';
import 'app_database.dart';

/// Repository for `tracks`, `track_overrides`, `likes` lookups, `notes`, and rescan merging.
class LibraryRepository {
  LibraryRepository(this.db);

  final AppDatabase db;

  Future<List<TrackEntry>> loadAllTracks() async {
    final rows = await db.select(db.tracks).get();
    final overridesList = await db.select(db.trackOverrides).get();
    final likesList = await db.select(db.likes).get();

    final overridesById = {for (final o in overridesList) o.trackId: o};
    final likedIds = {for (final l in likesList) l.trackId};

    return rows.map((row) {
      final ov = overridesById[row.id];
      return _toEntry(row, ov, likedIds.contains(row.id));
    }).toList();
  }

  Future<TrackEntry?> getTrackById(int id) async {
    final row = await (db.select(db.tracks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    final ov = await (db.select(db.trackOverrides)
          ..where((t) => t.trackId.equals(id)))
        .getSingleOrNull();
    final like = await (db.select(db.likes)
          ..where((t) => t.trackId.equals(id)))
        .getSingleOrNull();
    return _toEntry(row, ov, like != null);
  }

  Future<List<TrackEntry>> getTracksByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final all = await loadAllTracks();
    final map = {for (final t in all) t.id: t};
    return [for (final id in ids) if (map.containsKey(id)) map[id]!];
  }

  /// Updates rows in place on rescan and NEVER deletes user data (`track_overrides`,
  /// `likes`, `playlist_items`, `play_sessions`).
  ///
  /// When a tracked file disappears and a new file appears:
  /// - Exact unique match on `sizeBytes > 0`, `durationMs` (±1s), and non-empty
  ///   `title` + `artist` + `album` automatically relinks in place.
  /// - Partial/ambiguous matches are returned in `RescanReport.uncertainMoves` so
  ///   the user can confirm whether to relink or keep separate.
  Future<RescanReport> applyRescan(
    List<ScannedAudioFile> scannedFiles, {
    bool cancelled = false,
  }) async {
    final existingTracks = await loadAllTracks();
    final bySourceUri = <String, TrackEntry>{};
    final byNormalizedPath = <String, TrackEntry>{};

    for (final t in existingTracks) {
      bySourceUri[_normalizeUriKey(t.sourceUri)] = t;
      if (t.filePath != null && t.filePath!.isNotEmpty) {
        byNormalizedPath[_normalizePathKey(t.filePath!)] = t;
      }
    }

    final matchedTrackIds = <int>{};
    final unmatchedFiles = <ScannedAudioFile>[];
    int updatedCount = 0;

    await db.transaction(() async {
      for (final file in scannedFiles) {
        final uriKey = _normalizeUriKey(file.sourceUri);
        final pathKey =
            (file.filePath != null && file.filePath!.isNotEmpty)
                ? _normalizePathKey(file.filePath!)
                : null;
        final existing = bySourceUri[uriKey] ??
            (pathKey != null ? byNormalizedPath[pathKey] : null);

        if (existing != null) {
          matchedTrackIds.add(existing.id);
          updatedCount++;
          await (db.update(db.tracks)..where((t) => t.id.equals(existing.id)))
              .write(
            TracksCompanion(
              sourceUri: Value(file.sourceUri),
              filePath: Value(file.filePath),
              sizeBytes: Value(file.sizeBytes),
              modifiedMs: Value(file.modifiedMs),
              title: Value(file.title),
              artist: Value(file.artist),
              album: Value(file.album),
              durationMs: Value(
                file.durationMs > 0 ? file.durationMs : existing.durationMs,
              ),
              year: Value(file.year),
              trackNumber: Value(file.trackNumber),
              genre: Value(file.genre),
              embeddedLyrics: Value(
                file.embeddedLyrics ?? existing.embeddedLyrics,
              ),
              artworkPath: Value(file.artworkPath ?? existing.artworkPath),
              format: Value(file.format ?? existing.format),
              isMissing: const Value(false),
              // A rescan gives files that failed to play another chance.
              isUnsupported: const Value(false),
            ),
          );
        } else {
          unmatchedFiles.add(file);
        }
      }
    });

    if (cancelled) {
      // Do not mark unseen tracks missing or alter moved files on a cancelled scan.
      return RescanReport(
        addedCount: 0,
        updatedCount: updatedCount,
        autoRelinkedCount: 0,
        markedMissingCount: 0,
        uncertainMoves: const [],
        cancelled: true,
      );
    }

    final unseenTracks = existingTracks
        .where((t) => !matchedTrackIds.contains(t.id))
        .toList();

    final autoRelinkedTrackIds = <int>{};
    final matchedNewFileIndices = <int>{};
    final uncertainMoves = <MoveMatchCandidate>[];
    int autoRelinkedCount = 0;

    // 1. Confident unique moved-file matching
    for (int i = 0; i < unmatchedFiles.length; i++) {
      final file = unmatchedFiles[i];
      final exactCandidates = unseenTracks.where((t) {
        if (autoRelinkedTrackIds.contains(t.id)) return false;
        return _isConfidentMoveMatch(t, file);
      }).toList();

      if (exactCandidates.length == 1) {
        final target = exactCandidates.first;
        // Confirm no other unmatched file also confidently matches the same target.
        final reverseCount = unmatchedFiles
            .where((f) => _isConfidentMoveMatch(target, f))
            .length;
        if (reverseCount == 1) {
          autoRelinkedTrackIds.add(target.id);
          matchedNewFileIndices.add(i);
          autoRelinkedCount++;
          await _relinkRow(target.id, file);
        }
      }
    }

    // 2. Uncertain moved-file candidates (ask user) vs genuinely new files
    int addedCount = 0;
    final uncertainFileIndices = <int>{};
    for (int i = 0; i < unmatchedFiles.length; i++) {
      if (matchedNewFileIndices.contains(i)) continue;
      final file = unmatchedFiles[i];
      final fuzzy = unseenTracks.where((t) {
        if (autoRelinkedTrackIds.contains(t.id)) return false;
        return _isUncertainMoveMatch(t, file);
      }).toList();

      if (fuzzy.isNotEmpty) {
        uncertainFileIndices.add(i);
        final candidate = fuzzy.first;
        uncertainMoves.add(
          MoveMatchCandidate(
            missingTrack: candidate,
            candidateFile: file,
            reason: _describeMatchReason(candidate, file),
          ),
        );
      }
    }

    // 3. Insert genuinely new files
    await db.transaction(() async {
      for (int i = 0; i < unmatchedFiles.length; i++) {
        if (matchedNewFileIndices.contains(i) ||
            uncertainFileIndices.contains(i)) {
          continue;
        }
        await _insertScannedFile(unmatchedFiles[i]);
        addedCount++;
      }
    });

    // 4. Mark remaining unseen tracks as missing (NEVER delete user data!)
    int markedMissingCount = 0;
    final uncertainMissingIds = {
      for (final m in uncertainMoves) m.missingTrack.id,
    };
    await db.transaction(() async {
      for (final t in unseenTracks) {
        if (autoRelinkedTrackIds.contains(t.id)) continue;
        if (!t.isMissing) {
          markedMissingCount++;
        }
        if (!t.isMissing || uncertainMissingIds.contains(t.id)) {
          await (db.update(db.tracks)..where((row) => row.id.equals(t.id)))
              .write(const TracksCompanion(isMissing: Value(true)));
        }
      }
    });

    return RescanReport(
      addedCount: addedCount,
      updatedCount: updatedCount,
      autoRelinkedCount: autoRelinkedCount,
      markedMissingCount: markedMissingCount,
      uncertainMoves: uncertainMoves,
      cancelled: false,
    );
  }

  /// Resolves an uncertain move candidate chosen by the user.
  Future<void> resolveMoveCandidate(
    MoveMatchCandidate candidate, {
    required bool linkToExisting,
  }) async {
    if (linkToExisting) {
      await _relinkRow(candidate.missingTrack.id, candidate.candidateFile);
    } else {
      await _insertScannedFile(candidate.candidateFile);
    }
  }

  Future<void> relinkTrackManually(int trackId, ScannedAudioFile file) async {
    await _relinkRow(trackId, file);
  }

  Future<void> markUnsupported(int trackId, {required bool unsupported}) async {
    await (db.update(db.tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(isUnsupported: Value(unsupported)),
    );
  }

  Future<void> removeTrack(int trackId) async {
    await (db.delete(db.tracks)..where((t) => t.id.equals(trackId))).go();
  }

  Future<void> saveTrackOverrides({
    required int trackId,
    String? title,
    String? artist,
    String? album,
    String? artworkPath,
    String? lyrics,
    bool updateArtwork = false,
    bool updateLyrics = false,
    bool updateMetadata = false,
  }) async {
    final existing = await (db.select(db.trackOverrides)
          ..where((t) => t.trackId.equals(trackId)))
        .getSingleOrNull();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.trackOverrides).insertOnConflictUpdate(
          TrackOverridesCompanion(
            trackId: Value(trackId),
            title: Value(updateMetadata ? _emptyToNull(title) : existing?.title),
            artist:
                Value(updateMetadata ? _emptyToNull(artist) : existing?.artist),
            album:
                Value(updateMetadata ? _emptyToNull(album) : existing?.album),
            artworkPath: Value(
              updateArtwork ? _emptyToNull(artworkPath) : existing?.artworkPath,
            ),
            lyrics:
                // An empty string means "cleared by the user" and hides embedded lyrics.
                Value(updateLyrics ? lyrics?.trim() : existing?.lyrics),
            updatedAtMs: Value(now),
          ),
        );
  }

  Future<void> clearTrackOverrides(int trackId) async {
    await (db.delete(db.trackOverrides)..where((t) => t.trackId.equals(trackId)))
        .go();
  }

  Future<void> syncTrackBaseTagsAfterFileWrite({
    required int trackId,
    required String title,
    required String artist,
    required String album,
    String? lyrics,
    String? artworkPath,
    required int sizeBytes,
    required int modifiedMs,
  }) async {
    await (db.update(db.tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(
        title: Value(title),
        artist: Value(artist),
        album: Value(album),
        embeddedLyrics: Value(lyrics),
        artworkPath: artworkPath != null ? Value(artworkPath) : const Value.absent(),
        sizeBytes: Value(sizeBytes),
        modifiedMs: Value(modifiedMs),
      ),
    );
  }

  Future<String?> getNote({
    required String kind,
    required String entityKey,
  }) async {
    final key = entityKey.trim().toLowerCase();
    final row = await (db.select(db.notes)
          ..where((t) => t.kind.equals(kind) & t.entityKey.equals(key)))
        .getSingleOrNull();
    return row?.body;
  }

  Future<void> saveNote({
    required String kind,
    required String entityKey,
    required String body,
  }) async {
    final key = entityKey.trim().toLowerCase();
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      await (db.delete(db.notes)
            ..where((t) => t.kind.equals(kind) & t.entityKey.equals(key)))
          .go();
      return;
    }
    await db.into(db.notes).insertOnConflictUpdate(
          NotesCompanion.insert(
            kind: kind,
            entityKey: key,
            body: trimmed,
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> _relinkRow(int trackId, ScannedAudioFile file) async {
    await (db.update(db.tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(
        sourceUri: Value(file.sourceUri),
        filePath: Value(file.filePath),
        sizeBytes: Value(file.sizeBytes),
        modifiedMs: Value(file.modifiedMs),
        isMissing: const Value(false),
        isUnsupported: const Value(false),
        artworkPath:
            file.artworkPath != null ? Value(file.artworkPath) : const Value.absent(),
        format: file.format != null ? Value(file.format) : const Value.absent(),
      ),
    );
  }

  Future<int> _insertScannedFile(ScannedAudioFile file) {
    return db.into(db.tracks).insert(
          TracksCompanion.insert(
            sourceUri: file.sourceUri,
            filePath: Value(file.filePath),
            sizeBytes: Value(file.sizeBytes),
            modifiedMs: Value(file.modifiedMs),
            title: Value(file.title),
            artist: Value(file.artist),
            album: Value(file.album),
            durationMs: Value(file.durationMs),
            dateAddedMs: file.dateAddedMs,
            year: Value(file.year),
            trackNumber: Value(file.trackNumber),
            genre: Value(file.genre),
            embeddedLyrics: Value(file.embeddedLyrics),
            artworkPath: Value(file.artworkPath),
            format: Value(file.format),
            isMissing: const Value(false),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  static bool _isConfidentMoveMatch(TrackEntry missing, ScannedAudioFile file) {
    if (missing.sizeBytes <= 0 || file.sizeBytes <= 0) return false;
    if (missing.sizeBytes != file.sizeBytes) return false;
    if (missing.durationMs <= 0 || file.durationMs <= 0) return false;
    if ((missing.durationMs - file.durationMs).abs() > 1000) return false;
    final mt = _normTag(missing.title);
    final ft = _normTag(file.title);
    if (mt.isEmpty || mt != ft) return false;
    if (_normTag(missing.artist) != _normTag(file.artist)) return false;
    if (_normTag(missing.album) != _normTag(file.album)) return false;
    return true;
  }

  static bool _isUncertainMoveMatch(TrackEntry missing, ScannedAudioFile file) {
    final sameSize = missing.sizeBytes > 0 && missing.sizeBytes == file.sizeBytes;
    final closeDuration = missing.durationMs > 0 &&
        file.durationMs > 0 &&
        (missing.durationMs - file.durationMs).abs() <= 1500;
    final sameTitleArtist = _normTag(missing.title).isNotEmpty &&
        _normTag(missing.title) == _normTag(file.title) &&
        _normTag(missing.artist) == _normTag(file.artist);

    return (sameSize && closeDuration) || (sameTitleArtist && closeDuration);
  }

  static String _describeMatchReason(TrackEntry missing, ScannedAudioFile file) {
    final parts = <String>[];
    if (missing.sizeBytes > 0 && missing.sizeBytes == file.sizeBytes) {
      parts.add('same file size');
    }
    if (missing.durationMs > 0 &&
        file.durationMs > 0 &&
        (missing.durationMs - file.durationMs).abs() <= 1500) {
      parts.add('matching duration');
    }
    if (_normTag(missing.title) == _normTag(file.title)) {
      parts.add('same title');
    }
    if (_normTag(missing.artist) == _normTag(file.artist) &&
        _normTag(missing.artist).isNotEmpty) {
      parts.add('same artist');
    }
    return parts.isEmpty ? 'similar metadata' : parts.join(', ');
  }

  static TrackEntry _toEntry(Track row, TrackOverride? ov, bool isLiked) {
    return TrackEntry(
      id: row.id,
      sourceUri: row.sourceUri,
      filePath: row.filePath,
      sizeBytes: row.sizeBytes,
      modifiedMs: row.modifiedMs,
      title: row.title,
      artist: row.artist,
      album: row.album,
      durationMs: row.durationMs,
      dateAddedMs: row.dateAddedMs,
      year: row.year,
      trackNumber: row.trackNumber,
      genre: row.genre,
      embeddedLyrics: row.embeddedLyrics,
      artworkPath: row.artworkPath,
      format: row.format,
      isMissing: row.isMissing,
      isUnsupported: row.isUnsupported,
      overrideTitle: ov?.title,
      overrideArtist: ov?.artist,
      overrideAlbum: ov?.album,
      overrideArtworkPath: ov?.artworkPath,
      overrideLyrics: ov?.lyrics,
      isLiked: isLiked,
    );
  }

  static String _normTag(String s) => s.trim().toLowerCase();

  static String _normalizeUriKey(String uri) =>
      uri.replaceAll('\\', '/').trim().toLowerCase();

  static String _normalizePathKey(String path) =>
      path.replaceAll('\\', '/').trim().toLowerCase();

  static String? _emptyToNull(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
