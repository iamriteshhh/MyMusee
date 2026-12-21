import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../controllers/stats_controller.dart';
import '../../models/domain.dart';
import '../utils/formatters.dart';
import '../widgets/artwork_card.dart';

class SoundCapsuleScreen extends StatefulWidget {
  const SoundCapsuleScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<SoundCapsuleScreen> createState() => _SoundCapsuleScreenState();
}

class _SoundCapsuleScreenState extends State<SoundCapsuleScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) context.read<StatsController>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<StatsController>();
    final stats = ctrl.stats;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: widget.onBack == null
          ? null
          : AppBar(
              leading: IconButton(
                tooltip: 'Back',
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: const Text('Sound Capsule'),
            ),
      body: ctrl.loading && stats == null
          ? const Center(child: CircularProgressIndicator())
          : stats == null
              ? const Center(child: Text('No listening stats available yet.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (widget.onBack == null)
                                  Text(
                                    'Sound Capsule',
                                    style:
                                        Theme.of(context).textTheme.headlineMedium,
                                  ),
                                DropdownButton<String>(
                                  value: ctrl.selectedMonth,
                                  items: [
                                    for (final m in ctrl.availableMonths)
                                      DropdownMenuItem(
                                        value: m,
                                        child: Text(formatMonthLabel(m)),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) ctrl.selectMonth(v);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: scheme.outlineVariant),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.shield_outlined,
                                      size: 20, color: scheme.primary),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Stats stay strictly on this device and began accumulating on ${formatShortDate(stats.installedAtMs)}. Earlier listening cannot be known. A play counts after 30 seconds, or when a shorter track finishes.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                              color: scheme.onSurfaceVariant),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: _MetricCard(
                                    label: 'Today',
                                    value: formatMinutesSummary(
                                      stats.todayMinutes,
                                    ),
                                    icon: Icons.today_rounded,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _MetricCard(
                                    label: 'This month',
                                    value: formatMinutesSummary(
                                      stats.totalMinutesMonth,
                                    ),
                                    icon: Icons.schedule_rounded,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _MetricCard(
                                    label: 'Counted plays',
                                    value: '${stats.totalPlaysMonth}',
                                    icon: Icons.play_circle_outline_rounded,
                                  ),
                                ),
                              ],
                            ),
                            if (stats.mostActiveDate != null &&
                                stats.mostActiveSeconds > 0) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Most active day: ${stats.mostActiveDate} (${formatMinutesSummary(stats.mostActiveSeconds / 60.0)})',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                            const SizedBox(height: 18),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Daily minutes',
                                      style:
                                          Theme.of(context).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 14),
                                    if (stats.totalSecondsMonth == 0)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 28,
                                        ),
                                        child: Center(
                                          child: Text(
                                            'Listen to a few songs to see your daily timeline.',
                                            style: TextStyle(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      SizedBox(
                                        height: 150,
                                        child: _DailyBarsChart(
                                          points: stats.dailySeries,
                                          barColor: scheme.primary,
                                          trackColor: scheme.surfaceContainerHighest,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Top 5 songs',
                                      style:
                                          Theme.of(context).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 10),
                                    if (stats.topTracks.isEmpty)
                                      Text(
                                        'No counted song plays in ${formatMonthLabel(stats.monthKey)} yet.',
                                        style: TextStyle(
                                            color: scheme.onSurfaceVariant),
                                      )
                                    else
                                      for (int i = 0;
                                          i < stats.topTracks.length;
                                          i++)
                                        ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          onTap: () {
                                            final lib = context
                                                .read<LibraryController>();
                                            final playback = context
                                                .read<PlaybackController>();
                                            final match = lib.allTracks
                                                .cast<TrackEntry?>()
                                                .firstWhere(
                                                  (t) =>
                                                      t?.id ==
                                                      stats.topTracks[i].trackId,
                                                  orElse: () => null,
                                                );
                                            if (match != null &&
                                                !match.isMissing &&
                                                !match.isUnsupported) {
                                              playback.playFromList([match], 0);
                                            }
                                          },
                                          leading: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 24,
                                                child: Text(
                                                  '${i + 1}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.primary,
                                                  ),
                                                ),
                                              ),
                                              ArtworkCard(
                                                imagePath:
                                                    stats.topTracks[i].artworkPath,
                                                seedText:
                                                    stats.topTracks[i].title,
                                                size: 40,
                                                borderRadius: 8,
                                              ),
                                            ],
                                          ),
                                          title: Text(
                                            stats.topTracks[i].title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            stats.topTracks[i].artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: Text(
                                            '${stats.topTracks[i].playCount} plays',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Top 5 artists',
                                      style:
                                          Theme.of(context).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 10),
                                    if (stats.topArtists.isEmpty)
                                      Text(
                                        'No counted artist plays in ${formatMonthLabel(stats.monthKey)} yet.',
                                        style: TextStyle(
                                            color: scheme.onSurfaceVariant),
                                      )
                                    else
                                      for (int i = 0;
                                          i < stats.topArtists.length;
                                          i++)
                                        ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          leading: CircleAvatar(
                                            backgroundColor:
                                                scheme.primaryContainer,
                                            foregroundColor:
                                                scheme.onPrimaryContainer,
                                            child: Text('${i + 1}'),
                                          ),
                                          title: Text(stats.topArtists[i].artist),
                                          subtitle: Text(
                                            formatMinutesSummary(
                                              stats.topArtists[i].totalSeconds /
                                                  60.0,
                                            ),
                                          ),
                                          trailing: Text(
                                            '${stats.topArtists[i].playCount} plays',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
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
                ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(height: 10),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyBarsChart extends StatelessWidget {
  const _DailyBarsChart({
    required this.points,
    required this.barColor,
    required this.trackColor,
  });

  final List<DailyListeningPoint> points;
  final Color barColor;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final maxSeconds =
        points.fold<int>(60, (m, p) => math.max(m, p.seconds)).toDouble();
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (int i = 0; i < points.length; i++)
          Expanded(
            child: Semantics(
              label:
                  '${points[i].localDate}: ${formatMinutesSummary(points[i].minutes)}',
              child: Tooltip(
                message:
                    '${points[i].localDate}: ${formatMinutesSummary(points[i].minutes)}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: trackColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: FractionallySizedBox(
                              alignment: Alignment.bottomCenter,
                              heightFactor: (points[i].seconds / maxSeconds)
                                  .clamp(0.0, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: points[i].seconds > 0
                                      ? barColor
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (i == 0 || (i + 1) % 5 == 0 || i == points.length - 1)
                            ? '${i + 1}'
                            : '',
                        style: TextStyle(
                          fontSize: 9,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
