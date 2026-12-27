import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/detection_outcome.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/ai/gemma_disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/disease/ai_logs_repository.dart';

import '../helpers/fake_tables_db.dart';

DiseaseDetection _detection(String model) {
  return DiseaseDetection(
    plant: 'စပါး',
    isHealthy: false,
    disease: 'ရွက်ခြောက်ရောဂါ',
    confidence: 0.8,
    symptoms: const [],
    treatment: '',
    prevention: '',
    medications: const [],
    model: model,
    rawResponse: '',
    createdAt: DateTime.utc(2026, 12, 27),
  );
}

void main() {
  test('logs detection model and falls back to offline Gemma model', () async {
    final tables = FakeTablesDB();
    final repo = AiLogsRepository(tables);

    await repo.log(
      userId: 'u1',
      imageName: 'leaf.jpg',
      outcome: DetectionOutcome.success(
        detection: _detection('custom-model'),
        rawContent: '{"plant":"စပါး"}',
        finishReason: 'stop',
        promptTokens: 10,
        completionTokens: 5,
      ),
      durationMs: 123,
    );
    await repo.log(
      userId: 'u1',
      imageName: 'leaf2.jpg',
      outcome: DetectionOutcome.failure(
        error: 'boom',
        errorCode: 'modelUnavailable',
      ),
      durationMs: 4,
    );

    final rows = tables.rowsOf('ai_detection_logs');
    expect(rows, hasLength(2));
    expect(rows.first['model'], 'custom-model');
    expect(rows.first['parseSuccess'], isTrue);
    expect(rows.first['promptTokens'], 10);
    expect(rows.first['completionTokens'], 5);
    expect(rows.first['finishReason'], 'stop');
    expect(rows.first['rawContent'], '{"plant":"စပါး"}');
    expect(rows.last['model'], GemmaVisionDiseaseDetector.model);
    expect(rows.last['parseSuccess'], isFalse);
    expect(rows.last['errorMessage'], 'boom');
    expect(rows.last['durationMs'], 4);
  });

  test('swallows logging failures so scans never break', () async {
    final tables = FakeTablesDB()
      ..onCreateRow = (_, _, _) => throw Exception('offline');
    final repo = AiLogsRepository(tables);
    await repo.log(
      userId: 'u1',
      imageName: 'leaf.jpg',
      outcome: DetectionOutcome.failure(error: 'x'),
      durationMs: 1,
    );
    expect(tables.rowsOf('ai_detection_logs'), isEmpty);
  });
}
