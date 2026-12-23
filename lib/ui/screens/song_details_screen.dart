import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../models/domain.dart';
import '../utils/formatters.dart';
import '../widgets/artwork_card.dart';
import '../widgets/dialogs.dart';
import '../widgets/lyrics_panel.dart';

class SongDetailsScreen extends StatefulWidget {
  const SongDetailsScreen({super.key, required this.track});

  final TrackEntry track;

  @override
  State<SongDetailsScreen> createState() => _SongDetailsScreenState();
}

class _SongDetailsScreenState extends State<SongDetailsScreen> {
  late TextEditingController _titleCtrl;
  late TextEditingController _artistCtrl;
  late TextEditingController _albumCtrl;
  late TextEditingController _artistNoteCtrl;
  late TextEditingController _albumNoteCtrl;
  String? _pendingArtworkPath;
  bool _artworkChanged = false;
  bool _notesLoaded = false;
  bool _writingFile = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.track.editableTitle);
    _artistCtrl = TextEditingController(text: widget.track.editableArtist);
    _albumCtrl = TextEditingController(text: widget.track.editableAlbum);
    _artistNoteCtrl = TextEditingController();
    _albumNoteCtrl = TextEditingController();
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    final lib = context.read<LibraryController>();
    final artistNote = await lib.getNote(
      kind: 'artist',
      entityKey: widget.track.displayArtist,
    );
    final albumNote = await lib.getNote(
      kind: 'album',
      entityKey: widget.track.displayAlbum,
    );
    if (!mounted) return;
    setState(() {
      _artistNoteCtrl.text = artistNote ?? '';
      _albumNoteCtrl.text = albumNote ?? '';
      _notesLoaded = true;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _albumCtrl.dispose();
    _artistNoteCtrl.dispose();
    _albumNoteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final track = library.allTracks
        .cast<TrackEntry?>()
        .firstWhere((t) => t?.id == widget.track.id, orElse: () => widget.track)!;
    final scheme = Theme.of(context).colorScheme;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Song details'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Details'),
              Tab(text: 'Lyrics'),
              Tab(text: 'About'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildDetailsTab(context, library, track, scheme),
            LyricsPanel(trackOverride: track),
            _buildAboutTab(context, library, track, scheme),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsTab(
    BuildContext context,
    LibraryController library,
    TrackEntry track,
    ColorScheme scheme,
  ) {
    final previewArt =
        _artworkChanged
            ? (_pendingArtworkPath ?? track.artworkPath)
            : track.effectiveArtworkPath;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (track.isMissing)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'This audio file is currently missing.',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: scheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => library.locateMissingTrack(track),
                              icon: const Icon(Icons.folder_open_rounded),
                              label: const Text('Locate file'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await library.removeMissingTrack(track);
                                if (context.mounted) Navigator.of(context).pop();
                              },
                              icon: const Icon(Icons.delete_outline_rounded),
                              label: const Text('Remove'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    ArtworkCard(
                      imagePath: previewArt,
                      seedText: track.displayAlbum,
                      size: 96,
                      borderRadius: 16,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final saved = await library.pickArtworkImage();
                              if (saved != null && mounted) {
                                setState(() {
                                  _pendingArtworkPath = saved;
                                  _artworkChanged = true;
                                });
                              }
                            },
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Change artwork'),
                          ),
                          if (_artworkChanged
                              ? _pendingArtworkPath != null
                              : track.overrideArtworkPath != null)
                            TextButton(
                              onPressed: () => setState(() {
                                _pendingArtworkPath = null;
                                _artworkChanged = true;
                              }),
                              child: const Text('Use original artwork'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _artistCtrl,
                  decoration: const InputDecoration(labelText: 'Artist'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _albumCtrl,
                  decoration: const InputDecoration(labelText: 'Album'),
                ),
                const SizedBox(height: 12),
                Text(
                  'File: ${track.localPathOrUri}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Text(
                  'Saving stores edits in MyMuse only. Use "Write to audio file" to update the underlying file tags after confirming.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        await library.saveMetadataAppOnly(
                          trackId: track.id,
                          title: _titleCtrl.text,
                          artist: _artistCtrl.text,
                          album: _albumCtrl.text,
                          artworkPath: _pendingArtworkPath,
                          updateArtwork: _artworkChanged,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Saved edits in MyMuse database.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save in MyMuse'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _writingFile || track.isMissing
                          ? null
                          : () async {
                              await library.saveMetadataAppOnly(
                                trackId: track.id,
                                title: _titleCtrl.text,
                                artist: _artistCtrl.text,
                                album: _albumCtrl.text,
                                artworkPath: _pendingArtworkPath,
                                updateArtwork: _artworkChanged,
                              );
                              if (!context.mounted) return;
                              final refreshed = library.allTracks
                                  .firstWhere((t) => t.id == track.id);
                              final messenger = ScaffoldMessenger.of(context);
                              final confirmed = await showConfirmWriteTagsDialog(
                                context,
                                refreshed,
                              );
                              if (!confirmed || !mounted) return;
                              setState(() => _writingFile = true);
                              final res =
                                  await library.writeTrackTagsToFile(refreshed);
                              if (!mounted) return;
                              setState(() => _writingFile = false);
                              messenger.showSnackBar(
                                SnackBar(content: Text(res.message)),
                              );
                            },
                      icon: const Icon(Icons.edit_document),
                      label: Text(_writingFile ? 'Writing…' : 'Write to audio file'),
                    ),
                    if (track.hasUserOverrides)
                      TextButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await library.resetTrackOverrides(track.id);
                          if (!mounted) return;
                          final fresh = library.allTracks
                              .cast<TrackEntry?>()
                              .firstWhere(
                                (t) => t?.id == track.id,
                                orElse: () => null,
                              );
                          if (fresh != null) {
                            setState(() {
                              _titleCtrl.text = fresh.editableTitle;
                              _artistCtrl.text = fresh.editableArtist;
                              _albumCtrl.text = fresh.editableAlbum;
                              _pendingArtworkPath = null;
                              _artworkChanged = false;
                            });
                          }
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Reset edits back to file tags.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Reset to file tags'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAboutTab(
    BuildContext context,
    LibraryController library,
    TrackEntry track,
    ColorScheme scheme,
  ) {
    if (!_notesLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'About this music',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'MyMuse does not connect to any online biography service in this release. Add your own private notes for this artist or album below.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                Text(
                  'Artist: ${track.displayArtist}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _artistNoteCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Optional artist note (stored offline on device)',
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Album: ${track.displayAlbum}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _albumNoteCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Optional album description (stored offline on device)',
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () async {
                      await library.saveNote(
                        kind: 'artist',
                        entityKey: track.displayArtist,
                        body: _artistNoteCtrl.text,
                      );
                      await library.saveNote(
                        kind: 'album',
                        entityKey: track.displayAlbum,
                        body: _albumNoteCtrl.text,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Notes saved locally.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save notes'),
                  ),
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'File information',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        _InfoLine(
                          label: 'Format',
                          value: (track.format ?? '').isEmpty
                              ? 'Unknown'
                              : track.format!,
                        ),
                        _InfoLine(
                          label: 'Duration',
                          value: formatDuration(track.duration),
                        ),
                        if (track.year != null && track.year! > 0)
                          _InfoLine(label: 'Year', value: '${track.year}'),
                        if (track.trackNumber != null && track.trackNumber! > 0)
                          _InfoLine(label: 'Track #', value: '${track.trackNumber}'),
                        if ((track.genre ?? '').isNotEmpty)
                          _InfoLine(label: 'Genre', value: track.genre!),
                        _InfoLine(
                          label: 'Size',
                          value: track.sizeBytes > 0
                              ? '${(track.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB'
                              : 'Unknown',
                        ),
                        _InfoLine(
                          label: 'Date added',
                          value: formatShortDate(track.dateAddedMs),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
