import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'disease_detector.dart';
import 'gemma_disease_detector.dart';
import 'gemma_vision_service.dart';

/// Offline Gemma 3 4B vision service. Overridable in tests.
final gemmaVisionServiceProvider = Provider<GemmaVisionService>((ref) {
  return OfflineGemmaVisionService();
});

/// Default disease detector: downloaded Gemma 3 4B model + projector, fully
/// offline with no API key requirement.
final diseaseDetectorProvider = FutureProvider<DiseaseDetector>((ref) async {
  return GemmaVisionDiseaseDetector(ref.watch(gemmaVisionServiceProvider));
});
