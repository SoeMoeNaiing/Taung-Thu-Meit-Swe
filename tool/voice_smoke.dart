// Device smoke test: flutter run -d <device> -t tool/voice_smoke.dart
// Uses the same model cache and background runtime as the real mic flow.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:taung_thu_meit_swe/core/services/voice/nara_runtime.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_llm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier<String>('Testing Nara voice models...');
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder(
            valueListenable: status,
            builder: (_, text, _) => Text(text, textAlign: TextAlign.center),
          ),
        ),
      ),
    ),
  );
  final results = <String, dynamic>{};
  final temp = await getTemporaryDirectory();
  final report = File(p.join(temp.path, 'nara_smoke.json'));
  try {
    final manager = OfflineModelManager.instance;
    final runtime = NaraRuntime.instance;
    await runtime.check();
    await runtime.request({
      'operation': 'initialize_tts',
      'directory': await manager.getModelDirectory('nara-mini-v1'),
    });
    await runtime.request({
      'operation': 'initialize_asr',
      'directory': await manager.getModelDirectory('nara-sar'),
    });
    for (final (language, text) in [
      ('my', 'မင်္ဂလာပါ။ စပါးပင် ရေသွင်းပါ။'),
      ('en', 'Hello. Water the rice plants.'),
    ]) {
      status.value = 'Generating $language speech...';
      final output = p.join(temp.path, 'nara_smoke_$language.wav');
      final watch = Stopwatch()..start();
      await runtime.request({
        'operation': 'synthesize',
        'text': text,
        'output': output,
      });
      final bytes = await File(output).readAsBytes();
      if (bytes.length < 4800 || bytes.skip(44).every((b) => b == 0)) {
        throw StateError('TTS produced no speech');
      }
      final result = <String, dynamic>{
        'wav': output,
        'bytes': bytes.length,
        'tts_ms': watch.elapsedMilliseconds,
      };
      status.value = 'Recognizing $language speech...';
      watch.reset();
      final transcript = await runtime.request({
        'operation': 'transcribe',
        'path': output,
      });
      result.addAll({
        'transcript': transcript['text'],
        'asr_ms': watch.elapsedMilliseconds,
      });
      results[language] = result;
      debugPrint('NARA_SMOKE ${jsonEncode(result)}');
    }
    const full = bool.fromEnvironment('NARA_SMOKE_FULL', defaultValue: true);
    if (full) {
      status.value = 'Testing offline language model...';
      final llm = OfflineLlmService.instance;
      await llm.initialize();
      final answer = await llm.generate(
        prompt: 'How do I water rice plants?',
        isBurmese: false,
        maxTokens: 40,
      );
      results['answer'] = answer;
    }
    results['passed'] = true;
    status.value =
        'Offline Nara speech tests passed.\n${results['my']}\n${results['en']}';
  } catch (error, stack) {
    results['passed'] = false;
    results['error'] = error.toString();
    status.value = 'Nara test failed: $error';
    debugPrint('NARA_SMOKE_FAILED $error\n$stack');
  } finally {
    await report.writeAsString(jsonEncode(results));
    debugPrint('NARA_SMOKE_REPORT ${report.path} ${jsonEncode(results)}');
    NaraRuntime.instance.dispose();
    OfflineLlmService.instance.dispose();
  }
}
