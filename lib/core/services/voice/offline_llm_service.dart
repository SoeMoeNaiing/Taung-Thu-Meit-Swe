import 'dart:async';

import 'package:llamadart/llamadart.dart';

import 'farming_assistant_prompt.dart';
import 'gemma_engine_service.dart';

/// Local GGUF generation using bundled native runtimes on Linux and Android.
/// It delegates to [GemmaEngineService] so voice text and vision detection
/// share one loaded Gemma engine and projector.
class OfflineLlmService {
  OfflineLlmService._() : _engineService = GemmaEngineService.instance;

  OfflineLlmService.forTesting(this._engineService);

  static final OfflineLlmService instance = OfflineLlmService._();
  static const String modelKey = GemmaEngineService.modelKey;

  final GemmaEngineService _engineService;
  bool get isInitialized => _engineService.isLoaded;

  Future<void> initialize({int nGpuLayers = 0}) async {
    await _engineService.ensureLoaded();
  }

  Future<String> generate({
    required String prompt,
    required bool isBurmese,
    int maxTokens = 256,
    List<(String, String)> history = const [],
  }) async {
    await initialize();
    final completion = await _engineService.complete(
      messages: [
        LlamaChatMessage.fromText(
          role: LlamaChatRole.system,
          text: farmingAssistantPrompt(isBurmese: isBurmese),
        ),
        ...history.expand(
          (turn) => [
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: turn.$1),
            LlamaChatMessage.fromText(
              role: LlamaChatRole.assistant,
              text: turn.$2,
            ),
          ],
        ),
        LlamaChatMessage.fromText(role: LlamaChatRole.user, text: prompt),
      ],
      maxTokens: maxTokens,
      temperature: 0.3,
      enableThinking: false,
    );
    final answer = completion.text.trim();
    if (answer.isEmpty) {
      throw StateError(
        'The language model returned no answer. Please try again.',
      );
    }
    return answer;
  }

  void dispose() {
    unawaited(_engineService.dispose());
  }
}
