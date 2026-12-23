import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'disease_detector.dart';
import 'openrouter_disease_detector.dart';

final diseaseDetectorProvider = FutureProvider<DiseaseDetector>((ref) async {
  var key = const String.fromEnvironment('OPENROUTER_API_KEY');
  if (key.isEmpty && kDebugMode && Platform.isAndroid) {
    final dir = await getApplicationSupportDirectory();
    final config = File('${dir.path}/openrouter.debug');
    if (await config.exists()) key = (await config.readAsString()).trim();
  }
  if (key.isEmpty) {
    throw StateError('AI scanning is unavailable in this build.');
  }
  return OpenRouterDiseaseDetector(Dio(), apiKey: key);
});
