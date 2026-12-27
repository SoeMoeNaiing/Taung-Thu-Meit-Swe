import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../ai/detection_outcome.dart';
import '../ai/gemma_disease_detector.dart';
import '../sync/sync_provider.dart';

class AiLogsRepository {
  AiLogsRepository(this._tables);
  final TablesDB _tables;

  Future<void> log({
    required String userId,
    required String imageName,
    required DetectionOutcome outcome,
    required int durationMs,
  }) async {
    try {
      await _tables.createRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: 'ai_detection_logs',
        rowId: ID.unique(),
        data: {
          'userId': userId,
          'imageName': imageName,
          'model': outcome.detection?.model ?? GemmaVisionDiseaseDetector.model,
          'httpStatus': outcome.httpStatus ?? 0,
          'finishReason': outcome.finishReason ?? '',
          'promptTokens': outcome.promptTokens ?? 0,
          'completionTokens': outcome.completionTokens ?? 0,
          'reasoningTokens': outcome.reasoningTokens ?? 0,
          'durationMs': durationMs,
          'parseSuccess': outcome.success,
          'errorMessage': outcome.error ?? '',
          'rawContent': (outcome.rawContent ?? '').length > 60000
              ? outcome.rawContent!.substring(0, 60000)
              : (outcome.rawContent ?? ''),
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {
      // Best-effort diagnostics logging; scans must not fail if logging does.
    }
  }
}

final aiLogsRepositoryProvider = Provider<AiLogsRepository>((ref) {
  return AiLogsRepository(ref.watch(appwriteTablesDbProvider));
});
