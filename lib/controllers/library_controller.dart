import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/library_repository.dart';
import '../models/domain.dart';
import '../services/artwork_cache.dart';
import '../services/folder_picker.dart';
import '../services/library_scanner.dart';
import '../services/tag_service.dart';
import '../ui/utils/formatters.dart';

class LibraryController extends ChangeNotifier {
  LibraryController({
    required this._db,
    required LibraryRepository repository,
    required this._scanner,
    required this._picker,
    required this._tagService,
    required this._artworkCache,
    required this._onTracksUpdated,
  }) : _repo = repository;

  final AppDatabase _db;
  final LibraryRepository _repo;
  final LibraryScannerService _scanner;
  final FolderPickerService _picker;
  final TagService _tagService;
  final ArtworkCache _artworkCache;
  final void Function(List<TrackEntry> tracks) _onTracksUpdated;

  List<TrackEntry> _tracks = const [];
  List<String> _folders = const [];
  List<String> _androidAvailableFolders = const [];
  List<MoveMatchCandidate> _pendingMoves = const [];
  AppPermissionStatus _permissionStatus = AppPermissionStatus.unknown;
  TrackSortOption _sortOption = TrackSortOption.titleAsc;
  ScanProgress _scanProgress = const ScanProgress.idle();
  String _searchQuery = '';
  bool _firstRunComplete = false;
  bool _initialized = false;
  String? _lastScanSummary;

  List<TrackEntry> get allTracks => _tracks;
  List<String> get folders => List.unmodifiable(_folders);
  List<String> get androidAvailableFolders =>
      List.unmodifiable(_androidAvailableFolders);
  List<MoveMatchCandidate> get pendingMoves => List.unmodifiable(_pendingMoves);
  AppPermissionStatus get permissionStatus => _permissionStatus;
  TrackSortOption get sortOption => _sortOption;
  ScanProgress get scanProgress => _scanProgress;
  String get searchQuery => _searchQuery;
  bool get firstRunComplete => _firstRunComplete;
  bool get initialized => _initialized;
  String? get lastScanSummary => _lastScanSummary;

  List<TrackEntry> get sortedTracks => sortTracks(_tracks, _sortOption);

  List<TrackEntry> get filteredTracks {
    final base = sortedTracks;
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base.where((t) {
      return t.displayTitle.toLowerCase().contains(q) ||
          t.displayArtist.toLowerCase().contains(q) ||
          t.displayAlbum.toLowerCase().contains(q);
    }).toList();
  }

  /// Songs of one album in track order, then by title.
  List<TrackEntry> tracksForAlbum(String album) {
    final list = sortTracks(
      _tracks.where((t) => t.displayAlbum == album).toList(),
      TrackSortOption.titleAsc,
    );
    mergeSort(
      list,
      compare: (a, b) =>
          (a.trackNumber ?? 9999).compareTo(b.trackNumber ?? 9999),
    );
    return list;
  }

