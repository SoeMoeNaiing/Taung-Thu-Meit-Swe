class DiseaseResult {
  const DiseaseResult({
    required this.label,
    required this.confidence,
    required this.adviceKey,
  });

  final String label;
  final double confidence;
  final String adviceKey;
}

abstract class DiseaseDetector {
  Future<DiseaseResult> detect(String imagePath);
}

class FakeDiseaseDetector implements DiseaseDetector {
  @override
  Future<DiseaseResult> detect(String imagePath) async {
    return const DiseaseResult(
      label: 'healthy_leaf_sample',
      confidence: 0.87,
      adviceKey: 'diseaseSampleHealthy',
    );
  }
}
