// Manual real-model offline vision smoke, excluded from the ordinary test
// suite. Requires the Gemma 3 4B text model + projector in the model cache:
//
//   flutter test tool/vision_smoke.dart --reporter expanded
//
// Optional image override:
//   VISION_SMOKE_IMAGE=/path/to/leaf.jpg flutter test tool/vision_smoke.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/gemma_disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/ai/gemma_vision_service.dart';
import 'package:taung_thu_meit_swe/core/services/voice/gemma_engine_service.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offline Gemma vision loads the projector and analyzes a real image', () async {
    final imagePath =
        Platform.environment['VISION_SMOKE_IMAGE'] ?? 'assets/farmer.png';
    final image = File(imagePath);
    expect(
      await image.exists(),
      isTrue,
      reason: 'Set VISION_SMOKE_IMAGE to an existing local image.',
    );

    final availability = await OfflineModelManager.instance.modelAvailability(
      GemmaEngineService.modelKey,
    );
    // ignore: avoid_print
    print(
      'VISION_SMOKE_AVAILABILITY ${jsonEncode({'modelPath': availability.modelPath, 'modelReady': availability.modelReady, 'projectorPath': availability.projectorPath, 'projectorReady': availability.projectorReady})}',
    );
    expect(availability.modelReady, isTrue);
    expect(availability.projectorReady, isTrue);

    final caps = await GemmaEngineService.instance.capabilities();
    // ignore: avoid_print
    print(
      'VISION_SMOKE_CAPABILITIES ${jsonEncode({'isSupported': caps.isSupported, 'supportsVision': caps.supportsVision, 'unsupportedReason': caps.unsupportedReason})}',
    );
    expect(caps.isSupported, isTrue);
    expect(caps.supportsVision, isTrue);

    final detector = GemmaVisionDiseaseDetector(OfflineGemmaVisionService());
    final watch = Stopwatch()..start();
    try {
      final outcome = await detector.detect(image.absolute.path);
      final report = <String, Object?>{
        'image': image.absolute.path,
        'elapsed_ms': watch.elapsedMilliseconds,
        'success': outcome.success,
        'errorCode': outcome.errorCode,
        'error': outcome.error,
        'finishReason': outcome.finishReason,
        'promptTokens': outcome.promptTokens,
        'completionTokens': outcome.completionTokens,
        'rawContent': outcome.rawContent,
        'detection': outcome.detection == null
            ? null
            : {
                'plant': outcome.detection!.plant,
                'isHealthy': outcome.detection!.isHealthy,
                'disease': outcome.detection!.disease,
                'confidence': outcome.detection!.confidence,
                'symptoms': outcome.detection!.symptoms,
                'treatment': outcome.detection!.treatment,
                'prevention': outcome.detection!.prevention,
                'model': outcome.detection!.model,
              },
      };
      // ignore: avoid_print
      print('VISION_SMOKE_RESULT ${jsonEncode(report)}');
      final reportFile = File(
        Platform.environment['VISION_SMOKE_REPORT'] ??
            '/tmp/opencode/vision_smoke.json',
      );
      await reportFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
      );
      expect(outcome.success, isTrue, reason: outcome.error ?? 'no output');
    } finally {
      await GemmaEngineService.instance.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
