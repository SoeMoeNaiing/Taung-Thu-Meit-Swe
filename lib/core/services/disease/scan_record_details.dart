import 'dart:convert';

import '../backend/public_api_models.dart';
import 'disease_data_service.dart';
import 'knowledge_search.dart';

/// Full result saved alongside a crop scan: grounded knowledge citations,
/// medication guidance and the product/shop snapshot shown after diagnosis.
///
/// Older scan files do not carry this payload; callers should treat a null
/// [ScanRecordDetails] as the detection-only fallback.
class ScanRecordDetails {
  const ScanRecordDetails({
    this.knowledge,
    this.guidance = const <RagMedicationGuidance>[],
    this.suggestions,
  });

  final KnowledgeSearchResult? knowledge;
  final List<RagMedicationGuidance> guidance;

  /// `null` means suggestions were not available (lookup failed or legacy
  /// scan); an empty list means the lookup completed with no matches.
  final List<SuggestedProduct>? suggestions;

  bool get hasKnowledge => knowledge != null || guidance.isNotEmpty;
  bool get hasSuggestions => suggestions != null;

  factory ScanRecordDetails.fromJson(Map<String, dynamic> json) {
    KnowledgeSearchResult? knowledge;
    final rawKnowledge = json['knowledge'];
    if (rawKnowledge is Map) {
      try {
        knowledge = KnowledgeSearchResult.fromJson(
          Map<String, dynamic>.from(rawKnowledge),
        );
      } catch (_) {
        knowledge = null;
      }
    }

    final guidance = <RagMedicationGuidance>[];
    final rawGuidance = json['guidance'];
    if (rawGuidance is List) {
      for (final raw in rawGuidance) {
        if (raw is! Map) continue;
        try {
          guidance.add(
            RagMedicationGuidance.fromJson(Map<String, dynamic>.from(raw)),
          );
        } catch (_) {
          // Ignore a malformed guidance row instead of dropping the scan.
        }
      }
    }

    List<SuggestedProduct>? suggestions;
    final rawSuggestions = json['suggestions'];
    if (rawSuggestions is List) {
      final items = <SuggestedProduct>[];
      for (final raw in rawSuggestions) {
        if (raw is! Map) continue;
        try {
          final item = SuggestedProduct.fromSnapshotJson(
            Map<String, dynamic>.from(raw),
          );
          if (item.product.id.isNotEmpty || item.product.name.isNotEmpty) {
            items.add(item);
          }
        } catch (_) {
          // Ignore a malformed product snapshot instead of dropping the scan.
        }
      }
      suggestions = List.unmodifiable(items);
    }

    return ScanRecordDetails(
      knowledge: knowledge,
      guidance: List.unmodifiable(guidance),
      suggestions: suggestions,
    );
  }

  Map<String, dynamic> toJson() => {
    if (knowledge != null) 'knowledge': knowledge!.toJson(),
    'guidance': [for (final item in guidance) item.toJson()],
    if (suggestions != null)
      'suggestions': [for (final item in suggestions!) item.toSnapshotJson()],
  };

  /// Parses a stored map or JSON-encoded longtext payload. Malformed or
  /// missing data returns `null` so older scans keep their detection-only view.
  static ScanRecordDetails? tryParse(Object? raw) {
    try {
      if (raw is Map) {
        return ScanRecordDetails.fromJson(Map<String, dynamic>.from(raw));
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return ScanRecordDetails.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
    return null;
  }
}
