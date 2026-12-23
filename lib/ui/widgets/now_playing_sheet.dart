import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/playback_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../models/domain.dart';
import '../utils/formatters.dart';
import 'artwork_card.dart';
import 'lyrics_panel.dart';
import 'queue_panel.dart';

enum _NowPlayingMode { player, queue, lyrics }

class NowPlayingSheet extends StatefulWidget {
  const NowPlayingSheet({super.key, required this.onOpenDetails});

  final void Function(TrackEntry track) onOpenDetails;

  @override
  State<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends State<NowPlayingSheet> {
  _NowPlayingMode _mode = _NowPlayingMode.player;
  double? _dragValueMs;

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    final playlists = context.read<PlaylistController>();
    final track = playback.currentTrack;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close Now Playing',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
        ),
        title: SegmentedButton<_NowPlayingMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _NowPlayingMode.player, label: Text('Playing')),
            ButtonSegment(value: _NowPlayingMode.queue, label: Text('Queue')),
            ButtonSegment(value: _NowPlayingMode.lyrics, label: Text('Lyrics')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        centerTitle: true,
        actions: [
          if (track != null)
            IconButton(
              tooltip: 'Song details & About',
              onPressed: () => widget.onOpenDetails(track),
              icon: const Icon(Icons.info_outline_rounded),
            ),
        ],
      ),
      body: switch (_mode) {
        _NowPlayingMode.queue => const QueuePanel(),
        _NowPlayingMode.lyrics => const LyricsPanel(),
        _NowPlayingMode.player => track == null
            ? const Center(child: Text('Nothing is playing yet.'))
            : SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final controls = <Widget>[
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track.displayTitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${track.displayArtist} · ${track.displayAlbum}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                                color: scheme.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: track.isLiked
                                      ? 'Remove from Liked Songs'
                                      : 'Like song',
                                  iconSize: 28,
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
                            const SizedBox(height: 20),
                            ValueListenableBuilder(
                              valueListenable: playback.positionNotifier,
                              builder: (context, _, _) =>
                                  _buildSeekBar(context, playback),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                IconButton(
                                  tooltip: playback.repeatMode.label,
                                  iconSize: 26,
                                  onPressed: playback.cycleRepeat,
                                  icon: Icon(
                                    playback.repeatMode == RepeatModeOption.one
                                        ? Icons.repeat_one_rounded
                                        : Icons.repeat_rounded,
                                    color: playback.repeatMode ==
                                            RepeatModeOption.off
                                        ? scheme.onSurfaceVariant
                                        : scheme.primary,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Previous track',
                                  iconSize: 36,
                                  onPressed: playback.previous,
                                  icon: const Icon(Icons.skip_previous_rounded),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    shape: const CircleBorder(),
                                    padding: const EdgeInsets.all(18),
                                  ),
                                  onPressed: playback.togglePlayPause,
                                  child: Icon(
                                    playback.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 36,
                                    semanticLabel:
                                        playback.isPlaying ? 'Pause' : 'Play',
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Next track',
                                  iconSize: 36,
                                  onPressed: playback.next,
                                  icon: const Icon(Icons.skip_next_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Open song details',
                                  iconSize: 26,
                                  onPressed: () => widget.onOpenDetails(track),
                                  icon: const Icon(Icons.edit_note_rounded),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ];
                          // Landscape phones have no room for the artwork.
                          if (box.maxHeight < 420) {
                            return SingleChildScrollView(
                              child: Column(children: controls),
                            );
                          }
                          return Column(
                            children: [
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) => Center(
                                    child: ArtworkCard(
                                      imagePath: track.effectiveArtworkPath,
                                      seedText: track.displayAlbum,
                                      size: math.min(
                                        320,
                                        constraints.biggest.shortestSide,
                                      ),
                                      borderRadius: 24,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              ...controls,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
      },
    );
  }

  Widget _buildSeekBar(BuildContext context, PlaybackController playback) {
    final scheme = Theme.of(context).colorScheme;
    final maxMs = playback.duration.inMilliseconds.toDouble();
    final valueMs = (_dragValueMs ?? playback.position.inMilliseconds.toDouble())
        .clamp(0.0, maxMs > 0 ? maxMs : 1.0);
    final shownPos = Duration(milliseconds: valueMs.round());

    return Column(
      children: [
        Slider(
          value: valueMs,
          max: maxMs > 0 ? maxMs : 1.0,
          semanticFormatterCallback: (v) =>
              formatDuration(Duration(milliseconds: v.round())),
          onChanged: maxMs <= 0 ? null : (v) => setState(() => _dragValueMs = v),
          onChangeEnd: maxMs <= 0
              ? null
              : (v) async {
                  await playback.seek(Duration(milliseconds: v.round()));
                  if (mounted) setState(() => _dragValueMs = null);
                },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatDuration(shownPos),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              Text(
                formatRemaining(shownPos, playback.duration),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
