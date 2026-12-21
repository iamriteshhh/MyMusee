import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mymuse/models/domain.dart';
import 'package:mymuse/theme/mymuse_theme.dart';
import 'package:mymuse/ui/widgets/dialogs.dart';
import 'package:mymuse/ui/widgets/track_row.dart';

void main() {
  testWidgets('TrackRow renders Missing and Unsupported badges with menu alternative',
      (tester) async {
    const missingTrack = TrackEntry(
      id: 1,
      sourceUri: 'file:///music/gone.mp3',
      sizeBytes: 1000,
      modifiedMs: 1000,
      title: 'Gone Song',
      artist: 'No One',
      album: 'Lost',
      durationMs: 120000,
      dateAddedMs: 1000,
      isMissing: true,
    );
    const unsupportedTrack = TrackEntry(
      id: 2,
      sourceUri: 'file:///music/bad.xyz',
      sizeBytes: 1000,
      modifiedMs: 1000,
      title: 'Bad Codec',
      artist: 'Unknown',
      album: 'Broken',
      durationMs: 90000,
      dateAddedMs: 1000,
      isMissing: false,
      isUnsupported: true,
    );

    bool detailsTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: MyMuseTheme.dark(),
        home: Scaffold(
          body: Column(
            children: [
              TrackRow(
                track: missingTrack,
                isCurrent: false,
                isPlaying: false,
                onTap: () {},
                onQueueEnd: () {},
                onPlayNext: () {},
                onToggleLike: () {},
                onAddToPlaylist: () {},
                onOpenDetails: () => detailsTapped = true,
                onLocateMissing: () {},
                onRemoveMissing: () {},
              ),
              TrackRow(
                track: unsupportedTrack,
                isCurrent: false,
                isPlaying: false,
                onTap: () {},
                onQueueEnd: () {},
                onPlayNext: () {},
                onToggleLike: () {},
                onAddToPlaylist: () {},
                onOpenDetails: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Unsupported'), findsOneWidget);

    await tester.tap(find.text('Gone Song'));
    expect(detailsTapped, isTrue);

    // Accessible overflow menu exposes Locate file & Remove from library.
    await tester.tap(find.byTooltip('More options for Gone Song'));
    await tester.pumpAndSettle();
    expect(find.text('Locate file'), findsOneWidget);
    expect(find.text('Remove from library'), findsOneWidget);
  });

  testWidgets('Delete playlist confirmation dialog defaults to cancel safely',
      (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: MyMuseTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showConfirmDeletePlaylistDialog(
                  context,
                  'Late Night',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Late Night"?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('Keyboard shortcuts dialog lists all desktop shortcuts',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MyMuseTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showKeyboardShortcutsDialog(context),
              child: const Text('Shortcuts'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Shortcuts'));
    await tester.pumpAndSettle();
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    expect(find.text('Space'), findsOneWidget);
    expect(find.text('Ctrl + F'), findsOneWidget);
    expect(find.text('Q'), findsOneWidget);
    expect(find.text('L'), findsOneWidget);
    expect(find.text('R'), findsOneWidget);
  });
}
