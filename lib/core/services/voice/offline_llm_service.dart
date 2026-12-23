import 'package:llamadart/llamadart.dart';

import 'farming_assistant_prompt.dart';
import 'offline_model_manager.dart';

/// Local GGUF generation using bundled native runtimes on Linux and Android.
class OfflineLlmService {
  OfflineLlmService._();
  static final instance = OfflineLlmService._();
  static const modelKey = 'gemma-3-4b-it-q4';
  LlamaEngine? _engine;
  bool get isInitialized => _engine != null;

  Future<void> initialize({int nGpuLayers = 0}) async {
    if (_engine != null) return;
    final path = await OfflineModelManager.instance.getModelPath(modelKey);
    _engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(path)),
      params: const ModelParams(contextSize: 2048, device: ComputeDevice.cpu),
    );
  }

  Future<String> generate({
    required String prompt,
    required bool isBurmese,
    int maxTokens = 256,
    List<(String, String)> history = const [],
  }) async {
    if (_engine == null) await initialize();
    final answer = await _engine!
        .create(
          [
            LlamaChatMessage.fromText(
              role: LlamaChatRole.system,
              text: farmingAssistantPrompt(isBurmese: isBurmese),
            ),
            ...history.expand(
              (turn) => [
                LlamaChatMessage.fromText(
                  role: LlamaChatRole.user,
                  text: turn.$1,
                ),
                LlamaChatMessage.fromText(
                  role: LlamaChatRole.assistant,
                  text: turn.$2,
                ),
              ],
            ),
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: prompt),
          ],
          enableThinking: false,
          params: GenerationParams(maxTokens: maxTokens, temp: 0.3),
        )
        .text();
    if (answer.trim().isEmpty) {
      throw StateError(
        'The language model returned no answer. Please try again.',
      );
    }
    return answer.trim();
  }

  void dispose() {
    _engine?.dispose();
    _engine = null;
  }
}
