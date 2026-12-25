/// Unified offline voice pipeline: ASR → LLM → TTS
library;

import 'offline_asr_service.dart';
import 'offline_llm_service.dart';
import 'offline_tts_service.dart';
import 'offline_model_manager.dart';
import 'nara_runtime.dart';

import 'package:flutter/foundation.dart';

class OfflineVoicePipeline {
  OfflineVoicePipeline._();
  static final OfflineVoicePipeline instance = OfflineVoicePipeline._();

  final OfflineAsrService _asr = OfflineAsrService.instance;
  final OfflineLlmService _llm = OfflineLlmService.instance;
  final OfflineTtsService _tts = OfflineTtsService.instance;

  // Public getters for backend access
  OfflineAsrService get asr => _asr;
  OfflineLlmService get llm => _llm;
  OfflineTtsService get tts => _tts;

  bool _isInitialized = false;
  String? _initError;
  double _initProgress = 0.0;
  final List<(String, String)> _conversation = [];

  /// Initialize all models. Returns a stream of progress updates.
  Stream<double> initialize() async* {
    if (_isInitialized) {
      yield 1.0;
      return;
    }

    try {
      await NaraRuntime.instance.check();
      // Initialize ASR (Narasar)
      _initProgress = 0.1;
      yield _initProgress;
      await _asr.initialize();
      _initProgress = 0.3;
      yield _initProgress;

      // Initialize the language model selected in the voice manifest.
      await _llm.initialize(nGpuLayers: 0); // CPU only for compatibility
      _initProgress = 0.6;
      yield _initProgress;

      // Initialize TTS (Nara Mini + shoon)
      await _tts.initialize();
      _initProgress = 0.9;
      yield _initProgress;

      _isInitialized = true;
      _initProgress = 1.0;
      yield _initProgress;

      debugPrint('Offline voice pipeline fully initialized');
    } catch (e) {
      dispose();
      _initError = 'Pipeline initialization failed: $e';
      debugPrint(_initError);
      rethrow;
    }
  }

  /// Process voice input through full pipeline: audio → text → response → audio.
  Future<OfflineVoiceResult> processVoice({
    required String audioPath,
    required bool isBurmese,
    Future<String?> Function(String question)? weatherAnswer,
  }) async {
    if (!_isInitialized) {
      throw StateError('Pipeline not initialized. Call initialize() first.');
    }

    final stopwatch = Stopwatch()..start();

    try {
      // Step 1: ASR - Speech to Text
      debugPrint('Running ASR (Narasar)...');
      final transcription = await _asr.transcribe(audioPath);
      debugPrint('ASR result: $transcription');

      // Step 2: LLM - Generate response
      debugPrint('Generating LLM response (${OfflineLlmService.modelKey})...');
      final weatherReply = await weatherAnswer?.call(transcription);
      final responseText =
          weatherReply ??
          await _llm.generate(
            prompt: transcription,
            isBurmese: isBurmese,
            history: List.unmodifiable(_conversation),
          );
      _conversation.add((transcription, responseText));
      if (_conversation.length > 6) _conversation.removeAt(0);
      debugPrint('LLM response: $responseText');

      // Step 3: TTS - Text to Speech
      debugPrint('Synthesizing speech (Nara Mini - shoon)...');
      final locale = isBurmese ? 'my-MM' : 'en-US';
      final audioOutputPath = await _tts.synthesize(
        text: responseText,
        locale: locale,
      );
      debugPrint('TTS output: $audioOutputPath');

      stopwatch.stop();

      return OfflineVoiceResult(
        transcription: transcription,
        responseText: responseText,
        audioPath: audioOutputPath,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
    } catch (e) {
      stopwatch.stop();
      debugPrint('Pipeline error: $e');
      rethrow;
    }
  }

  /// Check if all models are downloaded.
  Future<bool> areModelsAvailable() async {
    final manager = OfflineModelManager.instance;
    for (final key in kRequiredVoiceModelKeys) {
      if (!await manager.isModelAvailable(key)) return false;
    }
    return true;
  }

  /// Get download status for all models.
  Future<Map<String, bool>> getModelStatus() async {
    final manager = OfflineModelManager.instance;
    final status = <String, bool>{};
    for (final key in (await manager.models).keys) {
      status[key] = await manager.isModelAvailable(key);
    }
    return status;
  }

  /// Detailed per-model byte progress for the required voice bundles.
  Future<List<ModelDownloadStatus>> getDownloadStatus() {
    return OfflineModelManager.instance.downloadStatus();
  }

  /// Ask active downloads to stop after flushing their `.part` files.
  void pauseDownloads() {
    OfflineModelManager.instance.pauseDownloads();
  }

  /// Download all required models. Progress is reported as
  /// (modelKey, downloadedBytes, totalBytes) for each bundle. Throws
  /// [ModelDownloadPaused] when the user pauses; partial `.part` files are
  /// preserved for a later resume.
  Future<void> downloadAllModels(Function(String, int, int)? onProgress) async {
    final manager = OfflineModelManager.instance;
    final models = await manager.models;

    for (final key in kRequiredVoiceModelKeys) {
      final info = models[key];
      if (info == null) continue;
      final totalSize = info.files.fold<int>(
        0,
        (sum, f) => sum + (f.sizeBytes ?? 0),
      );
      await manager.getModelPathWithProgress(key, (received, total) {
        final expected = totalSize > 0 ? totalSize : total;
        onProgress?.call(key, received, expected);
      });
      onProgress?.call(key, totalSize, totalSize);
    }
  }

  void dispose() {
    NaraRuntime.instance.dispose();
    _asr.dispose();
    _llm.dispose();
    _tts.dispose();
    _isInitialized = false;
  }
}

class OfflineVoiceResult {
  const OfflineVoiceResult({
    required this.transcription,
    required this.responseText,
    required this.audioPath,
    required this.latencyMs,
  });

  final String transcription;
  final String responseText;
  final String audioPath;
  final int latencyMs;
}
