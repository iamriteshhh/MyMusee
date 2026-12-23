import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';
import '../utils/formatters.dart';
import '../widgets/artwork_card.dart';
import '../widgets/dialogs.dart';
import '../widgets/track_row.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.showPhoneShortcuts,
    required this.useDesktopTable,
    required this.onOpenLikedSongs,
    required this.onOpenSoundCapsule,
    required this.onOpenSettings,
    required this.onOpenDetails,
    required this.onQueueWithUndo,
  });

  final bool showPhoneShortcuts;
  final bool useDesktopTable;
  final VoidCallback onOpenLikedSongs;
  final VoidCallback onOpenSoundCapsule;
  final VoidCallback onOpenSettings;
  final void Function(TrackEntry track) onOpenDetails;
  final void Function(TrackEntry track) onQueueWithUndo;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryTab _tab = LibraryTab.songs;
  String? _selectedAlbum;
  String? _selectedArtist;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final playback = context.watch<PlaybackController>();
    final playlists = context.watch<PlaylistController>();
    final scheme = Theme.of(context).colorScheme;

    final likedSummary = playlists.findById(kLikedSongsPlaylistId);
    final tracks = library.sortedTracks;

    final content = Column(
      children: [
        _buildHeader(context, library, scheme),
        if (library.scanProgress.isScanning) _buildScanBanner(context, library, scheme),
        if (library.permissionStatus == AppPermissionStatus.denied ||
            library.permissionStatus == AppPermissionStatus.permanentlyDenied)
          _buildPermissionBanner(context, library, scheme),
        if (library.pendingMoves.isNotEmpty)
          _buildPendingMovesBanner(context, library, scheme),
        Expanded(
          child: tracks.isEmpty
              ? _buildEmptyState(context, library, scheme)
              : switch (_tab) {
                  LibraryTab.songs => _buildSongsBody(
                      context,
                      tracks,
                      library,
                      playback,
                      playlists,
                      likedSummary,
                    ),
                  LibraryTab.albums =>
                    _buildAlbumsBody(context, library, playback, playlists),
                  LibraryTab.artists =>
                    _buildArtistsBody(context, library, playback, playlists),
                },
        ),
      ],
    );

    return PopScope(
      canPop: _selectedAlbum == null && _selectedArtist == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          _selectedAlbum = null;
          _selectedArtist = null;
        });
      },
      child: content,
    );
  }

  Widget _buildHeader(
    BuildContext context,
    LibraryController library,
    ColorScheme scheme,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Library',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(width: 10),
              if (library.allTracks.isNotEmpty)
                Text(
                  '${library.allTracks.length} songs',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<LibraryTab>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: LibraryTab.songs, label: Text('Songs')),
                  ButtonSegment(value: LibraryTab.albums, label: Text('Albums')),
                  ButtonSegment(value: LibraryTab.artists, label: Text('Artists')),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() {
                  _tab = s.first;
                  _selectedAlbum = null;
                  _selectedArtist = null;
                }),
              ),
              PopupMenuButton<TrackSortOption>(
                tooltip: 'Sort songs',
                onSelected: library.setSortOption,
                itemBuilder: (_) => [
                  for (final opt in TrackSortOption.values)
                    PopupMenuItem(
                      value: opt,
                      child: Row(
                        children: [
                          Icon(
                            opt == library.sortOption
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
                  label: Text(library.sortOption.label),
                ),
              ),
              if (widget.showPhoneShortcuts)
                IconButton(
                  tooltip: 'Settings & folders',
                  onPressed: widget.onOpenSettings,
                  icon: const Icon(Icons.settings_outlined),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScanBanner(
    BuildContext context,
    LibraryController library,
    ColorScheme scheme,
  ) {
    final p = library.scanProgress;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              p.foundCount > 0
                  ? 'Scanning: ${p.processedCount} / ${p.foundCount} files (${p.currentLabel})'
                  : p.currentLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: library.cancelScan,
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionBanner(
    BuildContext context,
    LibraryController library,
    ColorScheme scheme,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              library.permissionStatus == AppPermissionStatus.permanentlyDenied
                  ? 'Music access was revoked. Re-enable permission in Android settings.'
                  : 'Music access is denied. Grant access to scan your local audio files.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(
            onPressed: () async {
              final s = await library.requestPermission();
              if (s == AppPermissionStatus.granted) {
                await library.startScan();
              }
            },
            child: Text(
              library.permissionStatus == AppPermissionStatus.permanentlyDenied
                  ? 'Open settings'
                  : 'Grant',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingMovesBanner(
    BuildContext context,
    LibraryController library,
    ColorScheme scheme,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.drive_file_move_outlined, color: scheme.onSecondaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${library.pendingMoves.length} moved file match(es) need your confirmation to keep likes and playlists.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(
            onPressed: () => showMoveMatchReviewDialog(context),
            child: const Text('Review'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    LibraryController library,
    ColorScheme scheme,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_outlined,
                size: 64, color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              'Your library is empty',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Choose a music folder or grant audio access so MyMuse can index your local songs offline.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: library.scanProgress.isScanning
                      ? null
                      : () async {
                          final ok = await library.addFolderViaPicker();
                          if (ok) {
                            await library.startScan();
                          }
                        },
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Choose music'),
                ),
                if (widget.showPhoneShortcuts)
                  OutlinedButton.icon(
                    onPressed: widget.onOpenSoundCapsule,
                    icon: const Icon(Icons.insights_rounded),
                    label: const Text('Sound Capsule'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSongsBody(
    BuildContext context,
    List<TrackEntry> tracks,
    LibraryController library,
    PlaybackController playback,
    PlaylistController playlists,
    PlaylistSummary? likedSummary,
  ) {
    return CustomScrollView(
      slivers: [
        if (widget.showPhoneShortcuts)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: _QuickTile(
                      title: 'Liked Songs',
                      subtitle: '${likedSummary?.trackCount ?? 0} songs',
                      icon: Icons.favorite_rounded,
                      onTap: widget.onOpenLikedSongs,
                      isCoral: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickTile(
                      title: 'Sound Capsule',
                      subtitle: 'Your local stats',
                      icon: Icons.insights_rounded,
                      onTap: widget.onOpenSoundCapsule,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (widget.useDesktopTable)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverToBoxAdapter(
              child: _DesktopSongTableHeader(scheme: Theme.of(context).colorScheme),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
          sliver: SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              final isCurrent = playback.currentTrack?.id == track.id;
              if (widget.useDesktopTable) {
                return _DesktopTableRow(
                  track: track,
                  isCurrent: isCurrent,
                  isPlaying: playback.isPlaying,
                  onTap: () => playback.playFromList(tracks, index),
                  onQueueEnd: () => widget.onQueueWithUndo(track),
                  onPlayNext: () => playback.playNext(track),
                  onToggleLike: () => playlists.toggleLike(track.id),
                  onAddToPlaylist: () => showAddToPlaylistDialog(context, track),
                  onOpenDetails: () => widget.onOpenDetails(track),
                  onLocateMissing: () => library.locateMissingTrack(track),
                  onRemoveMissing: () => library.removeMissingTrack(track),
                );
              }
              return TrackRow(
                track: track,
                isCurrent: isCurrent,
                isPlaying: playback.isPlaying,
                onTap: () => playback.playFromList(tracks, index),
                onQueueEnd: () => widget.onQueueWithUndo(track),
                onPlayNext: () => playback.playNext(track),
                onToggleLike: () => playlists.toggleLike(track.id),
                onAddToPlaylist: () => showAddToPlaylistDialog(context, track),
                onOpenDetails: () => widget.onOpenDetails(track),
                onLocateMissing: () => library.locateMissingTrack(track),
                onRemoveMissing: () => library.removeMissingTrack(track),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAlbumsBody(
    BuildContext context,
    LibraryController library,
    PlaybackController playback,
    PlaylistController playlists,
  ) {
    if (_selectedAlbum != null) {
      final list = library.tracksForAlbum(_selectedAlbum!);
      return Column(
        children: [
          ListTile(
            leading: IconButton(
              tooltip: 'Back to albums',
              onPressed: () => setState(() => _selectedAlbum = null),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: Text(_selectedAlbum!),
            subtitle: Text('${list.length} songs'),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final t = list[i];
                return TrackRow(
                  track: t,
                  isCurrent: playback.currentTrack?.id == t.id,
                  isPlaying: playback.isPlaying,
                  onTap: () => playback.playFromList(list, i),
                  onQueueEnd: () => widget.onQueueWithUndo(t),
                  onPlayNext: () => playback.playNext(t),
                  onToggleLike: () => playlists.toggleLike(t.id),
                  onAddToPlaylist: () => showAddToPlaylistDialog(context, t),
                  onOpenDetails: () => widget.onOpenDetails(t),
                  onLocateMissing: () => library.locateMissingTrack(t),
                  onRemoveMissing: () => library.removeMissingTrack(t),
                );
              },
            ),
          ),
        ],
      );
    }

    final albums = library.albums;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.78,
      ),
      itemCount: albums.length,
      itemBuilder: (context, i) {
        final a = albums[i];
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _selectedAlbum = a.name),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ArtworkCard(
                          imagePath: a.artworkPath,
                          seedText: a.name,
                          size: 160,
                          borderRadius: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    a.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${a.artist} · ${a.trackCount}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildArtistsBody(
    BuildContext context,
    LibraryController library,
    PlaybackController playback,
    PlaylistController playlists,
  ) {
    if (_selectedArtist != null) {
      final list = library.allTracks
          .where((t) => t.displayArtist == _selectedArtist)
          .toList();
      return Column(
        children: [
          ListTile(
            leading: IconButton(
              tooltip: 'Back to artists',
              onPressed: () => setState(() => _selectedArtist = null),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: Text(_selectedArtist!),
            subtitle: Text('${list.length} songs'),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final t = list[i];
                return TrackRow(
                  track: t,
                  isCurrent: playback.currentTrack?.id == t.id,
                  isPlaying: playback.isPlaying,
                  onTap: () => playback.playFromList(list, i),
                  onQueueEnd: () => widget.onQueueWithUndo(t),
                  onPlayNext: () => playback.playNext(t),
                  onToggleLike: () => playlists.toggleLike(t.id),
                  onAddToPlaylist: () => showAddToPlaylistDialog(context, t),
                  onOpenDetails: () => widget.onOpenDetails(t),
                  onLocateMissing: () => library.locateMissingTrack(t),
                  onRemoveMissing: () => library.removeMissingTrack(t),
                );
              },
            ),
          ),
        ],
      );
    }

    final artists = library.artists;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      itemCount: artists.length,
      itemBuilder: (context, i) {
        final a = artists[i];
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: ArtworkCard(
            imagePath: a.artworkPath,
            seedText: a.name,
            size: 46,
            borderRadius: 23,
          ),
          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${a.albumCount} albums · ${a.trackCount} songs'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => setState(() => _selectedArtist = a.name),
        );
      },
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.isCoral = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool isCoral;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isCoral
                      ? scheme.primary.withValues(alpha: 0.18)
                      : scheme.secondary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: isCoral ? scheme.primary : scheme.secondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSongTableHeader extends StatelessWidget {
  const _DesktopSongTableHeader({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('TITLE', style: style)),
          Expanded(flex: 3, child: Text('ARTIST', style: style)),
          Expanded(flex: 3, child: Text('ALBUM', style: style)),
          SizedBox(width: 108, child: Text('ADDED', style: style)),
          SizedBox(
            width: 56,
            child: Text('TIME', textAlign: TextAlign.right, style: style),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _DesktopTableRow extends StatelessWidget {
  const _DesktopTableRow({
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onQueueEnd,
    required this.onPlayNext,
    required this.onToggleLike,
    required this.onAddToPlaylist,
    required this.onOpenDetails,
    required this.onLocateMissing,
    required this.onRemoveMissing,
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
  final VoidCallback onLocateMissing;
  final VoidCallback onRemoveMissing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unavailable = track.isMissing || track.isUnsupported;
    final muted = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: scheme.onSurfaceVariant);

    return GestureDetector(
      onSecondaryTapDown: (details) async {
        final overlay =
            Overlay.of(context).context.findRenderObject() as RenderBox;
        final choice = await showMenu<String>(
          context: context,
          position: RelativeRect.fromRect(
            details.globalPosition & const Size(1, 1),
            Offset.zero & overlay.size,
          ),
          items: [
            if (!unavailable) ...[
              const PopupMenuItem(value: 'play', child: Text('Play now')),
              const PopupMenuItem(value: 'next', child: Text('Play next')),
              const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
            ],
            PopupMenuItem(
              value: 'like',
              child: Text(track.isLiked ? 'Unlike song' : 'Like song'),
            ),
            const PopupMenuItem(value: 'pl', child: Text('Add to playlist')),
            const PopupMenuItem(value: 'details', child: Text('Song details')),
            if (track.isMissing) ...[
              const PopupMenuItem(value: 'locate', child: Text('Locate file')),
              const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ],
        );
        switch (choice) {
          case 'play':
            onTap();
          case 'next':
            onPlayNext();
          case 'queue':
            onQueueEnd();
          case 'like':
            onToggleLike();
          case 'pl':
            onAddToPlaylist();
          case 'details':
            onOpenDetails();
          case 'locate':
            onLocateMissing();
          case 'remove':
            onRemoveMissing();
        }
      },
      child: Material(
        color: isCurrent
            ? scheme.primaryContainer.withValues(alpha: 0.42)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: unavailable ? onOpenDetails : onTap,
          child: Opacity(
            opacity: unavailable ? 0.52 : 1.0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Row(
                      children: [
                        ArtworkCard(
                          imagePath: track.effectiveArtworkPath,
                          seedText: track.displayAlbum,
                          size: 36,
                          borderRadius: 8,
                          dimmed: unavailable,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            track.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isCurrent
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isCurrent ? scheme.primary : null,
                            ),
                          ),
                        ),
                        if (track.isMissing)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(
                              'Missing',
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      track.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      track.displayAlbum,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ),
                  SizedBox(
                    width: 108,
                    child: Text(
                      formatShortDate(track.dateAddedMs),
                      style: muted,
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      formatDuration(track.duration),
                      textAlign: TextAlign.right,
                      style: muted?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: PopupMenuButton<String>(
                      tooltip: 'More options for ${track.displayTitle}',
                      icon: const Icon(Icons.more_horiz_rounded, size: 18),
                      onSelected: (v) {
                        switch (v) {
                          case 'play':
                            onTap();
                          case 'next':
                            onPlayNext();
                          case 'queue':
                            onQueueEnd();
                          case 'like':
                            onToggleLike();
                          case 'pl':
                            onAddToPlaylist();
                          case 'details':
                            onOpenDetails();
                          case 'locate':
                            onLocateMissing();
                          case 'remove':
                            onRemoveMissing();
                        }
                      },
                      itemBuilder: (_) => [
                        if (!unavailable) ...[
                          const PopupMenuItem(value: 'play', child: Text('Play now')),
                          const PopupMenuItem(value: 'next', child: Text('Play next')),
                          const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
                        ],
                        PopupMenuItem(
                          value: 'like',
                          child: Text(track.isLiked ? 'Unlike song' : 'Like song'),
                        ),
                        const PopupMenuItem(value: 'pl', child: Text('Add to playlist')),
                        const PopupMenuItem(value: 'details', child: Text('Song details')),
                        if (track.isMissing) ...[
                          const PopupMenuItem(value: 'locate', child: Text('Locate file')),
                          const PopupMenuItem(value: 'remove', child: Text('Remove')),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
