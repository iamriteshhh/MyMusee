import 'package:material_ui/material_ui.dart';

import '../../models/domain.dart';
import '../utils/formatters.dart';
import 'artwork_card.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onQueueEnd,
    required this.onPlayNext,
    required this.onToggleLike,
    required this.onAddToPlaylist,
    required this.onOpenDetails,
    this.onLocateMissing,
    this.onRemoveMissing,
    this.onRemoveFromPlaylist,
    this.showAlbumSubtitle = true,
    this.trailingHandle,
    this.enableSwipe = true,
  });

  final TrackEntry track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onQueueEnd;
  final VoidCallback onPlayNext;
  final VoidCallback onToggleLike;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onOpenDetails;
  final VoidCallback? onLocateMissing;
  final VoidCallback? onRemoveMissing;
  final VoidCallback? onRemoveFromPlaylist;
  final bool showAlbumSubtitle;
  final Widget? trailingHandle;
  final bool enableSwipe;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unavailable = track.isMissing || track.isUnsupported;

    final row = Semantics(
      label:
          '${track.displayTitle} by ${track.displayArtist}, ${formatDuration(track.duration)}'
          '${track.isMissing ? ", file missing" : ""}'
          '${track.isUnsupported ? ", unsupported format" : ""}'
          '${isCurrent ? ", currently playing" : ""}',
      button: true,
      child: GestureDetector(
        onSecondaryTapDown: (details) =>
            _showContextMenu(context, details.globalPosition),
        child: Material(
          color: isCurrent
              ? scheme.primaryContainer.withValues(alpha: 0.42)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: unavailable ? onOpenDetails : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  ArtworkCard(
                    imagePath: track.effectiveArtworkPath,
                    seedText: track.displayAlbum,
                    size: 46,
                    borderRadius: 10,
                    dimmed: unavailable,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Opacity(
                      opacity: unavailable ? 0.52 : 1.0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (isCurrent) ...[
                                Icon(
                                  isPlaying
                                      ? Icons.equalizer_rounded
                                      : Icons.pause_rounded,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Text(
                                  track.displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: isCurrent
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: isCurrent
                                        ? scheme.primary
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  showAlbumSubtitle
                                      ? '${track.displayArtist} · ${track.displayAlbum}'
                                      : track.displayArtist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: scheme.onSurfaceVariant),
                                ),
                              ),
                              if (track.isMissing) ...[
                                const SizedBox(width: 6),
                                _StatusBadge(
                                  label: 'Missing',
                                  color: scheme.error,
                                ),
                              ] else if (track.isUnsupported) ...[
                                const SizedBox(width: 6),
                                _StatusBadge(
                                  label: 'Unsupported',
                                  color: scheme.secondary,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (track.isLiked)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                    ),
                  Text(
                    formatDuration(track.duration),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  PopupMenuButton<_TrackMenuAction>(
                    tooltip: 'More options for ${track.displayTitle}',
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    onSelected: (action) => _handleAction(action),
                    itemBuilder: (context) => _menuItems(),
                  ),
                  ?trailingHandle,
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!enableSwipe || unavailable) return row;

    return Dismissible(
      key: ValueKey('swipe-${track.id}-${track.playlistItemId ?? "lib"}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onQueueEnd();
        return false; // Keep row in list; snackbar offers Undo.
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Add to queue',
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.queue_music_rounded, color: scheme.onPrimaryContainer),
          ],
        ),
      ),
      child: row,
    );
  }

  List<PopupMenuEntry<_TrackMenuAction>> _menuItems() {
    return [
      if (!track.isMissing && !track.isUnsupported) ...[
        const PopupMenuItem(
          value: _TrackMenuAction.playNow,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.play_arrow_rounded),
            title: Text('Play now'),
          ),
        ),
        const PopupMenuItem(
          value: _TrackMenuAction.playNext,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.playlist_play_rounded),
            title: Text('Play next'),
          ),
        ),
        const PopupMenuItem(
          value: _TrackMenuAction.queueEnd,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.queue_music_rounded),
            title: Text('Add to queue'),
          ),
        ),
        const PopupMenuDivider(),
      ],
      PopupMenuItem(
        value: _TrackMenuAction.like,
        child: ListTile(
          dense: true,
          leading: Icon(
            track.isLiked
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
          ),
          title: Text(track.isLiked ? 'Remove from Liked Songs' : 'Like song'),
        ),
      ),
      const PopupMenuItem(
        value: _TrackMenuAction.addToPlaylist,
        child: ListTile(
          dense: true,
          leading: Icon(Icons.playlist_add_rounded),
          title: Text('Add to playlist'),
        ),
      ),
      const PopupMenuItem(
        value: _TrackMenuAction.details,
        child: ListTile(
          dense: true,
          leading: Icon(Icons.info_outline_rounded),
          title: Text('Song details & lyrics'),
        ),
      ),
      if (onRemoveFromPlaylist != null)
        const PopupMenuItem(
          value: _TrackMenuAction.removeFromPlaylist,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.remove_circle_outline_rounded),
            title: Text('Remove from playlist'),
          ),
        ),
      if (track.isMissing && onLocateMissing != null)
        const PopupMenuItem(
          value: _TrackMenuAction.locate,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.folder_open_rounded),
            title: Text('Locate file'),
          ),
        ),
      if (track.isMissing && onRemoveMissing != null)
        const PopupMenuItem(
          value: _TrackMenuAction.removeMissing,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.delete_outline_rounded),
            title: Text('Remove from library'),
          ),
        ),
    ];
  }

  Future<void> _showContextMenu(BuildContext context, Offset globalPos) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final selected = await showMenu<_TrackMenuAction>(
      context: context,
      position: RelativeRect.fromRect(
        globalPos & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: _menuItems(),
    );
    if (selected != null) {
      _handleAction(selected);
    }
  }

  void _handleAction(_TrackMenuAction action) {
    switch (action) {
      case _TrackMenuAction.playNow:
        onTap();
      case _TrackMenuAction.playNext:
        onPlayNext();
      case _TrackMenuAction.queueEnd:
        onQueueEnd();
      case _TrackMenuAction.like:
        onToggleLike();
      case _TrackMenuAction.addToPlaylist:
        onAddToPlaylist();
      case _TrackMenuAction.details:
        onOpenDetails();
      case _TrackMenuAction.removeFromPlaylist:
        onRemoveFromPlaylist?.call();
      case _TrackMenuAction.locate:
        onLocateMissing?.call();
      case _TrackMenuAction.removeMissing:
        onRemoveMissing?.call();
    }
  }
}

enum _TrackMenuAction {
  playNow,
  playNext,
  queueEnd,
  like,
  addToPlaylist,
  details,
  removeFromPlaylist,
  locate,
  removeMissing,
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
