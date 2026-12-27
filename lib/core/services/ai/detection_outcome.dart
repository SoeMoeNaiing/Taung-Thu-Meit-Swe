import 'disease_detector.dart';

class DetectionOutcome {
  const DetectionOutcome._({
    this.detection,
    this.rawContent,
    this.error,
    this.errorCode,
    this.httpStatus,
    this.finishReason,
    this.promptTokens,
    this.completionTokens,
    this.reasoningTokens,
  });

  final DiseaseDetection? detection;
  final String? rawContent;
  final String? error;

  /// Stable machine-readable failure code (for localizing offline errors).
  final String? errorCode;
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
  }) => DetectionOutcome._(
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
    String? errorCode,
    String? rawContent,
    int? httpStatus,
    String? finishReason,
    int? promptTokens,
    int? completionTokens,
    int? reasoningTokens,
  }) => DetectionOutcome._(
    error: error,
    errorCode: errorCode,
    rawContent: rawContent,
    httpStatus: httpStatus,
    finishReason: finishReason,
    promptTokens: promptTokens,
    completionTokens: completionTokens,
    reasoningTokens: reasoningTokens,
  );
}
