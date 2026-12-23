import 'disease_detector.dart';

class DetectionOutcome {
  const DetectionOutcome._({
    this.detection,
    this.rawContent,
    this.error,
    this.httpStatus,
    this.finishReason,
    this.promptTokens,
    this.completionTokens,
    this.reasoningTokens,
  });

  final DiseaseDetection? detection;
  final String? rawContent;
  final String? error;
  final int? httpStatus;
  final String? finishReason;
  final int? promptTokens;
  final int? completionTokens;
  final int? reasoningTokens;

  bool get success => detection != null;

  factory DetectionOutcome.success({
    required DiseaseDetection detection,
    String? rawContent,
    int? httpStatus,
    String? finishReason,
    int? promptTokens,
    int? completionTokens,
    int? reasoningTokens,
  }) =>
      DetectionOutcome._(
        detection: detection,
        rawContent: rawContent,
        httpStatus: httpStatus,
        finishReason: finishReason,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        reasoningTokens: reasoningTokens,
      );

  factory DetectionOutcome.failure({
    required String error,
    String? rawContent,
    int? httpStatus,
    String? finishReason,
    int? promptTokens,
    int? completionTokens,
    int? reasoningTokens,
  }) =>
      DetectionOutcome._(
        error: error,
        rawContent: rawContent,
        httpStatus: httpStatus,
        finishReason: finishReason,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        reasoningTokens: reasoningTokens,
      );
}
