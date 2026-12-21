import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';
import '../widgets/artwork_card.dart';
import '../widgets/dialogs.dart';
import '../widgets/track_row.dart';

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
    required this.onBack,
    required this.onOpenDetails,
    required this.onQueueWithUndo,
  });

  final String playlistId;
  final VoidCallback onBack;
  final void Function(TrackEntry track) onOpenDetails;
  final void Function(TrackEntry track) onQueueWithUndo;

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        context.read<PlaylistController>().loadTracks(widget.playlistId);
      }
    });
  }

  @override
  void didUpdateWidget(covariant PlaylistDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistId != widget.playlistId) {
      context.read<PlaylistController>().loadTracks(widget.playlistId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PlaylistController>();
    final playback = context.watch<PlaybackController>();
    final library = context.read<LibraryController>();
    final playlist = ctrl.findById(widget.playlistId);
    final scheme = Theme.of(context).colorScheme;

    if (playlist == null) {
      return Center(
        child: TextButton(
          onPressed: widget.onBack,
          child: const Text('Playlist not found — go back'),
        ),
      );
    }

    final tracks = ctrl.tracksFor(widget.playlistId);
    final sort = ctrl.viewSortFor(widget.playlistId);
    final canDrag = !playlist.isSystem && sort == PlaylistSortOption.manual;
    final unsavedSort = ctrl.isSortUnsaved(widget.playlistId);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 16, 10),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back to playlists',
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: playlist.isSystem
                    ? null
                    : () => ctrl.pickPlaylistImage(playlist.id),
                child: ArtworkCard(
                  imagePath: playlist.imagePath,
                  seedText: playlist.name,
                  size: 64,
                  borderRadius: 14,
                  isLikedCollection: playlist.isSystem,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      playlist.isSystem
                          ? '${tracks.length} songs · Built-in (cannot rename or delete)'
                          : '${tracks.length} songs',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (tracks.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => playback.playFromList(tracks, 0),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PopupMenuButton<PlaylistSortOption>(
                tooltip: 'Sort playlist view',
                onSelected: (opt) => ctrl.setViewSort(playlist.id, opt),
                itemBuilder: (_) => [
                  for (final opt in PlaylistSortOption.values)
                    PopupMenuItem(
                      value: opt,
                      child: Row(
                        children: [
                          Icon(
                            opt == sort
                                ? Icons.check_rounded
                                : Icons.sort_rounded,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(opt.label),
                        ],
                      ),
                    ),
                ],
                child: Chip(
                  avatar: const Icon(Icons.sort_rounded, size: 16),
                  label: Text('View: ${sort.label}'),
                ),
              ),
              if (!playlist.isSystem)
                OutlinedButton.icon(
                  onPressed: () async {
                    final ids = await showPickSongsForPlaylistDialog(
                      context,
                      playlistName: playlist.name,
                    );
                    if (ids != null && ids.isNotEmpty) {
                      await ctrl.addTracksToPlaylist(playlist.id, ids);
                    }
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add songs'),
                ),
              if (!playlist.isSystem)
                OutlinedButton.icon(
                  onPressed: () async {
                    final name = await showPlaylistNameDialog(
                      context,
                      title: 'Rename playlist',
                      initialValue: playlist.name,
                    );
                    if (name != null) await ctrl.renamePlaylist(playlist.id, name);
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Rename'),
                ),
              if (!playlist.isSystem)
                OutlinedButton.icon(
                  onPressed: () => ctrl.pickPlaylistImage(playlist.id),
                  icon: const Icon(Icons.image_outlined, size: 16),
                  label: const Text('Cover image'),
                ),
            ],
          ),
        ),
        if (unsavedSort)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Sorting changes the current view only. Dragging is available in Manual order.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => ctrl.saveDisplayedOrder(playlist.id),
                  child: const Text('Save this order'),
                ),
              ],
            ),
          ),
        Expanded(
          child: tracks.isEmpty
              ? Center(
                  child: Text(
                    playlist.isSystem
                        ? 'Like any song to see it collected here.'
                        : 'Add songs to this playlist from the song menu.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : canDrag
                  ? ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
                      itemCount: tracks.length,
                      onReorderItem: (o, n) => ctrl.reorderManual(playlist.id, o, n),
                      itemBuilder: (context, index) {
                        final t = tracks[index];
                        return Container(
                          key: ValueKey('pl-${t.playlistItemId ?? t.id}'),
                          child: TrackRow(
                            track: t,
                            enableSwipe: false,
                            isCurrent: playback.currentTrack?.id == t.id,
                            isPlaying: playback.isPlaying,
                            onTap: () => playback.playFromList(tracks, index),
                            onQueueEnd: () => widget.onQueueWithUndo(t),
                            onPlayNext: () => playback.playNext(t),
                            onToggleLike: () => ctrl.toggleLike(t.id),
                            onAddToPlaylist: () =>
                                showAddToPlaylistDialog(context, t),
                            onOpenDetails: () => widget.onOpenDetails(t),
                            onRemoveFromPlaylist: () =>
                                ctrl.removeItem(playlist.id, t),
                            onLocateMissing: () => library.locateMissingTrack(t),
                            onRemoveMissing: () => library.removeMissingTrack(t),
                            trailingHandle: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Move up',
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  onPressed: index > 0
                                      ? () => ctrl.reorderManual(
                                            playlist.id,
                                            index,
                                            index - 1,
                                          )
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Move down',
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  onPressed: index < tracks.length - 1
                                      ? () => ctrl.reorderManual(
                                            playlist.id,
                                            index,
                                            index + 1,
                                          )
                                      : null,
                                  icon: const Icon(Icons.arrow_downward_rounded),
                                ),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: Icon(
                                      Icons.drag_indicator_rounded,
                                      semanticLabel:
                                          'Drag to reorder ${t.displayTitle}',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
                      itemCount: tracks.length,
                      itemBuilder: (context, index) {
                        final t = tracks[index];
                        return TrackRow(
                          track: t,
                          isCurrent: playback.currentTrack?.id == t.id,
                          isPlaying: playback.isPlaying,
                          onTap: () => playback.playFromList(tracks, index),
                          onQueueEnd: () => widget.onQueueWithUndo(t),
                          onPlayNext: () => playback.playNext(t),
                          onToggleLike: () => ctrl.toggleLike(t.id),
                          onAddToPlaylist: () =>
                              showAddToPlaylistDialog(context, t),
                          onOpenDetails: () => widget.onOpenDetails(t),
                          onRemoveFromPlaylist: () =>
                              ctrl.removeItem(playlist.id, t),
                          onLocateMissing: () => library.locateMissingTrack(t),
                          onRemoveMissing: () => library.removeMissingTrack(t),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
