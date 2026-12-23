import 'dart:io';

import 'package:just_audio/just_audio.dart';

/// Uses PulseAudio's WAV player on Linux and the native audio plugin on Android.
class VoiceAudioPlayer {
  AudioPlayer? _mobile;
  Process? _linux;

  Future<void> play(String path, {bool isAsset = false}) async {
    if (Platform.isLinux) {
      if (isAsset) {
        throw UnsupportedError('Voice replies must be generated WAV files');
      }
      final process = await Process.start('paplay', [path]);
      _linux = process;
      final error = process.stderr.transform(systemEncoding.decoder).join();
      final output = process.stdout.drain<void>();
      final code = await process.exitCode;
      await output;
      final message = await error;
      if (identical(_linux, process)) {
        _linux = null;
        if (code != 0) throw StateError('Could not play voice reply: $message');
      }
      return;
    }
    final player = _mobile ??= AudioPlayer();
    if (isAsset) {
      await player.setAsset(path);
    } else {
      await player.setFilePath(path);
    }
    await player.play();
  }

  Future<void> stop() async {
    final process = _linux;
    _linux = null;
    process?.kill();
    await _mobile?.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _mobile?.dispose();
  }
}
