import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mymuse/models/domain.dart';

/// Stands in for the native player. Like on Android, a play request completes
/// only when playback pauses or reaches the end.
class FakeAudioPlatform extends JustAudioPlatform {
  final Set<String> brokenUris = {};

  /// Like WindowsAudioPlatform: only an error event, the load never finishes.
  final Set<String> hangingUris = {};
  final Map<String, Completer<void>> slowUris = {};
  final List<String> loadedUris = [];
  late FakeAudioPlayer player;

  static FakeAudioPlatform install() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.audio_session'),
      (_) async => null,
    );
    final platform = FakeAudioPlatform();
    JustAudioPlatform.instance = platform;
    return platform;
  }

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async =>
      player = FakeAudioPlayer(request.id, this);

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async =>
      DisposePlayerResponse();
}

class FakeAudioPlayer extends AudioPlayerPlatform {
  FakeAudioPlayer(super.id, this.platform);

  final FakeAudioPlatform platform;
  final _events = StreamController<PlaybackEventMessage>.broadcast();
  Completer<void>? _playing;
  int _errorCount = 0;
  static const _duration = Duration(seconds: 5);

  void _emit(
    ProcessingStateMessage state,
    Duration position, {
    int? errorCode,
  }) =>
      _events.add(
        PlaybackEventMessage(
          processingState: state,
          updateTime: DateTime.now(),
          updatePosition: position,
          bufferedPosition: position,
          duration: _duration,
          icyMetadata: null,
          currentIndex: 0,
          androidAudioSessionId: null,
          errorCode: errorCode,
        ),
      );

  void _endPlayRequest() {
    _playing?.complete();
    _playing = null;
  }

  /// The current track reaches its natural end.
  void complete() {
    _emit(ProcessingStateMessage.completed, _duration);
    _endPlayRequest();
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final list = request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    final uri = (list.children.single as UriAudioSourceMessage).uri;
    await platform.slowUris[uri]?.future;
    if (platform.hangingUris.contains(uri)) {
      _emit(
        ProcessingStateMessage.loading,
        Duration.zero,
        errorCode: ++_errorCount,
      );
      return Completer<LoadResponse>().future;
    }
    if (platform.brokenUris.contains(uri)) {
      throw PlatformException(code: '1', message: 'broken file');
    }
    platform.loadedUris.add(uri);
    _emit(
      ProcessingStateMessage.ready,
      request.initialPosition ?? Duration.zero,
    );
    return LoadResponse(duration: _duration);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    await (_playing ??= Completer<void>()).future;
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    _endPlayRequest();
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    _emit(ProcessingStateMessage.ready, request.position ?? Duration.zero);
    return SeekResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest request,
  ) async =>
      SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async =>
      SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) async =>
      SetShuffleOrderResponse();
  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async =>
      SetAndroidAudioAttributesResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();
}

String songUri(int id) => 'content://media/song/$id';

ScannedAudioFile scannedSong(int id, {String artist = 'Artist'}) =>
    ScannedAudioFile(
      sourceUri: songUri(id),
      sizeBytes: 1000 + id,
      modifiedMs: 1,
      title: 'Song $id with a fairly long title that has to be cut off',
      artist: artist,
      album: 'Album',
      durationMs: 5000,
      dateAddedMs: 1,
    );

TrackEntry song(int id) => TrackEntry(
      id: id,
      sourceUri: songUri(id),
      sizeBytes: 1,
      modifiedMs: 1,
      title: 'Song $id',
      artist: 'Artist',
      album: 'Album',
      durationMs: 5000,
      dateAddedMs: 1,
      isMissing: false,
    );
