import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../utils/formatters.dart';
import 'artwork_card.dart';
import 'dialogs.dart';

/// Queue view with drag reordering AND visible move up/down/remove buttons
/// plus Save-as-playlist, Clear queue, and Undo on removal.
class QueuePanel extends StatelessWidget {
  const QueuePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    final queue = playback.queue;
    final currentIdx = playback.currentIndex;
    final scheme = Theme.of(context).colorScheme;

    if (queue.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.queue_music_rounded,
                  size: 48, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                'Your queue is empty',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Tap any song to start listening or swipe left to add it here.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Queue (${queue.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Save queue as playlist',
                icon: const Icon(Icons.playlist_add_rounded, size: 20),
                onPressed: () async {
                  final playlistCtrl = context.read<PlaylistController>();
                  final messenger = ScaffoldMessenger.of(context);
                  final name = await showPlaylistNameDialog(
                    context,
                    title: 'Save queue as playlist',
                    confirmLabel: 'Save',
                  );
                  if (name == null) return;
                  final id = await playlistCtrl.createPlaylist(name);
                  final ids = [for (final t in queue) if (t.id > 0) t.id];
                  await playlistCtrl.addTracksToPlaylist(id, ids);
                  messenger.showSnackBar(
                    SnackBar(content: Text('Saved ${ids.length} songs to "$name".')),
                  );
                },
              ),
              IconButton(
                tooltip: 'Clear queue',
                icon: const Icon(Icons.clear_all_rounded, size: 20),
                onPressed: () async {
                  await playback.clearQueue();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Queue cleared.')),
                  );
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: queue.length,
            onReorderItem: playback.reorderQueue,
            itemBuilder: (context, index) {
              final track = queue[index];
              final isCurrent = index == currentIdx;
              return Semantics(
                key: ValueKey('queue-${track.id}-$index'),
                label:
                    '${track.displayTitle} by ${track.displayArtist}, queue item ${index + 1} of ${queue.length}'
                    '${isCurrent ? ", currently playing" : ""}',
                child: Material(
                  color: isCurrent
                      ? scheme.primaryContainer.withValues(alpha: 0.45)
                      : Colors.transparent,
                  child: ListTile(
                    dense: true,
                    onTap: () => playback.skipToQueueIndex(index),
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: scheme.onSurfaceVariant,
                              semanticLabel:
                                  'Drag to reorder ${track.displayTitle}',
                            ),
                          ),
                        ),
                        ArtworkCard(
                          imagePath: track.effectiveArtworkPath,
                          seedText: track.displayAlbum,
                          size: 38,
                          borderRadius: 8,
                          dimmed: track.isMissing || track.isUnsupported,
                        ),
                      ],
                    ),
                    title: Text(
                      track.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w500,
                        color: isCurrent ? scheme.primary : null,
                      ),
                    ),
                    subtitle: Text(
                      '${track.displayArtist} · ${formatDuration(track.duration)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Move up',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: index > 0
                              ? () => playback.reorderQueue(index, index - 1)
                              : null,
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                        IconButton(
                          tooltip: 'Move down',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: index < queue.length - 1
                              ? () => playback.reorderQueue(index, index + 1)
                              : null,
                          icon: const Icon(Icons.arrow_downward_rounded),
                        ),
                        IconButton(
                          tooltip: 'Remove from queue',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: () async {
                            final removed = track;
                            final messenger = ScaffoldMessenger.of(context);
                            await playback.removeFromQueue(index);
                            messenger.clearSnackBars();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Removed "${removed.displayTitle}" from queue',
                                ),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  onPressed: () =>
                                      playback.insertIntoQueueAt(index, removed),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
