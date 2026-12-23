import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playback_controller.dart';
import '../../models/domain.dart';
import '../widgets/mini_player.dart';
import '../widgets/now_playing_sheet.dart';
import 'library_screen.dart';
import 'playlist_detail_screen.dart';
import 'playlists_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'song_details_screen.dart';
import 'sound_capsule_screen.dart';

class PhoneShell extends StatefulWidget {
  const PhoneShell({super.key});

  @override
  State<PhoneShell> createState() => _PhoneShellState();
}

class _PhoneShellState extends State<PhoneShell> {
  int _tabIndex = 0;
  String? _openPlaylistId;

  void _openDetails(TrackEntry track) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SongDetailsScreen(track: track)),
    );
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => NowPlayingSheet(onOpenDetails: _openDetails),
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(onBack: () => Navigator.of(context).pop()),
      ),
    );
  }

  void _openSoundCapsule() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SoundCapsuleScreen(onBack: () => Navigator.of(context).pop()),
      ),
    );
  }

  Future<void> _queueWithUndo(TrackEntry track) async {
    final playback = context.read<PlaybackController>();
    final insertedAt = await playback.addToQueue(track);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${track.displayTitle}" to queue'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => playback.removeFromQueue(insertedAt),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_tabIndex) {
      0 => LibraryScreen(
          showPhoneShortcuts: true,
          useDesktopTable: false,
          onOpenLikedSongs: () => setState(() {
            _tabIndex = 2;
            _openPlaylistId = kLikedSongsPlaylistId;
          }),
          onOpenSoundCapsule: _openSoundCapsule,
          onOpenSettings: _openSettings,
          onOpenDetails: _openDetails,
          onQueueWithUndo: _queueWithUndo,
        ),
      1 => SearchScreen(
          onOpenDetails: _openDetails,
          onQueueWithUndo: _queueWithUndo,
        ),
      _ => _openPlaylistId != null
          ? PlaylistDetailScreen(
              playlistId: _openPlaylistId!,
              onBack: () => setState(() => _openPlaylistId = null),
              onOpenDetails: _openDetails,
              onQueueWithUndo: _queueWithUndo,
            )
          : PlaylistsScreen(
              onOpenPlaylist: (id) => setState(() => _openPlaylistId = id),
            ),
    };

    final shell = Scaffold(
      body: SafeArea(
        bottom: false,
        child: body,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniPlayer(onTap: _openNowPlaying),
            NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() {
                _tabIndex = i;
                if (i != 2) _openPlaylistId = null;
              }),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: 'Library',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_rounded),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.queue_music_outlined),
                  selectedIcon: Icon(Icons.queue_music_rounded),
                  label: 'Playlists',
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return PopScope(
      // System back closes the open playlist, then returns to Library.
      canPop: _tabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _tabIndex == 0) return;
        setState(() {
          if (_openPlaylistId != null) {
            _openPlaylistId = null;
          } else {
            _tabIndex = 0;
          }
        });
      },
      child: shell,
    );
  }
}
