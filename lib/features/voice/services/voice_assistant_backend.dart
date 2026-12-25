import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:taung_thu_meit_swe/core/config/voice_assistant_config.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_voice_pipeline.dart';

/// Response from the voice assistant backend.
class VoiceAssistantResponse {
  const VoiceAssistantResponse({
    required this.answerText,
    required this.audioPath,
    this.isAsset = false,
    this.transcription,
  });

  final String answerText;
  final String audioPath;
  final bool isAsset;
  final String? transcription;
}

enum VoiceBackendMode { offline, online }

class VoiceAssistantBackend {
  VoiceAssistantBackend({
    Dio? dio,
    String? endpointUrl,
    this.mode = VoiceBackendMode.offline,
  }) : _dio = dio ?? Dio(),
       _endpointUrl = endpointUrl ?? VoiceAssistantConfig.unifiedEndpoint;

  final Dio _dio;
  final String _endpointUrl;
  final VoiceBackendMode mode;

  final OfflineVoicePipeline _offlinePipeline = OfflineVoicePipeline.instance;

  /// Process voice input through the configured backend (offline or online).
  Future<VoiceAssistantResponse> askAssistantWithAudio({
    required String audioPath,
    required bool isBurmese,
    Future<String?> Function(String question)? weatherAnswer,
  }) async {
    if (mode == VoiceBackendMode.offline) {
      return _processOffline(
        audioPath: audioPath,
        isBurmese: isBurmese,
        weatherAnswer: weatherAnswer,
      );
    }
    return _processOnline(audioPath: audioPath, isBurmese: isBurmese);
  }

  /// Offline processing: Nara SAR → the selected local LLM → Nara Mini Shoon.
  Future<VoiceAssistantResponse> _processOffline({
    required String audioPath,
    required bool isBurmese,
    Future<String?> Function(String question)? weatherAnswer,
  }) async {
    final result = await _offlinePipeline.processVoice(
      audioPath: audioPath,
      isBurmese: isBurmese,
      weatherAnswer: weatherAnswer,
    );
    return VoiceAssistantResponse(
      answerText: result.responseText,
      audioPath: result.audioPath,
      transcription: result.transcription,
    );
  }

  /// Online processing via unified API endpoint.
  Future<VoiceAssistantResponse> _processOnline({
    required String audioPath,
    required bool isBurmese,
  }) async {
    final url = _endpointUrl;
    if (url.isEmpty) {
      return _processOffline(audioPath: audioPath, isBurmese: isBurmese);
    }

    try {
      final file = File(audioPath);
      if (!await file.exists()) {
        throw Exception('Audio file not found: $audioPath');
      }

      final fileName = p.basename(audioPath);
      final formData = FormData.fromMap({
        'audio': await MultipartFile.fromFile(audioPath, filename: fileName),
        'language': isBurmese ? 'my' : 'en',
        'voice': 'shoon',
      });

      final response = await _dio.post(
        url,
        data: formData,
        options: Options(
          sendTimeout: VoiceAssistantConfig.apiTimeout,
          receiveTimeout: VoiceAssistantConfig.apiTimeout,
          headers: {'Accept': 'application/json'},
        ),
      );

      final data = response.data;
      if (data is Map) {
        final answerText = (data['answer'] ?? data['text'] ?? '')
            .toString()
            .trim();
        final audioUrl = (data['audio_url'] ?? data['audio_path'] ?? '')
            .toString()
            .trim();

        if (answerText.isNotEmpty && audioUrl.isNotEmpty) {
          return VoiceAssistantResponse(
            answerText: answerText,
            audioPath: audioUrl,
            isAsset: false,
          );
        }

        final audioBase64 = (data['audio_base64'] ?? '').toString();
        if (answerText.isNotEmpty && audioBase64.isNotEmpty) {
          final tempDir = await Directory.systemTemp.createTemp(
            'voice_assistant_',
          );
          final audioFile = File(
            p.join(
              tempDir.path,
              'reply_${DateTime.now().millisecondsSinceEpoch}.mp3',
            ),
          );
          await audioFile.writeAsBytes(base64Decode(audioBase64));
          return VoiceAssistantResponse(
            answerText: answerText,
            audioPath: audioFile.path,
            isAsset: false,
          );
        }
      }

      throw Exception('Unexpected response format from backend');
    } catch (e) {
      debugPrint('Online backend error, falling back to offline: $e');
      return _processOffline(audioPath: audioPath, isBurmese: isBurmese);
    }
  }

