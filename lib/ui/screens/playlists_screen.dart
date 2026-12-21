import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playlist_controller.dart';
import '../widgets/artwork_card.dart';
import '../widgets/dialogs.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({
    super.key,
    required this.onOpenPlaylist,
  });

  final void Function(String playlistId) onOpenPlaylist;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PlaylistController>();
    final playlists = ctrl.playlists;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(
              children: [
                Text(
                  'Playlists',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () async {
                    final name = await showPlaylistNameDialog(
                      context,
                      title: 'New playlist',
                      confirmLabel: 'Create',
                    );
                    if (name != null) {
                      final id = await ctrl.createPlaylist(name);
                      onOpenPlaylist(id);
                    }
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              itemCount: playlists.length,
              itemBuilder: (context, index) {
                final p = playlists[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      leading: ArtworkCard(
                        imagePath: p.imagePath,
                        seedText: p.name,
                        size: 52,
                        borderRadius: 12,
                        isLikedCollection: p.isSystem,
                      ),
                      title: Text(
                        p.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        p.isSystem
                            ? '${p.trackCount} songs · Built-in playlist'
                            : '${p.trackCount} songs',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      trailing: p.isSystem
                          ? const Icon(Icons.lock_outline_rounded, size: 18)
                          : PopupMenuButton<String>(
                              tooltip: 'Options for ${p.name}',
                              onSelected: (action) async {
                                if (action == 'rename') {
                                  final name = await showPlaylistNameDialog(
                                    context,
                                    title: 'Rename playlist',
                                    initialValue: p.name,
                                  );
                                  if (name != null) {
                                    await ctrl.renamePlaylist(p.id, name);
                                  }
                                } else if (action == 'image') {
                                  await ctrl.pickPlaylistImage(p.id);
                                } else if (action == 'delete') {
                                  final confirmed =
                                      await showConfirmDeletePlaylistDialog(
                                    context,
                                    p.name,
                                  );
                                  if (confirmed) {
                                    await ctrl.deletePlaylist(p.id);
                                  }
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'rename',
                                  child: Text('Rename'),
                                ),
                                PopupMenuItem(
                                  value: 'image',
                                  child: Text('Change cover image'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete playlist'),
                                ),
                              ],
                            ),
                      onTap: () => onOpenPlaylist(p.id),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
