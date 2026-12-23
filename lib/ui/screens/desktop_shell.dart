import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playback_controller.dart';
import '../../models/domain.dart';
import '../widgets/dialogs.dart';
import '../widgets/lyrics_panel.dart';
import '../widgets/now_playing_sheet.dart';
import '../widgets/playback_bar.dart';
import '../widgets/queue_panel.dart';
import 'library_screen.dart';
import 'playlist_detail_screen.dart';
import 'playlists_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'song_details_screen.dart';
import 'sound_capsule_screen.dart';

enum _DesktopSection { library, search, playlists, liked, capsule, settings }

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  _DesktopSection _section = _DesktopSection.library;
  String? _openPlaylistId;
  RightPanelTab _rightPanel = RightPanelTab.none;
  bool? _manualSidebarCollapsed;
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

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

  void _toggleRightPanel(RightPanelTab tab) {
    setState(() {
      _rightPanel = _rightPanel == tab ? RightPanelTab.none : tab;
    });
  }

  bool _isTypingInField() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    final playback = context.read<PlaybackController>();
    final scheme = Theme.of(context).colorScheme;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!_isTypingInField()) playback.togglePlayPause();
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            playback.next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            playback.previous,
        const SingleActivator(LogicalKeyboardKey.keyQ): () {
          if (!_isTypingInField()) _toggleRightPanel(RightPanelTab.queue);
        },
        const SingleActivator(LogicalKeyboardKey.keyL): () {
          if (!_isTypingInField()) _toggleRightPanel(RightPanelTab.lyrics);
        },
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          if (!_isTypingInField()) playback.cycleRepeat();
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          setState(() => _section = _DesktopSection.search);
          Future.microtask(_searchFocusNode.requestFocus);
        },
        const SingleActivator(LogicalKeyboardKey.slash, shift: true): () {
          if (!_isTypingInField()) showKeyboardShortcutsDialog(context);
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 920;
            final collapsed = _manualSidebarCollapsed ?? narrow;
            final showSidePanel =
                _rightPanel != RightPanelTab.none && constraints.maxWidth >= 760;

            return Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          _Sidebar(
                            collapsed: collapsed,
                            section: _section,
                            onToggleCollapse: () => setState(
                              () => _manualSidebarCollapsed = !collapsed,
                            ),
                            onSelect: (sec) => setState(() {
                              _section = sec;
                              if (sec == _DesktopSection.liked) {
                                _openPlaylistId = kLikedSongsPlaylistId;
                              } else if (sec != _DesktopSection.playlists) {
                                _openPlaylistId = null;
                              }
                            }),
                          ),
                          Expanded(
                            child: _buildMainContent(
                              useDesktopTable: constraints.maxWidth >= 880,
                            ),
                          ),
                          if (showSidePanel)
                            Container(
                              width: 310,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                border: Border(
                                  left: BorderSide(color: scheme.outlineVariant),
                                ),
                              ),
                              child: _rightPanel == RightPanelTab.queue
                                  ? const QueuePanel()
                                  : const LyricsPanel(),
                            ),
                        ],
                      ),
                    ),
                    DesktopPlaybackBar(
                      activePanel: _rightPanel,
                      onTogglePanel: _toggleRightPanel,
                      onOpenNowPlaying: _openNowPlaying,
                      onOpenDetails: _openDetails,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainContent({required bool useDesktopTable}) {
    return switch (_section) {
      _DesktopSection.library => LibraryScreen(
          showPhoneShortcuts: false,
          useDesktopTable: useDesktopTable,
          onOpenLikedSongs: () => setState(() {
            _section = _DesktopSection.liked;
            _openPlaylistId = kLikedSongsPlaylistId;
          }),
          onOpenSoundCapsule: () =>
              setState(() => _section = _DesktopSection.capsule),
          onOpenSettings: () =>
              setState(() => _section = _DesktopSection.settings),
          onOpenDetails: _openDetails,
          onQueueWithUndo: _queueWithUndo,
        ),
      _DesktopSection.search => SearchScreen(
          focusNode: _searchFocusNode,
          onOpenDetails: _openDetails,
          onQueueWithUndo: _queueWithUndo,
        ),
      _DesktopSection.playlists => _openPlaylistId != null
          ? PlaylistDetailScreen(
              playlistId: _openPlaylistId!,
              onBack: () => setState(() => _openPlaylistId = null),
              onOpenDetails: _openDetails,
              onQueueWithUndo: _queueWithUndo,
            )
          : PlaylistsScreen(
              onOpenPlaylist: (id) => setState(() => _openPlaylistId = id),
            ),
      _DesktopSection.liked => PlaylistDetailScreen(
          playlistId: kLikedSongsPlaylistId,
          onBack: () => setState(() => _section = _DesktopSection.library),
          onOpenDetails: _openDetails,
          onQueueWithUndo: _queueWithUndo,
        ),
      _DesktopSection.capsule => const SoundCapsuleScreen(),
      _DesktopSection.settings => const SettingsScreen(),
    };
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.collapsed,
    required this.section,
    required this.onToggleCollapse,
    required this.onSelect,
  });

  final bool collapsed;
  final _DesktopSection section;
  final VoidCallback onToggleCollapse;
  final void Function(_DesktopSection sec) onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: collapsed ? 72 : 224,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              collapsed ? 4 : 12,
              14,
              collapsed ? 4 : 12,
              10,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (!collapsed)
                  Row(
                    children: [
                      Icon(Icons.graphic_eq_rounded, color: scheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        'MyMuse',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                IconButton(
                  tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                  onPressed: onToggleCollapse,
                  icon: Icon(
                    collapsed ? Icons.menu_open_rounded : Icons.menu_rounded,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              children: [
                _NavItem(
                  collapsed: collapsed,
                  selected: section == _DesktopSection.library,
                  icon: Icons.library_music_rounded,
                  label: 'Library',
                  onTap: () => onSelect(_DesktopSection.library),
                ),
                _NavItem(
                  collapsed: collapsed,
                  selected: section == _DesktopSection.search,
                  icon: Icons.search_rounded,
                  label: 'Search',
                  onTap: () => onSelect(_DesktopSection.search),
                ),
                _NavItem(
                  collapsed: collapsed,
                  selected: section == _DesktopSection.playlists,
                  icon: Icons.queue_music_rounded,
                  label: 'Playlists',
                  onTap: () => onSelect(_DesktopSection.playlists),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Divider(),
                ),
                _NavItem(
                  collapsed: collapsed,
                  selected: section == _DesktopSection.liked,
                  icon: Icons.favorite_rounded,
                  label: 'Liked Songs',
                  onTap: () => onSelect(_DesktopSection.liked),
                ),
                _NavItem(
                  collapsed: collapsed,
                  selected: section == _DesktopSection.capsule,
                  icon: Icons.insights_rounded,
                  label: 'Sound Capsule',
                  onTap: () => onSelect(_DesktopSection.capsule),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: _NavItem(
              collapsed: collapsed,
              selected: section == _DesktopSection.settings,
              icon: Icons.settings_outlined,
              label: 'Settings',
              onTap: () => onSelect(_DesktopSection.settings),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.collapsed,
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool collapsed;
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    final bg = selected
        ? scheme.primaryContainer.withValues(alpha: 0.5)
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: collapsed ? label : '',
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 0 : 12,
                vertical: 11,
              ),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(icon, color: fg, size: 22),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected ? scheme.onSurface : fg,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
