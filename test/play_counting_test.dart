import 'package:flutter_test/flutter_test.dart';
import 'package:mymuse/data/stats_repository.dart';

void main() {
  group('PlaySessionTracker', () {
    test('counts a long track only after 30 seconds of actual playback', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 1,
        trackDuration: const Duration(minutes: 3),
        now: DateTime(2026, 12, 21, 10, 0),
      );

      for (int sec = 1; sec <= 29; sec++) {
        tracker.onPositionUpdate(
          position: Duration(seconds: sec),
          isPlaying: true,
        );
      }
      expect(tracker.accumulated, const Duration(seconds: 29));
      expect(tracker.counted, isFalse);

      tracker.onPositionUpdate(
        position: const Duration(seconds: 30),
        isPlaying: true,
      );
      expect(tracker.accumulated, const Duration(seconds: 30));
      expect(tracker.counted, isTrue);
    });

    test('counts a shorter track (< 30s) when it completes after real listening', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 2,
        trackDuration: const Duration(seconds: 8),
        now: DateTime(2026, 12, 21, 10, 5),
      );

      for (int sec = 1; sec <= 8; sec++) {
        tracker.onPositionUpdate(
          position: Duration(seconds: sec),
          isPlaying: true,
        );
      }
      expect(tracker.counted, isFalse);

      tracker.onTrackCompleted();
      expect(tracker.counted, isTrue);
      expect(tracker.accumulated, const Duration(seconds: 8));
    });

    test('does not count a shorter track when user seeks straight to the end', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 3,
        trackDuration: const Duration(seconds: 8),
        now: DateTime(2026, 12, 21, 10, 10),
      );

      tracker.onSeek(const Duration(seconds: 8));
      tracker.onPositionUpdate(
        position: const Duration(seconds: 8),
        isPlaying: true,
      );
      tracker.onTrackCompleted();

      expect(tracker.accumulated, Duration.zero);
      expect(tracker.counted, isFalse);
    });

    test('seeking forward on a long track does not credit skipped time', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 4,
        trackDuration: const Duration(seconds: 90),
        now: DateTime(2026, 12, 21, 10, 15),
      );

      // Listen 15 seconds
      for (int sec = 1; sec <= 15; sec++) {
        tracker.onPositionUpdate(
          position: Duration(seconds: sec),
          isPlaying: true,
        );
      }
      // Seek forward to 50s (explicit seek hook)
      tracker.onSeek(const Duration(seconds: 50));
      tracker.onPositionUpdate(
        position: const Duration(seconds: 50),
        isPlaying: true,
      );
      // Listen 10 more seconds
      for (int sec = 51; sec <= 60; sec++) {
        tracker.onPositionUpdate(
          position: Duration(seconds: sec),
          isPlaying: true,
        );
      }
      tracker.onTrackCompleted();

      expect(tracker.accumulated, const Duration(seconds: 25));
      expect(tracker.counted, isFalse);
    });

    test('large forward jump without explicit seek hook is still ignored', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 5,
        trackDuration: const Duration(seconds: 120),
        now: DateTime(2026, 12, 21, 10, 20),
      );

      tracker.onPositionUpdate(position: const Duration(seconds: 1), isPlaying: true);
      tracker.onPositionUpdate(position: const Duration(seconds: 45), isPlaying: true);
      expect(tracker.accumulated, const Duration(seconds: 1));
      expect(tracker.counted, isFalse);
    });

    test('pause resets reference position so paused duration is never counted', () {
      final tracker = PlaySessionTracker();
      tracker.startTrack(
        trackId: 6,
        trackDuration: const Duration(seconds: 60),
        now: DateTime(2026, 12, 21, 10, 25),
      );

      tracker.onPositionUpdate(position: const Duration(seconds: 1), isPlaying: true);
      tracker.onPaused();
      tracker.onPositionUpdate(position: const Duration(seconds: 20), isPlaying: false);
      tracker.onPositionUpdate(position: const Duration(seconds: 21), isPlaying: true);

      expect(tracker.accumulated, const Duration(seconds: 2));
      expect(tracker.counted, isFalse);
    });
  });
}