  /// Legacy text-only method (uses offline LLM directly).
  Future<String> askAssistant({
    required String question,
    required bool isBurmese,
  }) async {
    final cleanQuestion = question.trim();
    if (cleanQuestion.isEmpty) {
      return isBurmese
          ? 'မေးခွန်းကို ရှင်းလင်းစွာ ထပ်မံပြောပြပေးပါ။'
          : 'Please repeat your question clearly.';
    }

    if (mode == VoiceBackendMode.offline) {
      try {
        if (!_offlinePipeline.llm.isInitialized) {
          await _offlinePipeline.llm.initialize();
        }
        return await _offlinePipeline.llm.generate(
          prompt: cleanQuestion,
          isBurmese: isBurmese,
        );
      } catch (_) {
        // Fall through to offline guidance
      }
    } else if (_endpointUrl.isNotEmpty) {
      try {
        final response = await _dio.post(
          _endpointUrl,
          data: <String, dynamic>{
            'question': cleanQuestion,
            'language': isBurmese ? 'my' : 'en',
            'voice': 'shoon',
          },
          options: Options(
            sendTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 12),
          ),
        );
        final data = response.data;
        final reply = (data is Map ? data['answer'] : null)?.toString().trim();
        if (reply != null && reply.isNotEmpty) {
          return reply;
        }
      } catch (_) {
        // Fall through to offline guidance
      }
    }

    return _offlineGuidance(question: cleanQuestion, isBurmese: isBurmese);
  }

  /// Initialize offline models (call on app startup).
  Future<void> initializeOfflineModels(Function(double)? onProgress) async {
    if (mode == VoiceBackendMode.offline) {
      await _offlinePipeline.initialize().forEach(onProgress ?? (_) {});
    }
  }

  /// Check if offline models are available.
  Future<bool> areOfflineModelsReady() async {
    return _offlinePipeline.areModelsAvailable();
  }

  /// Download all offline models.
  Future<void> downloadOfflineModels(
    Function(String, int, int)? onProgress,
  ) async {
    await _offlinePipeline.downloadAllModels(onProgress);
  }

  /// Get download status of offline models.
  Future<Map<String, bool>> getOfflineModelStatus() async {
    return _offlinePipeline.getModelStatus();
  }

  /// Detailed per-model download progress, including resumable `.part` files.
  Future<List<ModelDownloadStatus>> getOfflineDownloadStatus() {
    return _offlinePipeline.getDownloadStatus();
  }

  /// Pause active offline model downloads, keeping partial files for resume.
  void pauseOfflineDownloads() {
    _offlinePipeline.pauseDownloads();
  }

  String _offlineGuidance({required String question, required bool isBurmese}) {
    final lower = question.toLowerCase();
    final mentionsRain =
        question.contains('မိုး') ||
        lower.contains('rain') ||
        lower.contains('weather');
    final mentionsPest =
        question.contains('ပိုး') ||
        lower.contains('pest') ||
        lower.contains('insect');
    final mentionsLeaf =
        question.contains('ရွက်') ||
        lower.contains('leaf') ||
        lower.contains('yellow');

    if (isBurmese) {
      if (mentionsRain) {
        return 'မိုးရွာနိုင်ခြေရှိပါက စိုက်ခင်းထဲတွင် ရေမဝပ်စေရန် ရေနုတ်မြောင်းများကို ကြိုတင်စစ်ဆေးထားပါ။';
      }
      if (mentionsPest) {
        return 'ပိုးမွှားလက္ခဏာတွေ့ရှိပါက အရွက်အောက်မျက်နှာပြင်ကို စစ်ဆေးပြီး ပျံ့နှံ့မှုနည်းစဉ် ထိန်းချုပ်နည်းကို အသုံးပြုပါ။';
      }
      if (mentionsLeaf) {
        return 'အရွက်ဝါခြင်း သို့မဟုတ် အစက်အပြောက်များတွေ့ပါက မြေဆီလွှာစိုထိုင်းဆနှင့် ရေသွင်းအချိန်ကို ညှိပြီး အနီးကပ်စောင့်ကြည့်ပါ။';
      }
      return '"$question" အတွက် အကြံပြုချက် - အပင်အခြေအနေနှင့် ရာသီဥတုကို စစ်ဆေးပြီး ရေသွင်းရေထုတ်ကို ျှတအောင် ထိန်းညှိပါ။';
    }

    if (mentionsRain) {
      return 'If rain is expected, clear field drainage channels early so standing water does not stress roots.';
    }
    if (mentionsPest) {
      return 'Check the underside of leaves early and apply targeted pest control before infestations spread.';
    }
    if (mentionsLeaf) {
      return 'For leaf yellowing or spots, check soil moisture and drainage first before adjusting nutrients.';
    }
    return 'For "$question": inspect crop foliage and soil moisture first, then keep watering and drainage balanced.';
  }
}
