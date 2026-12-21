import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';

Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  String initialValue = '',
  String confirmLabel = 'Save',
}) {
  final controller = TextEditingController(text: initialValue);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Playlist name',
          hintText: 'Evening Drives',
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = controller.text.trim();
            if (name.isNotEmpty) Navigator.of(ctx).pop(name);
          },
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}

Future<void> showAddToPlaylistDialog(
  BuildContext context,
  TrackEntry track,
) async {
  final playlistCtrl = context.read<PlaylistController>();
  await playlistCtrl.loadAll();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => Consumer<PlaylistController>(
      builder: (ctx, ctrl, _) => AlertDialog(
        title: Text('Add "${track.displayTitle}"'),
        content: SizedBox(
          width: 340,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.add_circle_outline_rounded),
                title: const Text('New playlist'),
                onTap: () async {
                  final name = await showPlaylistNameDialog(
                    ctx,
                    title: 'Create playlist',
                    confirmLabel: 'Create',
                  );
                  if (name == null) return;
                  final id = await ctrl.createPlaylist(name);
                  await ctrl.addTrackToPlaylist(id, track.id);
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Added to "$name".')),
                    );
                  }
                },
              ),
              const Divider(),
              for (final p in ctrl.playlists)
                ListTile(
                  leading: Icon(
                    p.isSystem
                        ? Icons.favorite_rounded
                        : Icons.queue_music_rounded,
                  ),
                  title: Text(p.name),
                  subtitle: Text('${p.trackCount} songs'),
                  onTap: () async {
                    await ctrl.addTrackToPlaylist(p.id, track.id);
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Added to "${p.name}".')),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> showConfirmWriteTagsDialog(
  BuildContext context,
  TrackEntry track,
) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Write changes to audio file?'),
      content: Text(
        'MyMuse normally saves edits only inside the app database.\n\n'
        'Proceeding will modify the tags and artwork stored inside:\n'
        '${track.localPathOrUri}\n\n'
        'On Android, the system may ask for permission to update this file.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Write to file'),
        ),
      ],
    ),
  );
  return res == true;
}

Future<void> showMoveMatchReviewDialog(BuildContext context) async {
  final lib = context.read<LibraryController>();
  if (lib.pendingMoves.isEmpty) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => Consumer<LibraryController>(
      builder: (ctx, ctrl, _) {
        final items = ctrl.pendingMoves;
        return AlertDialog(
          title: const Text('Confirm moved files'),
          content: SizedBox(
            width: 460,
            child: items.isEmpty
                ? const Text('All uncertain file matches have been reviewed.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 20),
                    itemBuilder: (_, i) {
                      final m = items[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Missing: ${m.missingTrack.displayTitle}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Found: ${m.candidateFile.filePath ?? m.candidateFile.sourceUri}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          Text(
                            'Match basis: ${m.reason}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => ctrl.resolveMoveCandidate(
                                  m,
                                  linkToExisting: true,
                                ),
                                child: const Text('Same song (keep data)'),
                              ),
                              OutlinedButton(
                                onPressed: () => ctrl.resolveMoveCandidate(
                                  m,
                                  linkToExisting: false,
                                ),
                                child: const Text('Keep separate'),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    ),
  );
}

Future<bool> showConfirmDeletePlaylistDialog(
  BuildContext context,
  String playlistName,
) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete "$playlistName"?'),
      content: const Text(
        'This removes the playlist only. Your audio files and songs in Library stay untouched.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return res == true;
}

Future<List<int>?> showPickSongsForPlaylistDialog(
  BuildContext context, {
  required String playlistName,
}) async {
  final library = context.read<LibraryController>();
  final selectedIds = <int>{};
  String query = '';

  return showDialog<List<int>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final q = query.trim().toLowerCase();
        final matches = q.isEmpty
            ? library.sortedTracks
            : library.sortedTracks.where((t) {
                return t.displayTitle.toLowerCase().contains(q) ||
                    t.displayArtist.toLowerCase().contains(q) ||
                    t.displayAlbum.toLowerCase().contains(q);
              }).toList();

        return AlertDialog(
          title: Text('Add songs to "$playlistName"'),
          content: SizedBox(
            width: 440,
            height: 380,
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => query = v),
                  decoration: const InputDecoration(
                    hintText: 'Filter songs…',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: matches.isEmpty
                      ? const Center(child: Text('No matching songs.'))
                      : ListView.builder(
                          itemCount: matches.length,
                          itemBuilder: (_, i) {
                            final t = matches[i];
                            final checked = selectedIds.contains(t.id);
                            return CheckboxListTile(
                              dense: true,
                              value: checked,
                              title: Text(
                                t.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                t.displayArtist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  selectedIds.add(t.id);
                                } else {
                                  selectedIds.remove(t.id);
                                }
                              }),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selectedIds.isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(selectedIds.toList()),
              child: Text('Add (${selectedIds.length})'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> showKeyboardShortcutsDialog(BuildContext context) {
  const shortcuts = [
    ('Space', 'Play / Pause (outside text fields)'),
    ('Ctrl + →', 'Next track'),
    ('Ctrl + ←', 'Previous track'),
    ('Q', 'Toggle Queue side panel'),
    ('L', 'Toggle Lyrics side panel'),
    ('R', 'Cycle Repeat mode (off → all → one)'),
    ('Ctrl + F', 'Open Search and focus input'),
    ('?', 'Show this keyboard shortcuts guide'),
  ];

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Keyboard shortcuts'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (keys, desc) in shortcuts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(minWidth: 88),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(ctx).colorScheme.outlineVariant,
                        ),
                      ),
                      child: Text(
                        keys,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(desc)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
