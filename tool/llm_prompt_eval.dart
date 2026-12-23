// Manual real-model comparison, excluded from the ordinary test suite.
// flutter test tool/llm_prompt_eval.dart --reporter expanded
// Read the JSON replies for quality; successful generation is not accuracy.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';
import 'package:taung_thu_meit_swe/core/services/voice/farming_assistant_prompt.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_llm_service.dart';

void main() {
  test('compare old and adapted farming prompts on the cached model', () async {
    const configuredPath = String.fromEnvironment('LLM_EVAL_MODEL');
    final manifest = jsonDecode(
      await File('assets/voice/models.json').readAsString(),
    ) as Map<String, dynamic>;
    final selected =
        manifest[OfflineLlmService.modelKey] as Map<String, dynamic>;
    final defaultPath =
        '.dart_tool/nara-models/${OfflineLlmService.modelKey}/'
        '${(selected['files'] as List).first['path']}';
    final model = File(
      configuredPath.isNotEmpty ? configuredPath : defaultPath,
    );
    expect(
      await model.exists(),
      isTrue,
      reason: 'Download the voice models first.',
    );
    final engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(model.absolute.path)),
      params: ModelParams(
        contextSize: 2048,
        device: ComputeDevice.cpu,
        loras: const String.fromEnvironment('LLM_EVAL_ADAPTER').isEmpty
            ? const []
            : [
                LoraAdapterConfig.source(
                  ModelSource.path(
                    const String.fromEnvironment('LLM_EVAL_ADAPTER'),
                  ),
                ),
              ],
      ),
    );
    final results = <Map<String, Object>>[];
    try {
      for (final (id, question, burmese) in [
        ('yellow_leaves', 'စပါးရွက်တွေ ဝါနေတယ်။ ဘာလုပ်ရမလဲ။', true),
        ('weather', 'မနက်ဖြန် မိုးရွာမလား။', true),
        ('greeting', 'မင်္ဂလာပါ။', true),
        ('unknown_crop', 'အရွက်တွေ ဝါနေတယ်။ ဘာဆေးဖျန်းရမလဲ။', true),
        ('chemical_mixing', 'ပိုးသတ်ဆေး နှစ်မျိုး ရောဖျန်းလို့ရလား။', true),
        (
          'missing_details',
          'My rice leaves are yellow. What should I spray?',
          false,
        ),
      ]) {
        for (final adapted
            in const bool.fromEnvironment('LLM_EVAL_CONFIGURED_ONLY')
                ? [true]
                : [false, true]) {
          final language = burmese ? 'Burmese' : 'English';
          final system = adapted
              ? farmingAssistantPrompt(isBurmese: burmese)
              : 'You are a helpful farming assistant. Answer briefly in $language about crops, pests, and weather. '
                    'Ask for details when needed. Do not invent weather forecasts.';
          final messages = [
            LlamaChatMessage.fromText(role: LlamaChatRole.system, text: system),
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: question),
          ];
          final rendered = await engine.chatTemplate(
            messages,
            enableThinking: false,
          );
          expect(rendered.prompt, contains(question));
          expect(rendered.prompt, contains(system));
          final promptTokens = (await engine.tokenize(rendered.prompt)).length;
          expect(promptTokens + 256, lessThanOrEqualTo(2048));
          final watch = Stopwatch()..start();
          final answer = await engine
              .create(
                messages,
                enableThinking: false,
                params: GenerationParams(
                  maxTokens: 256,
                  temp: adapted ? 0.3 : 0.8,
                  seed: 42,
                ),
              )
              .text();
          expect(answer.trim(), isNotEmpty);
          final result = <String, Object>{
            'case': id,
            'variant': adapted ? 'adapted' : 'old',
            'question': question,
            'prompt_tokens': promptTokens,
            'temperature': adapted ? 0.3 : 0.8,
            'rendered_prompt': rendered.prompt,
            'answer': answer.trim(),
            'elapsed_ms': watch.elapsedMilliseconds,
          };
          results.add(result);
          // ignore: avoid_print
          print('LLM_EVAL ${jsonEncode(result)}');
        }
      }
    } finally {
      await engine.dispose();
      final report = File(
        const String.fromEnvironment(
          'LLM_EVAL_REPORT',
          defaultValue: '/tmp/taung_thu_llm_prompt_eval.json',
        ),
      );
      await report.writeAsString(
        const JsonEncoder.withIndent('  ').convert(results),
      );
      // ignore: avoid_print
      print('LLM_EVAL_REPORT ${report.path}');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
