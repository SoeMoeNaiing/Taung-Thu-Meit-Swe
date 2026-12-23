// Physical-device check with the full offline speech pipeline resident.
// flutter run -d <device> -t tool/llm_device_eval.dart --no-resident
// Reports in the application cache as llm_quality_device.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_llm_service.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_voice_pipeline.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier<String>(
    'Checking the offline language model...',
  );
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder<String>(
            valueListenable: status,
            builder: (_, value, _) => Text(value, textAlign: TextAlign.center),
          ),
        ),
      ),
    ),
  );
  final pipeline = OfflineVoicePipeline.instance;
  final report = File(
    p.join((await getTemporaryDirectory()).path, 'llm_quality_device.json'),
  );
  final results = <Map<String, Object>>[];
  final data = <String, Object>{
    'model': OfflineLlmService.modelKey,
    'complete': false,
    'results': results,
  };
  Future<void> save() => report.writeAsString(jsonEncode(data));
  try {
    await save();
    await pipeline.initialize().drain<void>();
    // Touch the TTS weights before evaluating memory use with the LLM loaded.
    await pipeline.tts.synthesize(text: 'မင်္ဂလာပါ။', locale: 'my-MM');
    for (final (question, burmese) in [
      ('စပါးရွက်တွေ ဝါနေတယ်။ ဘာလုပ်ရမလဲ။', true),
      ('မနက်ဖြန် မိုးရွာမလား။', true),
      ('My rice leaves are yellow. What should I spray?', false),
    ]) {
      status.value = 'Testing: $question';
      final watch = Stopwatch()..start();
      final answer = await pipeline.llm.generate(
        prompt: question,
        isBurmese: burmese,
      );
      results.add({
        'question': question,
        'answer': answer,
        'elapsed_ms': watch.elapsedMilliseconds,
      });
      await save();
    }
    data['complete'] = true;
    status.value = 'Offline model check finished.\n${results.last['answer']}';
  } catch (error, stack) {
    data['error'] = error.toString();
    status.value = 'Offline model check failed: $error';
    debugPrint('LLM_DEVICE_EVAL_FAILED $error\n$stack');
  } finally {
    await save();
    debugPrint('LLM_DEVICE_EVAL_REPORT ${report.path} ${jsonEncode(data)}');
    pipeline.dispose();
  }
}
