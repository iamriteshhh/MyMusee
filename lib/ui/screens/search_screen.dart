import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';
import '../widgets/dialogs.dart';
import '../widgets/track_row.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.onOpenDetails,
    required this.onQueueWithUndo,
    this.focusNode,
  });

  final void Function(TrackEntry track) onOpenDetails;
  final void Function(TrackEntry track) onQueueWithUndo;
  final FocusNode? focusNode;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: context.read<LibraryController>().searchQuery,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final playback = context.watch<PlaybackController>();
    final playlists = context.read<PlaylistController>();
    final scheme = Theme.of(context).colorScheme;
    final query = library.searchQuery.trim().toLowerCase();

    final titleMatches = query.isEmpty
        ? const <TrackEntry>[]
        : library.allTracks
            .where((t) => t.displayTitle.toLowerCase().contains(query))
            .toList();
    final artistMatches = query.isEmpty
        ? const <ArtistSummary>[]
        : library.artists
            .where((a) => a.name.toLowerCase().contains(query))
            .toList();
    final albumMatches = query.isEmpty
        ? const <AlbumSummary>[]
        : library.albums
            .where((a) => a.name.toLowerCase().contains(query))
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: TextField(
            controller: _ctrl,
            focusNode: widget.focusNode,
            onChanged: library.setSearchQuery,
            decoration: InputDecoration(
              hintText: 'Search titles, artists, or albums…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _ctrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _ctrl.clear();
                        library.setSearchQuery('');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: query.isEmpty
              ? Center(
                  child: Text(
                    'Search your local library by title, artist, or album.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : (titleMatches.isEmpty &&
                      artistMatches.isEmpty &&
                      albumMatches.isEmpty)
                  ? Center(
                      child: Text(
                        'No local matches for "${library.searchQuery.trim()}".',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
                      children: [
                        if (titleMatches.isNotEmpty) ...[
                          _SectionHeader('Songs (${titleMatches.length})'),
                          for (int i = 0; i < titleMatches.length; i++)
                            TrackRow(
                              track: titleMatches[i],
                              isCurrent: playback.currentTrack?.id ==
                                  titleMatches[i].id,
                              isPlaying: playback.isPlaying,
                              onTap: () =>
                                  playback.playFromList(titleMatches, i),
                              onQueueEnd: () =>
                                  widget.onQueueWithUndo(titleMatches[i]),
                              onPlayNext: () =>
                                  playback.playNext(titleMatches[i]),
                              onToggleLike: () =>
                                  playlists.toggleLike(titleMatches[i].id),
                              onAddToPlaylist: () => showAddToPlaylistDialog(
                                  context, titleMatches[i]),
                              onOpenDetails: () =>
                                  widget.onOpenDetails(titleMatches[i]),
                              onLocateMissing: () =>
                                  library.locateMissingTrack(titleMatches[i]),
                              onRemoveMissing: () =>
                                  library.removeMissingTrack(titleMatches[i]),
                            ),
                        ],
                        if (artistMatches.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _SectionHeader('Artists (${artistMatches.length})'),
                          for (final a in artistMatches)
                            ListTile(
                              leading: const Icon(Icons.person_outline_rounded),
                              title: Text(a.name),
                              subtitle: Text(
                                '${a.albumCount} albums · ${a.trackCount} songs',
                              ),
                              onTap: () {
                                final songs = library.allTracks
                                    .where((t) => t.displayArtist == a.name)
                                    .toList();
                                if (songs.isNotEmpty) {
                                  playback.playFromList(songs, 0);
                                }
                              },
                            ),
                        ],
                        if (albumMatches.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _SectionHeader('Albums (${albumMatches.length})'),
                          for (final al in albumMatches)
                            ListTile(
                              leading: const Icon(Icons.album_outlined),
                              title: Text(al.name),
                              subtitle: Text(
                                '${al.artist} · ${al.trackCount} songs',
                              ),
                              onTap: () {
                                final songs = library.allTracks
                                    .where((t) => t.displayAlbum == al.name)
                                    .toList();
                                if (songs.isNotEmpty) {
                                  playback.playFromList(songs, 0);
                                }
                              },
                            ),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
