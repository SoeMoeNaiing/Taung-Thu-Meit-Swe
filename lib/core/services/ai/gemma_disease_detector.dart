import 'dart:io';

import '../voice/gemma_engine_service.dart';
import 'detection_outcome.dart';
import 'disease_detector.dart';
import 'gemma_vision_service.dart';
import 'plant_doctor_prompt.dart';

/// Offline disease detector backed by the downloaded Gemma 3 4B model and its
/// vision projector. No API key or network access is required.
class GemmaVisionDiseaseDetector implements DiseaseDetector {
  GemmaVisionDiseaseDetector(
    this._vision, {
    this.maxTokens = OfflineGemmaVisionService.defaultMaxTokens,
  });

  static const String model = GemmaEngineService.modelKey;
  static const int _maxBytes = 15 * 1024 * 1024;
  static const Set<String> _expectedKeys = {
    'plant',
    'isHealthy',
    'disease',
    'confidence',
    'symptoms',
    'treatment',
    'prevention',
    'medications',
  };

  final GemmaVisionService _vision;
  final int maxTokens;

  @override
  Future<DetectionOutcome> detect(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      return DetectionOutcome.failure(
        error: 'Image not found: $imagePath',
        errorCode: GemmaVisionError.imageInvalid.name,
      );
    }
    final length = await file.length();
    if (length == 0) {
      return DetectionOutcome.failure(
        error: 'Image is empty: $imagePath',
        errorCode: GemmaVisionError.imageInvalid.name,
      );
    }
    if (length > _maxBytes) {
      return DetectionOutcome.failure(
        error:
            'Image too large (${(length / 1024 / 1024).toStringAsFixed(1)} MB)',
        errorCode: GemmaVisionError.imageInvalid.name,
      );
    }

    GemmaVisionResponse response;
    try {
      response = await _vision.analyzeImage(
        imagePath: imagePath,
        prompt: kPlantDoctorPrompt,
        maxTokens: maxTokens,
      );
    } on GemmaVisionException catch (e) {
      return DetectionOutcome.failure(error: e.message, errorCode: e.code);
    } catch (e) {
      return DetectionOutcome.failure(
        error: 'Offline image analysis failed: $e',
        errorCode: GemmaVisionError.generationFailed.name,
      );
    }

    final content = response.text;
    if (content.trim().isEmpty) {
      return DetectionOutcome.failure(
        error: 'The offline model returned an empty answer.',
        errorCode: GemmaVisionError.emptyResponse.name,
        finishReason: response.finishReason,
        promptTokens: response.promptTokens,
        completionTokens: response.completionTokens,
      );
    }

    Map<String, dynamic>? parsed;
    String? parseError;
    try {
      final candidate = extractPlantDoctorJson(content);
      if (candidate.keys.any(_expectedKeys.contains)) {
        parsed = candidate;
      } else {
        parseError = 'No plant-doctor fields found';
      }
    } catch (e) {
      parseError = e.toString();
    }

    if (parsed == null) {
      return DetectionOutcome.failure(
        error: parseError ?? 'Could not parse JSON',
        errorCode: GemmaVisionError.invalidJson.name,
        rawContent: content,
        finishReason: response.finishReason,
        promptTokens: response.promptTokens,
        completionTokens: response.completionTokens,
      );
    }

    return DetectionOutcome.success(
      detection: DiseaseDetection.fromModelJson(
        parsed,
        model: model,
        rawResponse: content,
      ),
      finishReason: response.finishReason,
      promptTokens: response.promptTokens,
      completionTokens: response.completionTokens,
      rawContent: content,
    );
  }
}
