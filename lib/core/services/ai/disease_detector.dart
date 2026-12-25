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
        name: (j['name'] as String?) ?? '',
        activeIngredient: (j['activeIngredient'] as String?) ?? '',
        dosage: (j['dosage'] as String?) ?? '',
        note: (j['note'] as String?) ?? '',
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
      plant: (json['plant'] as String?) ?? '',
      isHealthy: (json['isHealthy'] as bool?) ?? false,
      disease: (json['disease'] as String?) ?? '',
      confidence: ((json['confidence'] as num?) ?? 0).toDouble(),
      symptoms: symptomsRaw is List
          ? symptomsRaw.map((e) => e.toString()).toList()
          : const [],
      treatment: (json['treatment'] as String?) ?? '',
      prevention: (json['prevention'] as String?) ?? '',
      medications: medsRaw is List
          ? medsRaw
                .whereType<Map<String, dynamic>>()
                .map(MedicationSuggestion.fromJson)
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

/// Kept so anything still importing the old interface compiles.
