import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';
import '../utils/formatters.dart';
import 'artwork_card.dart';

/// Persistent bottom playback bar tailored for Windows desktop windows.
class DesktopPlaybackBar extends StatefulWidget {
  const DesktopPlaybackBar({
    super.key,
    required this.activePanel,
    required this.onTogglePanel,
    required this.onOpenNowPlaying,
    required this.onOpenDetails,
  });

  final RightPanelTab activePanel;
  final void Function(RightPanelTab tab) onTogglePanel;
  final VoidCallback onOpenNowPlaying;
  final void Function(TrackEntry track) onOpenDetails;

  @override
  State<DesktopPlaybackBar> createState() => _DesktopPlaybackBarState();
}

class _DesktopPlaybackBarState extends State<DesktopPlaybackBar> {
  double? _dragValueMs;

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    final playlists = context.read<PlaylistController>();
    final track = playback.currentTrack;
    final scheme = Theme.of(context).colorScheme;
    final durationMs = playback.duration.inMilliseconds.toDouble();

    return Container(
      height: 96,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          // Left: track info + like
          Expanded(
            flex: 3,
            child: track == null
                ? Text(
                    'Select a song to start listening',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  )
                : Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: widget.onOpenNowPlaying,
                        child: ArtworkCard(
                          imagePath: track.effectiveArtworkPath,
                          seedText: track.displayAlbum,
                          size: 52,
                          borderRadius: 10,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => widget.onOpenDetails(track),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                track.displayArtist,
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
                      ),
                      IconButton(
                        tooltip: track.isLiked
                            ? 'Remove from Liked Songs'
                            : 'Like song',
                        onPressed: () => playlists.toggleLike(track.id),
                        icon: Icon(
                          track.isLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: track.isLiked ? scheme.primary : null,
                        ),
                      ),
                    ],
                  ),
          ),

          // Center: transport controls + seek bar
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous (Ctrl+Left)',
                      onPressed: track == null ? null : playback.previous,
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(10),
                        minimumSize: const Size(42, 42),
                      ),
                      onPressed: track == null ? null : playback.togglePlayPause,
                      child: Icon(
                        playback.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        semanticLabel: playback.isPlaying ? 'Pause' : 'Play',
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Next (Ctrl+Right)',
                      onPressed: track == null ? null : playback.next,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: '${playback.repeatMode.label} (R)',
                      onPressed: playback.cycleRepeat,
                      icon: Icon(
                        playback.repeatMode == RepeatModeOption.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color: playback.repeatMode == RepeatModeOption.off
                            ? scheme.onSurfaceVariant
                            : scheme.primary,
                      ),
                    ),
                  ],
                ),
                ValueListenableBuilder(
                  valueListenable: playback.positionNotifier,
                  builder: (context, position, _) {
                    final currentMs =
                        (_dragValueMs ?? position.inMilliseconds.toDouble())
                            .clamp(0.0, durationMs > 0 ? durationMs : 1.0);
                    final shownPosition =
                        Duration(milliseconds: currentMs.round());
                    return SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 42,
                            child: Text(
                              formatDuration(shownPosition),
                              textAlign: TextAlign.right,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                            ),
                          ),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 5,
                                ),
                              ),
                              child: Slider(
                                value: currentMs,
                                max: durationMs > 0 ? durationMs : 1.0,
                                onChanged: track == null || durationMs <= 0
                                    ? null
                                    : (v) => setState(() => _dragValueMs = v),
                                onChangeEnd: track == null || durationMs <= 0
                                    ? null
                                    : (v) async {
                                        await playback
                                            .seek(Duration(milliseconds: v.round()));
                                        if (mounted) {
                                          setState(() => _dragValueMs = null);
                                        }
                                      },
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: Text(
                              formatRemaining(shownPosition, playback.duration),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // Right: queue, lyrics, volume
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Lyrics panel (L)',
                  onPressed: () => widget.onTogglePanel(RightPanelTab.lyrics),
                  icon: Icon(
                    Icons.lyrics_outlined,
                    color: widget.activePanel == RightPanelTab.lyrics
                        ? scheme.primary
                        : null,
                  ),
                ),
                IconButton(
                  tooltip: 'Queue panel (Q)',
                  onPressed: () => widget.onTogglePanel(RightPanelTab.queue),
                  icon: Icon(
                    Icons.queue_music_rounded,
                    color: widget.activePanel == RightPanelTab.queue
                        ? scheme.primary
                        : null,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  playback.volume == 0
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                Flexible(
                  child: SizedBox(
                    width: 96,
                    child: Slider(
                      value: playback.volume,
                      onChanged: playback.setVolume,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
