import 'package:flutter/foundation.dart';

import '../data/playlist_repository.dart';
import '../models/domain.dart';
import '../services/artwork_cache.dart';
import '../services/folder_picker.dart';
import '../ui/utils/formatters.dart';

class PlaylistController extends ChangeNotifier {
  PlaylistController(
    this._repo,
    this._picker,
    this._artworkCache, {
    required this.onLikesChanged,
  });

  final PlaylistRepository _repo;
  final FolderPickerService _picker;
  final ArtworkCache _artworkCache;
  final Future<void> Function() onLikesChanged;

  List<PlaylistSummary> _playlists = const [];
  final Map<String, List<TrackEntry>> _playlistTracks = {};
  final Map<String, PlaylistSortOption> _viewSort = {};

  List<PlaylistSummary> get playlists => _playlists;

  Future<void> loadAll() async {
    _playlists = await _repo.loadPlaylists();
    notifyListeners();
  }

  /// Re-reads summaries and every opened playlist after the library changed.
  Future<void> refresh() async {
    for (final id in _playlistTracks.keys.toList()) {
      _playlistTracks[id] = await _repo.loadPlaylistTracks(id);
    }
    await loadAll();
  }

  PlaylistSummary? findById(String id) {
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  PlaylistSortOption viewSortFor(String playlistId) =>
      _viewSort[playlistId] ?? PlaylistSortOption.manual;

  List<TrackEntry> tracksFor(String playlistId) {
    final base = _playlistTracks[playlistId] ?? const [];
    return sortPlaylistTracks(base, viewSortFor(playlistId));
  }

  bool isSortUnsaved(String playlistId) =>
      playlistId != kLikedSongsPlaylistId &&
      viewSortFor(playlistId) != PlaylistSortOption.manual;

  Future<void> loadTracks(String playlistId) async {
    _playlistTracks[playlistId] = await _repo.loadPlaylistTracks(playlistId);
    notifyListeners();
  }

  void setViewSort(String playlistId, PlaylistSortOption sort) {
    _viewSort[playlistId] = sort;
    notifyListeners();
  }

  Future<void> saveDisplayedOrder(String playlistId) async {
    if (playlistId == kLikedSongsPlaylistId) return;
    final ordered = tracksFor(playlistId);
    await _repo.savePlaylistOrder(playlistId, ordered);
    _viewSort[playlistId] = PlaylistSortOption.manual;
    await loadTracks(playlistId);
  }

  Future<void> reorderManual(
    String playlistId,
    int oldIndex,
    int targetIndex,
  ) async {
    if (playlistId == kLikedSongsPlaylistId) return;
    if (viewSortFor(playlistId) != PlaylistSortOption.manual) return;
    final list = List<TrackEntry>.from(_playlistTracks[playlistId] ?? const []);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    final target = targetIndex.clamp(0, list.length - 1);
    if (oldIndex == target) return;
    final moved = list.removeAt(oldIndex);
    list.insert(target, moved);
    _playlistTracks[playlistId] = list;
    notifyListeners();
    await _repo.savePlaylistOrder(playlistId, list);
    await loadTracks(playlistId);
  }

  Future<String> createPlaylist(String name) async {
    final id = await _repo.createPlaylist(name);
    await loadAll();
    return id;
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    await _repo.renamePlaylist(playlistId, newName);
    await loadAll();
  }

  Future<void> pickPlaylistImage(String playlistId) async {
    final chosen = await _picker.pickImageFile();
    if (chosen == null) return;
    final cached = await _artworkCache.copyFile(chosen);
    await _repo.setPlaylistImage(playlistId, cached);
    await loadAll();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _repo.deletePlaylist(playlistId);
    _playlistTracks.remove(playlistId);
    _viewSort.remove(playlistId);
    await loadAll();
  }

  Future<void> addTrackToPlaylist(String playlistId, int trackId) async {
    await _repo.addTrackToPlaylist(playlistId, trackId);
    await loadAll();
    if (_playlistTracks.containsKey(playlistId)) {
      await loadTracks(playlistId);
    }
    if (playlistId == kLikedSongsPlaylistId) {
      await onLikesChanged();
    }
  }

  Future<void> addTracksToPlaylist(
    String playlistId,
    List<int> trackIds,
  ) async {
    if (trackIds.isEmpty) return;
    await _repo.addTracksToPlaylist(playlistId, trackIds);
    await loadAll();
    await loadTracks(playlistId);
    if (playlistId == kLikedSongsPlaylistId) {
      await onLikesChanged();
    }
  }

  Future<void> removeItem(String playlistId, TrackEntry entry) async {
    await _repo.removePlaylistItem(playlistId: playlistId, entry: entry);
    await loadAll();
    await loadTracks(playlistId);
    if (playlistId == kLikedSongsPlaylistId) {
      await onLikesChanged();
    }
  }

  Future<bool> toggleLike(int trackId) async {
    final liked = await _repo.toggleLike(trackId);
    await loadAll();
    if (_playlistTracks.containsKey(kLikedSongsPlaylistId)) {
      await loadTracks(kLikedSongsPlaylistId);
    }
    await onLikesChanged();
    return liked;
  }
}
