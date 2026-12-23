import 'dart:async';

import 'package:flutter/services.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:just_audio_platform_interface/method_channel_just_audio.dart';

/// Makes files that Windows cannot play visible to just_audio.
///
/// just_audio_windows accepts every load and reports an unreadable file later,
/// as an error on the event stream. just_audio ignores errors there and only
/// looks at the error fields of an event, so the player waited forever.
class WindowsAudioPlatform extends MethodChannelJustAudio {
  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    await super.init(request);
    return _WindowsAudioPlayer(request.id);
  }
}

class _WindowsAudioPlayer extends MethodChannelAudioPlayer {
  _WindowsAudioPlayer(super.id);

  PlaybackEventMessage? _last;

  /// just_audio drops an error equal to the previous one, so each gets a number.
  int _errorCount = 0;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream =>
      super.playbackEventMessageStream.transform(
            StreamTransformer.fromHandlers(
              handleData: (event, sink) => sink.add(_last = event),
              handleError: (error, _, sink) => sink.add(
                PlaybackEventMessage(
                  processingState:
                      _last?.processingState ?? ProcessingStateMessage.loading,
                  updateTime: DateTime.now(),
                  updatePosition: _last?.updatePosition ?? Duration.zero,
                  bufferedPosition: _last?.bufferedPosition ?? Duration.zero,
                  duration: _last?.duration,
                  icyMetadata: null,
                  currentIndex: _last?.currentIndex,
                  androidAudioSessionId: null,
                  errorCode: ++_errorCount,
                  errorMessage:
                      error is PlatformException ? error.message : '$error',
                ),
              ),
            ),
          );
}
