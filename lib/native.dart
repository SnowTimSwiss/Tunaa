import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum MicPermission { granted, denied, blocked }

/// Everything Tunaa needs from the phone: microphone, tone playback and a few
/// saved settings. Implemented in MainActivity.kt and TunaaNative.swift.
abstract class Native {
  /// Called when the system took the microphone away and it must be reopened.
  void Function()? onMicLost;

  Future<MicPermission> micStatus();
  Future<MicPermission> requestMic();

  /// Starts the microphone and returns its sample rate, or null on failure.
  Future<double?> start(void Function(Float32List) onAudio);
  Future<void> stop();

  /// Plays mono 16-bit audio. The microphone stays off meanwhile.
  Future<void> play(Int16List samples, int sampleRate);
  Future<void> stopPlaying();
  Future<void> openSettings();

  /// Opens a web page or a mail in another app. False if there is none.
  Future<bool> openLink(String url);
  Future<Map<String, Object?>> load();
  Future<void> save(String key, String value);
}

class DeviceNative extends Native {
  DeviceNative() {
    _calls.setMethodCallHandler((call) async {
      if (call.method == 'microphoneLost') onMicLost?.call();
    });
  }

  static const _calls = MethodChannel('tunaa/native');
  static const _audio = BasicMessageChannel<ByteData?>('tunaa/audio', BinaryCodec());

  static MicPermission _permission(String? s) => switch (s) {
    'granted' => MicPermission.granted,
    'blocked' => MicPermission.blocked,
    _ => MicPermission.denied,
  };

  @override
  Future<MicPermission> micStatus() async => _permission(await _calls.invokeMethod<String>('micStatus'));

  @override
  Future<MicPermission> requestMic() async => _permission(await _calls.invokeMethod<String>('requestMic'));

  @override
  Future<double?> start(void Function(Float32List) onAudio) async {
    _audio.setMessageHandler((data) async {
      if (data != null && data.lengthInBytes >= 4) {
        // Float views need an aligned start, which the engine does not promise.
        final aligned = data.offsetInBytes % 4 == 0
            ? data
            : ByteData.sublistView(
                Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)),
              );
        onAudio(aligned.buffer.asFloat32List(aligned.offsetInBytes, aligned.lengthInBytes ~/ 4));
      }
      return null;
    });
    try {
      return await _calls.invokeMethod<double>('start');
    } on PlatformException catch (e) {
      debugPrint('Microphone failed: ${e.message}');
      return null;
    }
  }

  @override
  Future<void> stop() async {
    _audio.setMessageHandler(null);
    await _calls.invokeMethod<void>('stop');
  }

  @override
  Future<void> play(Int16List samples, int sampleRate) => _calls.invokeMethod<void>('play', {
    'samples': samples.buffer.asUint8List(samples.offsetInBytes, samples.lengthInBytes),
    'rate': sampleRate,
  });

  @override
  Future<void> stopPlaying() => _calls.invokeMethod<void>('stopPlaying');

  @override
  Future<void> openSettings() => _calls.invokeMethod<void>('openSettings');

  @override
  Future<bool> openLink(String url) async => await _calls.invokeMethod<bool>('openLink', url) ?? false;

  @override
  Future<Map<String, Object?>> load() async =>
      await _calls.invokeMapMethod<String, Object?>('load') ?? const {};

  @override
  Future<void> save(String key, String value) =>
      _calls.invokeMethod<void>('save', {'key': key, 'value': value});
}
