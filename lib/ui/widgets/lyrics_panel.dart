import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../models/domain.dart';

/// Displays, adds, and edits plain-text lyrics for a track (saved in `track_overrides`).
class LyricsPanel extends StatefulWidget {
  const LyricsPanel({super.key, this.trackOverride});

  final TrackEntry? trackOverride;

  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel> {
  bool _editing = false;
  bool _probing = false;
  int? _editingTrackId;
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    final library = context.watch<LibraryController>();
    final rawTrack = widget.trackOverride ?? playback.currentTrack;

    // Resolve freshest copy from library so edits reflect immediately.
    final track = rawTrack == null
        ? null
        : library.allTracks
            .cast<TrackEntry?>()
            .firstWhere((t) => t?.id == rawTrack.id, orElse: () => rawTrack);

    final scheme = Theme.of(context).colorScheme;

    if (track == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Play a song to view or add plain-text lyrics.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    if (_editing && _editingTrackId != track.id) {
      _editing = false;
    }

    final lyrics = track.effectiveLyrics;
    final sourceLabel = lyrics == null
        ? null
        : track.overrideLyrics != null
        ? 'Saved in MyMuse'
        : (track.embeddedLyrics != null && track.embeddedLyrics!.trim().isNotEmpty)
            ? 'Embedded in audio file'
            : null;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lyrics', style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      sourceLabel == null
                          ? track.displayTitle
                          : '${track.displayTitle} · $sourceLabel',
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
              if (!_editing && track.id > 0)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _editing = true;
                      _editingTrackId = track.id;
                      _controller.text = lyrics ?? '';
                    });
                  },
                  icon: Icon(lyrics == null ? Icons.add_rounded : Icons.edit_rounded),
                  label: Text(lyrics == null ? 'Add' : 'Edit'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _editing
                ? Column(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          decoration: const InputDecoration(
                            hintText: 'Paste or type plain-text lyrics here...',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => setState(() => _editing = false),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              await library.saveLyricsAppOnly(
                                trackId: track.id,
                                lyrics: _controller.text,
                              );
                              if (mounted) {
                                setState(() => _editing = false);
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('Lyrics saved in MyMuse library.'),
                                  ),
                                );
                              }
                            },
                            child: const Text('Save lyrics'),
                          ),
                        ],
                      ),
                    ],
                  )
                : lyrics == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lyrics_outlined,
                                size: 42, color: scheme.onSurfaceVariant),
                            const SizedBox(height: 10),
                            const Text('No lyrics saved for this song yet.'),
                            const SizedBox(height: 12),
                            if (track.id > 0)
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _editing = true;
                                        _editingTrackId = track.id;
                                        _controller.text = '';
                                      });
                                    },
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('Add plain-text lyrics'),
                                  ),
                                  TextButton.icon(
                                    onPressed: _probing
                                        ? null
                                        : () async {
                                            final messenger =
                                                ScaffoldMessenger.of(context);
                                            setState(() => _probing = true);
                                            final found = await library
                                                .probeEmbeddedLyrics(track);
                                            if (!mounted) return;
                                            setState(() => _probing = false);
                                            if (found == null) {
                                              messenger.showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'No embedded lyrics found in this audio file.',
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                    icon: const Icon(Icons.find_in_page_outlined),
                                    label: Text(
                                      _probing ? 'Checking…' : 'Check file tags',
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        child: SelectableText(
                          lyrics,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                height: 1.75,
                              ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
