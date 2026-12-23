import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mymuse/models/domain.dart';
import 'package:mymuse/services/audio_handler.dart';
import 'package:mymuse/services/windows_audio_platform.dart';

import 'fake_audio_platform.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  late FakeAudioPlatform platform;
  late MyMuseAudioHandler handler;
  late List<PlaybackNotice> notices;

  setUp(() async {
    platform = FakeAudioPlatform.install();
    handler = MyMuseAudioHandler();
    notices = [];
    handler.noticeStream.listen(notices.add);
    await settle();
  });

  tearDown(() => handler.disposePlayer());

  Future<void> start(List<TrackEntry> queue, {int at = 0}) async {
    unawaited(handler.playQueue(queue, startIndex: at));
    await settle();
  }

  test('starting playback returns without waiting for the song to end', () async {
    await handler
        .playQueue([song(1), song(2)])
        .timeout(const Duration(seconds: 1));
    expect(handler.isPlaying, isTrue);
  });

  test('queue keeps advancing after Next was pressed while paused', () async {
    await start([for (int i = 1; i <= 4; i++) song(i)]);
    await handler.pause();
    unawaited(handler.skipToNext());
    await settle();
    expect(handler.currentTrack!.id, 2);

    platform.player.complete();
    await settle();
    expect(handler.currentTrack!.id, 3);

    unawaited(handler.skipToNext());
    await settle();
    expect(handler.currentTrack!.id, 4);
  });

  test('several broken files in a row are reported and skipped', () async {
    platform.brokenUris.addAll([songUri(2), songUri(3)]);
    await start([for (int i = 1; i <= 4; i++) song(i)]);
    platform.player.complete();
    await settle();
    expect(handler.currentTrack!.id, 4);
    expect(
      [for (final n in notices) if (n.isUnsupported) n.trackId],
      [2, 3],
    );
  });

  test('Windows: a file that only sends an error event is skipped', () async {
    platform.hangingUris.addAll([songUri(2), songUri(3)]);
    await start([for (int i = 1; i <= 4; i++) song(i)]);
    platform.player.complete();
    await settle();
    expect(handler.currentTrack!.id, 4);
    expect([for (final n in notices) n.trackId], [2, 3]);
  }, skip: !Platform.isWindows);

  test('Windows: an error on the event stream becomes an error event', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const main = MethodChannel('com.ryanheise.just_audio.methods');
    const events = EventChannel('com.ryanheise.just_audio.events.x');
    messenger.setMockMethodCallHandler(main, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (_, sink) => sink.error(code: 'x', message: 'bad file'),
      ),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(main, null);
      messenger.setMockStreamHandler(events, null);
    });
    final player = await WindowsAudioPlatform().init(InitRequest(id: 'x'));
    final event = await player.playbackEventMessageStream.first;
    expect((event.errorCode, event.errorMessage), (1, 'bad file'));
  });

  test('a song replaced while loading is not reported as unsupported', () async {
    final slow = platform.slowUris[songUri(1)] = Completer<void>();
    await start([song(1), song(2), song(3)]);
    unawaited(handler.skipToQueueItem(2));
    await settle();
    slow.complete();
    await settle();
    expect(handler.currentTrack!.id, 3);
    expect(notices, isEmpty);
  });

  test('queue end stops at the start of the last song', () async {
    await start([song(1), song(2)], at: 1);
    platform.player.complete();
    await settle();
    expect(handler.isPlaying, isFalse);
    expect(handler.currentTrack!.id, 2);
    expect(handler.position, Duration.zero);
  });

  test('Previous does not wrap to the queue end unless repeat all is on', () async {
    final missing = song(1).copyWith(isMissing: true);
    await start([missing, song(2), song(3)], at: 1);
    await handler.skipToPrevious();
    expect(handler.currentTrack!.id, 2);

    await handler.setRepeatOption(RepeatModeOption.all);
    unawaited(handler.skipToPrevious());
    await settle();
    expect(handler.currentTrack!.id, 3);
  });
}
