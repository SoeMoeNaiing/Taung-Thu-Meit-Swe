import 'detection_outcome.dart';

import 'dart:convert';

class MedicationSuggestion {
  const MedicationSuggestion({
    required this.name,
    required this.activeIngredient,
    required this.dosage,
    this.note = '',
  });

  final String name;
  final String activeIngredient;
  final String dosage;
  final String note;

  factory MedicationSuggestion.fromJson(Map<String, dynamic> j) =>
      MedicationSuggestion(
        name: _asString(j['name']),
        activeIngredient: _asString(j['activeIngredient']),
        dosage: _asString(j['dosage']),
        note: _asString(j['note']),
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'activeIngredient': activeIngredient,
    'dosage': dosage,
    'note': note,
  };
}

class DiseaseDetection {
  const DiseaseDetection({
    required this.plant,
    required this.isHealthy,
    required this.disease,
    required this.confidence,
    required this.symptoms,
    required this.treatment,
    required this.prevention,
    required this.medications,
    required this.model,
    required this.rawResponse,
    required this.createdAt,
  });

  final String plant;
  final bool isHealthy;
  final String disease;
  final double confidence;
  final List<String> symptoms;
  final String treatment;
  final String prevention;
  final List<MedicationSuggestion> medications;
  final String model;
  final String rawResponse;
  final DateTime createdAt;

  factory DiseaseDetection.fromModelJson(
    Map<String, dynamic> json, {
    required String model,
    required String rawResponse,
  }) {
    final medsRaw = json['medications'];
    final symptomsRaw = json['symptoms'];
    return DiseaseDetection(
      plant: _asString(json['plant']),
      isHealthy: _asBool(json['isHealthy']),
      disease: _asString(json['disease']),
      confidence: _asDouble(json['confidence']),
      symptoms: symptomsRaw is List
          ? symptomsRaw.map(_asString).where((e) => e.isNotEmpty).toList()
          : const [],
      treatment: _asString(json['treatment']),
      prevention: _asString(json['prevention']),
      medications: medsRaw is List
          ? medsRaw
                .whereType<Map>()
                .map(
                  (e) => MedicationSuggestion.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
      model: model,
      rawResponse: rawResponse,
      createdAt: DateTime.now().toUtc(),
    );
  }

  factory DiseaseDetection.fromAppwrite(
    Map<String, dynamic> data,
    String rowId,
  ) {
    List<MedicationSuggestion> meds = const [];
    final raw = data['medications'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        meds = list
            .whereType<Map<String, dynamic>>()
            .map(MedicationSuggestion.fromJson)
            .toList();
      } catch (_) {}
    }
    return DiseaseDetection(
      plant: (data['plant'] as String?) ?? '',
      isHealthy: (data['isHealthy'] as bool?) ?? false,
      disease: (data['disease'] as String?) ?? '',
      confidence: ((data['confidence'] as num?) ?? 0).toDouble(),
      symptoms:
          (data['symptoms'] as List?)?.whereType<String>().toList() ?? const [],
      treatment: (data['treatment'] as String?) ?? '',
      prevention: (data['prevention'] as String?) ?? '',
      medications: meds,
      model: (data['model'] as String?) ?? '',
      rawResponse: (data['rawResponse'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((data['createdAt'] as String?) ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toAppwriteRow({
    required String userId,
    required String imageName,
  }) {
    return {
      'userId': userId,
      'imageName': imageName,
      'plant': plant,
      'isHealthy': isHealthy,
      'disease': disease,
      'confidence': confidence,
      'symptoms': symptoms,
      'treatment': treatment,
      'prevention': prevention,
      'medications': jsonEncode(medications.map((m) => m.toJson()).toList()),
      'rawResponse': rawResponse,
      'model': model,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}

abstract class DiseaseDetector {
  Future<DetectionOutcome> detect(String imagePath);
}

String _asString(Object? value) {
  if (value == null) return '';
  return value.toString().trim();
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? 0;
  return 0;
}

bool _asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    return normalized == 'true' ||
        normalized == 'yes' ||
        normalized == '1' ||
        normalized == 'ဟုတ်';
  }
  return false;
}

/// Kept so anything still importing the old interface compiles.
