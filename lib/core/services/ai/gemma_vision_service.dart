import 'package:llamadart/llamadart.dart';

import '../voice/gemma_engine_service.dart';
import '../voice/offline_model_manager.dart';

/// Stable failure codes for offline Gemma image analysis. They are stored in
/// [DetectionOutcome.errorCode] so screens can localize user-facing messages
/// while logs keep the detailed error text.
enum GemmaVisionError {
  modelUnavailable,
  projectorMissing,
  visionUnsupported,
  imageInvalid,
  emptyResponse,
  invalidJson,
  generationFailed,
}

class GemmaVisionException implements Exception {
  const GemmaVisionException(this.error, this.message, {this.cause});

  final GemmaVisionError error;
  final String message;
  final Object? cause;

  String get code => error.name;

  @override
  String toString() => message;
}

class GemmaVisionResponse {
  const GemmaVisionResponse({
    required this.text,
    this.finishReason,
    this.promptTokens,
    this.completionTokens,
  });

  final String text;
  final String? finishReason;
  final int? promptTokens;
  final int? completionTokens;
}

abstract class GemmaVisionService {
  Future<GemmaVisionResponse> analyzeImage({
    required String imagePath,
    required String prompt,
    int maxTokens,
  });
}

/// Runs image prompts on the shared local Gemma 3 4B engine + projector.
/// Model files are resolved through [OfflineModelManager] and never downloaded
/// implicitly from the scan screen.
class OfflineGemmaVisionService implements GemmaVisionService {
  OfflineGemmaVisionService({
    OfflineModelManager? modelManager,
    GemmaEngineService? engineService,
  }) : _modelManager = modelManager ?? OfflineModelManager.instance,
       _engineService = engineService ?? GemmaEngineService.instance;

  static const int defaultMaxTokens = 1200;

  final OfflineModelManager _modelManager;
  final GemmaEngineService _engineService;

  @override
  Future<GemmaVisionResponse> analyzeImage({
    required String imagePath,
    required String prompt,
    int maxTokens = defaultMaxTokens,
  }) async {
    ModelAvailability availability;
    try {
      availability = await _modelManager.modelAvailability(
        GemmaEngineService.modelKey,
      );
    } catch (e) {
      throw GemmaVisionException(
        GemmaVisionError.modelUnavailable,
        'Could not check the offline Gemma model files: $e',
        cause: e,
      );
    }
    if (!availability.modelReady) {
      throw const GemmaVisionException(
        GemmaVisionError.modelUnavailable,
        'Offline Gemma model is not downloaded. Download the offline AI models in the app and try again.',
      );
    }
    if (!availability.projectorReady) {
      throw const GemmaVisionException(
        GemmaVisionError.projectorMissing,
        'Offline Gemma vision projector is missing. Download the offline AI models in the app and try again.',
      );
    }

    try {
      final caps = await _engineService.capabilities();
      if (!caps.isSupported) {
        throw GemmaVisionException(
          GemmaVisionError.generationFailed,
          'Offline Gemma engine is unavailable: '
          '${caps.unsupportedReason ?? 'unsupported runtime'}.',
        );
      }
      if (!caps.supportsVision) {
        throw const GemmaVisionException(
          GemmaVisionError.visionUnsupported,
          'Offline image analysis is not supported by this runtime.',
        );
      }
      final result = await _engineService.complete(
        messages: [
          LlamaChatMessage.withContent(
            role: LlamaChatRole.user,
            content: [
              LlamaTextContent(prompt),
              LlamaImageContent(path: imagePath),
            ],
          ),
        ],
        maxTokens: maxTokens,
        temperature: 0.1,
        enableThinking: false,
      );
      return GemmaVisionResponse(
        text: result.text,
        finishReason: result.finishReason,
        promptTokens: result.promptTokens,
        completionTokens: result.completionTokens,
      );
    } on GemmaVisionException {
      rethrow;
    } catch (e) {
      throw GemmaVisionException(
        GemmaVisionError.generationFailed,
        'Offline image analysis failed: $e',
        cause: e,
      );
    }
  }
}