  List<AlbumSummary> get albums {
    final map = <String, List<TrackEntry>>{};
    for (final t in _tracks) {
      map.putIfAbsent(t.displayAlbum, () => []).add(t);
    }
    return map.entries.map((e) {
      final first = e.value.first;
      final totalMs = e.value.fold<int>(0, (s, t) => s + t.durationMs);
      final art = e.value
          .map((t) => t.effectiveArtworkPath)
          .firstWhere((a) => a != null && a.isNotEmpty, orElse: () => null);
      return AlbumSummary(
        name: e.key,
        artist: first.displayArtist,
        trackCount: e.value.length,
        totalDurationMs: totalMs,
        artworkPath: art,
      );
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  List<ArtistSummary> get artists {
    final map = <String, List<TrackEntry>>{};
    for (final t in _tracks) {
      map.putIfAbsent(t.displayArtist, () => []).add(t);
    }
    return map.entries.map((e) {
      final albumSet = {for (final t in e.value) t.displayAlbum};
      final art = e.value
          .map((t) => t.effectiveArtworkPath)
          .firstWhere((a) => a != null && a.isNotEmpty, orElse: () => null);
      return ArtistSummary(
        name: e.key,
        trackCount: e.value.length,
        albumCount: albumSet.length,
        artworkPath: art,
      );
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> initialize() async {
    final foldersJson = await _db.getStateValue('music_folders');
    if (foldersJson != null && foldersJson.isNotEmpty) {
      try {
        _folders = (jsonDecode(foldersJson) as List<dynamic>).cast<String>();
      } catch (_) {
        _folders = const [];
      }
    }
    final sortName = await _db.getStateValue('library_sort');
    _sortOption = TrackSortOption.values.firstWhere(
      (s) => s.name == sortName,
      orElse: () => TrackSortOption.titleAsc,
    );
    _firstRunComplete =
        (await _db.getStateValue('first_run_complete')) == 'true';
    _permissionStatus = await _scanner.checkPermission();
    if (Platform.isAndroid && _permissionStatus == AppPermissionStatus.granted) {
      _androidAvailableFolders = await _scanner.listAndroidFolders();
    }
    await reloadTracks();
    _initialized = true;
    notifyListeners();
  }

  Future<void> reloadTracks() async {
    _tracks = await _repo.loadAllTracks();
    _onTracksUpdated(_tracks);
    notifyListeners();
  }

  Future<void> setSortOption(TrackSortOption sort) async {
    _sortOption = sort;
    await _db.setStateValue('library_sort', sort.name);
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<AppPermissionStatus> requestPermission() async {
    final before = _permissionStatus;
    _permissionStatus = await _scanner.requestPermission();
    if (before == AppPermissionStatus.permanentlyDenied &&
        _permissionStatus == AppPermissionStatus.permanentlyDenied) {
      // Android shows no dialog any more; only the settings screen can help.
      await _scanner.openAppSettings();
    }
    if (Platform.isAndroid && _permissionStatus == AppPermissionStatus.granted) {
      _androidAvailableFolders = await _scanner.listAndroidFolders();
    }
    notifyListeners();
    return _permissionStatus;
  }

  /// Picks up a permission change made in Android settings while in background.
  Future<void> refreshPermission() async {
    if (!Platform.isAndroid) return;
    final granted =
        await _scanner.checkPermission() == AppPermissionStatus.granted;
    if (granted == (_permissionStatus == AppPermissionStatus.granted)) return;
    _permissionStatus =
        granted ? AppPermissionStatus.granted : AppPermissionStatus.denied;
    if (granted) {
      _androidAvailableFolders = await _scanner.listAndroidFolders();
    }
    notifyListeners();
  }

  Future<void> completeFirstRun() async {
    _firstRunComplete = true;
    await _db.setStateValue('first_run_complete', 'true');
    notifyListeners();
  }

  Future<bool> addFolderViaPicker() async {
    if (Platform.isAndroid) {
      final status = await requestPermission();
      if (status != AppPermissionStatus.granted) return false;
      _androidAvailableFolders = await _scanner.listAndroidFolders();
      notifyListeners();
      return true;
    }
    final picked = await _picker.pickMusicFolder();
    if (picked == null) return false;
    if (!_folders.contains(picked)) {
      _folders = [..._folders, picked];
      await _persistFolders();
      notifyListeners();
    }
    return true;
  }

  Future<void> toggleAndroidFolderFilter(String folder) async {
    if (_folders.contains(folder)) {
      _folders = _folders.where((f) => f != folder).toList();
    } else {
      _folders = [..._folders, folder];
    }
    await _persistFolders();
    notifyListeners();
  }

  Future<void> removeFolder(String folder) async {
    _folders = _folders.where((f) => f != folder).toList();
    await _persistFolders();
    notifyListeners();
  }

  Future<void> clearFolderFilters() async {
    _folders = const [];
    await _persistFolders();
    notifyListeners();
  }

  Future<RescanReport?> startScan() async {
    if (_scanProgress.isScanning) return null;

    if (Platform.isAndroid && _permissionStatus != AppPermissionStatus.granted) {
      _permissionStatus = await _scanner.requestPermission();
      if (_permissionStatus != AppPermissionStatus.granted) {
        notifyListeners();
        return null;
      }
      _androidAvailableFolders = await _scanner.listAndroidFolders();
    }

    _scanProgress = const ScanProgress(
      isScanning: true,
      foundCount: 0,
      processedCount: 0,
      currentLabel: 'Starting scan...',
    );
    _lastScanSummary = null;
    notifyListeners();

    try {
      final scanResult = await _scanner.scan(
        folders: _folders,
        onProgress: (p) {
          _scanProgress = p;
          notifyListeners();
        },
      );
      final report = await _repo.applyRescan(
        scanResult.files,
        cancelled: scanResult.cancelled,
      );
      _pendingMoves = report.uncertainMoves;
      if (report.cancelled) {
        _lastScanSummary = 'Scan cancelled. ${report.updatedCount} tracks checked.';
      } else {
        final parts = <String>[
          '${report.addedCount} added',
          '${report.updatedCount} updated',
          if (report.autoRelinkedCount > 0) '${report.autoRelinkedCount} relinked',
          if (report.markedMissingCount > 0) '${report.markedMissingCount} missing',
          if (report.uncertainMoves.isNotEmpty)
            '${report.uncertainMoves.length} need confirmation',
        ];
        _lastScanSummary = parts.join(' • ');
      }
      await reloadTracks();
      if (!_firstRunComplete && !report.cancelled) {
        await completeFirstRun();
      }
      return report;
    } catch (e) {
      _lastScanSummary = 'Scan failed: $e';
      return null;
    } finally {
      _scanProgress = const ScanProgress.idle();
      notifyListeners();
    }
  }

  void cancelScan() {
    if (_scanProgress.isScanning) {
      _scanner.requestCancel();
    }
  }

  Future<void> resolveMoveCandidate(
    MoveMatchCandidate candidate, {
    required bool linkToExisting,
  }) async {
    await _repo.resolveMoveCandidate(candidate, linkToExisting: linkToExisting);
    _pendingMoves = _pendingMoves
        .where((m) => m.candidateFile.sourceUri != candidate.candidateFile.sourceUri)
        .toList();
    await reloadTracks();
  }

  Future<bool> locateMissingTrack(TrackEntry track) async {
    final picked = await _picker.pickAudioFile();
    if (picked == null) return false;
    final inspected = await _scanner.inspectSingleFile(picked);
    await _repo.relinkTrackManually(track.id, inspected);
    await reloadTracks();
    return true;
  }

  Future<void> removeMissingTrack(TrackEntry track) async {
    await _repo.removeTrack(track.id);
    await reloadTracks();
  }

  Future<void> markUnsupported(int trackId) async {
    await _repo.markUnsupported(trackId, unsupported: true);
    await reloadTracks();
  }

  Future<String?> pickArtworkImage() async {
    final picked = await _picker.pickImageFile();
    if (picked == null) return null;
    return _artworkCache.copyFile(picked);
  }

  Future<void> saveMetadataAppOnly({
    required int trackId,
    required String title,
    required String artist,
    required String album,
    String? artworkPath,
    bool updateArtwork = false,
  }) async {
    final base = _tracks.firstWhereOrNull((t) => t.id == trackId);
    // Text equal to the file tag is not an edit; later tag changes must show.
    String? edited(String value, String? tag) =>
        value.trim() == tag?.trim() ? null : value;
    await _repo.saveTrackOverrides(
      trackId: trackId,
      title: edited(title, base?.title),
      artist: edited(artist, base?.artist),
      album: edited(album, base?.album),
      artworkPath: artworkPath,
      updateMetadata: true,
      updateArtwork: updateArtwork,
    );
    await reloadTracks();
  }

  Future<void> saveLyricsAppOnly({
    required int trackId,
    required String lyrics,
  }) async {
    await _repo.saveTrackOverrides(
      trackId: trackId,
      lyrics: lyrics,
      updateLyrics: true,
    );
    await reloadTracks();
  }

  Future<void> resetTrackOverrides(int trackId) async {
    await _repo.clearTrackOverrides(trackId);
    await reloadTracks();
  }

  /// Lazily checks the audio file for embedded lyrics (useful on Android MediaStore tracks).
  Future<String?> probeEmbeddedLyrics(TrackEntry track) async {
    if (!_tagService.isSupported || track.isMissing) return null;
    final meta = await _tagService.readFile(track.localPathOrUri, readCover: false);
    if (meta == null || !meta.success) return null;
    final found = meta.lyrics.trim();
    if (found.isEmpty) return null;
    if (track.overrideLyrics != null) {
      await _repo.saveTrackOverrides(trackId: track.id, updateLyrics: true);
    }
    await _repo.syncTrackBaseTagsAfterFileWrite(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      lyrics: found,
      artworkPath: track.artworkPath,
      sizeBytes: track.sizeBytes,
      modifiedMs: track.modifiedMs,
    );
    await reloadTracks();
    return found;
  }

  /// Writes confirmed tags into the audio file itself and updates the base DB row on success.
  Future<TagWriteResult> writeTrackTagsToFile(TrackEntry track) async {
    // Never the display values: those contain placeholders like "Unknown artist".
    final title = track.editableTitle;
    final artist = track.editableArtist;
    final album = track.editableAlbum;
    final lyrics = track.overrideLyrics ?? track.embeddedLyrics;
    final res = await _tagService.writeTags(
      pathOrUri: track.localPathOrUri,
      title: title,
      artist: artist,
      album: album,
      lyrics: lyrics,
      newArtworkPath: track.overrideArtworkPath,
    );
    if (res.success) {
      int size = track.sizeBytes;
      int mod = track.modifiedMs;
      final fp = track.filePath;
      if (fp != null && fp.isNotEmpty) {
        try {
          final st = await File(fp).stat();
          size = st.size;
          mod = st.modified.millisecondsSinceEpoch;
        } catch (_) {}
      }
      await _repo.syncTrackBaseTagsAfterFileWrite(
        trackId: track.id,
        title: title,
        artist: artist,
        album: album,
        lyrics: lyrics,
        artworkPath: track.overrideArtworkPath,
        sizeBytes: size,
        modifiedMs: mod,
      );
      await reloadTracks();
    }
    return res;
  }

  Future<String?> getNote({required String kind, required String entityKey}) {
    return _repo.getNote(kind: kind, entityKey: entityKey);
  }

  Future<void> saveNote({
    required String kind,
    required String entityKey,
    required String body,
  }) {
    return _repo.saveNote(kind: kind, entityKey: entityKey, body: body);
  }

  Future<String> runPhaseZeroTagDiagnostic(String pathOrUri) {
    return _tagService.runReadDiagnostic(pathOrUri);
  }

  Future<String?> pickDiagnosticAudioFile() => _picker.pickAudioFile();

  Future<TagWriteResult> runPhaseZeroTagWriteTest({
    required String pathOrUri,
    required String title,
    required String artist,
    required String album,
  }) {
    return _tagService.writeTags(
      pathOrUri: pathOrUri,
      title: title,
      artist: artist,
      album: album,
    );
  }

  Future<void> _persistFolders() async {
    await _db.setStateValue('music_folders', jsonEncode(_folders));
  }
}
