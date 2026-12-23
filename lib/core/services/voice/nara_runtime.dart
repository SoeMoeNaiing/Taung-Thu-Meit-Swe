import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:piper_phonemize/piper_phonemize.dart' as piper;

import 'nara_native_engine.dart';

/// Serializes native inference on a persistent worker isolate on Linux/Android.
class NaraRuntime {
  NaraRuntime._();
  static final instance = NaraRuntime._();
  Isolate? _worker;
  SendPort? _commands;
  ReceivePort? _port;
  StreamIterator<dynamic>? _responses;
  Future<void> _queue = Future.value();
  String? _espeakDirectory;

  Future<Map<String, dynamic>> request(Map<String, dynamic> message) {
    final completion = Completer<Map<String, dynamic>>();
    _queue = _queue.then((_) async {
      try {
        await _start();
        final payload = Map<String, dynamic>.of(message);
        if (message['operation'] == 'initialize_tts') {
          payload['frontend_json'] = await rootBundle.loadString(
            'assets/voice/frontend.json',
          );
          payload['espeak_directory'] = _espeakDirectory ??= await piper
              .extractEspeakNgData();
        }
        _commands!.send(payload);
        final next = await _responses!.moveNext().timeout(
          const Duration(minutes: 5),
        );
        if (!next || _responses!.current == null) {
          throw StateError('Voice worker stopped. Retry initialization.');
        }
        final response = _responses!.current as Map<String, dynamic>;
        if (response['error'] != null) {
          throw StateError(response['error'] as String);
        }
        completion.complete(response['result'] as Map<String, dynamic>);
      } catch (error, stack) {
        if (error is TimeoutException) dispose();
        completion.completeError(error, stack);
      }
    });
    return completion.future;
  }

  Future<void> check() async {
    await request({'operation': 'check'});
  }

  Future<void> _start() async {
    if (_worker != null) return;
    if (!Platform.isLinux && !Platform.isAndroid) {
      throw UnsupportedError(
        'Offline Nara voice currently supports Linux and Android.',
      );
    }
    final port = ReceivePort();
    _port = port;
    _responses = StreamIterator(port);
    _worker = await Isolate.spawn(
      naraWorkerMain,
      port.sendPort,
      onExit: port.sendPort,
    );
    if (!await _responses!.moveNext().timeout(const Duration(seconds: 30))) {
      dispose();
      throw StateError('Could not start the voice worker');
    }
    _commands = _responses!.current as SendPort;
  }

  void dispose() {
    _worker?.kill(priority: Isolate.immediate);
    _responses?.cancel();
    _port?.close();
    _worker = null;
    _commands = null;
    _responses = null;
    _port = null;
  }
}
