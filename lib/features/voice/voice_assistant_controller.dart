import 'dart:io';

import 'package:record/record.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/voice/voice_audio_player.dart';

import '../../core/services/weather/weather_provider.dart';
import '../../core/services/location/location_provider.dart';
import 'models/voice_assistant_turn.dart';
import 'services/voice_assistant_backend.dart';

enum VoiceAssistantPhase { idle, listening, thinking, speaking, initializing }

final voiceBackendProvider = Provider<VoiceAssistantBackend>((ref) {
  // Use offline mode by default
  return VoiceAssistantBackend(mode: VoiceBackendMode.offline);
});

class VoiceAssistantState {
  const VoiceAssistantState({
    this.phase = VoiceAssistantPhase.idle,
    this.currentTurn,
    this.errorText,
    this.initProgress = 0.0,
    this.isInitialized = false,
    this.isDownloading = false,
    this.downloadedBytes = 0,
    this.downloadTotalBytes = 0,
    this.downloadModel = '',
  });

  final VoiceAssistantPhase phase;
  final VoiceAssistantTurn? currentTurn;
  final String? errorText;
  final double initProgress;
  final bool isInitialized;
  final bool isDownloading;
  final int downloadedBytes;
  final int downloadTotalBytes;
  final String downloadModel;

  VoiceAssistantState copyWith({
    VoiceAssistantPhase? phase,
    VoiceAssistantTurn? currentTurn,
    String? errorText,
    double? initProgress,
    bool? isInitialized,
    bool? isDownloading,
    int? downloadedBytes,
    int? downloadTotalBytes,
    String? downloadModel,
    bool clearError = false,
  }) {
    return VoiceAssistantState(
      phase: phase ?? this.phase,
      currentTurn: currentTurn ?? this.currentTurn,
      errorText: clearError ? null : (errorText ?? this.errorText),
      initProgress: initProgress ?? this.initProgress,
      isInitialized: isInitialized ?? this.isInitialized,
      isDownloading: isDownloading ?? this.isDownloading,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      downloadTotalBytes: downloadTotalBytes ?? this.downloadTotalBytes,
      downloadModel: downloadModel ?? this.downloadModel,
    );
  }
}

class VoiceAssistantController extends Notifier<VoiceAssistantState> {
  final VoiceAudioPlayer _player = VoiceAudioPlayer();
  AudioRecorder? _recorder;
  bool _handlingMic = false;
  bool _isInitializing = false;

  @override
  VoiceAssistantState build() {
    ref.onDispose(_player.dispose);
    ref.onDispose(() {
      _recorder?.dispose();
    });
    return const VoiceAssistantState();
  }

  /// Initialize offline models. Call this on app startup or when entering voice screen.
  Future<void> initializeOfflineModels() async {
    if (state.isInitialized || _isInitializing) return;

    _isInitializing = true;
    state = state.copyWith(
      phase: VoiceAssistantPhase.initializing,
      initProgress: 0.0,
      clearError: true,
    );

    try {
      final backend = ref.read(voiceBackendProvider);
      if (!await backend.areOfflineModelsReady()) {
        state = state.copyWith(isDownloading: true);
        await backend.downloadOfflineModels((model, received, total) {
          if (!ref.mounted) return;
          state = state.copyWith(
            downloadModel: model,
            downloadedBytes: received,
            downloadTotalBytes: total,
          );
        });
        if (!ref.mounted) return;
        state = state.copyWith(isDownloading: false);
      }
      await backend.initializeOfflineModels((progress) {
        if (!ref.mounted) return;
        state = state.copyWith(initProgress: progress);
      });
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: VoiceAssistantPhase.idle,
        initProgress: 1.0,
        isInitialized: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: VoiceAssistantPhase.idle,
        initProgress: 0.0,
        isInitialized: false,
        isDownloading: false,
        errorText: 'Failed to initialize models: $e',
      );
    } finally {
      _isInitializing = false;
    }
  }

  Future<void> onMicButtonPressed() async {
    if (state.phase == VoiceAssistantPhase.speaking) {
      await stopSpeaking();
      return;
    }
    if (_handlingMic ||
        state.phase == VoiceAssistantPhase.initializing ||
        state.phase == VoiceAssistantPhase.thinking) {
      return;
    }
    _handlingMic = true;
    String? recordingPath;
    try {
      if (state.phase == VoiceAssistantPhase.idle) {
        final recorder = _recorder ??= AudioRecorder();
        if (!await recorder.hasPermission()) {
          throw StateError(
            'Microphone permission is required. Enable it and try again.',
          );
        }
        if (!state.isInitialized) {
          await initializeOfflineModels();
          if (!state.isInitialized) return;
        }
        if (!ref.mounted) return;
        final temp = await getTemporaryDirectory();
        await recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
          ),
          path: p.join(
            temp.path,
            'voice_${DateTime.now().microsecondsSinceEpoch}.wav',
          ),
        );
        if (!ref.mounted) {
          await recorder.cancel();
          return;
        }
        state = state.copyWith(
          phase: VoiceAssistantPhase.listening,
          clearError: true,
        );
        return;
      }
      if (state.phase != VoiceAssistantPhase.listening) return;
      state = state.copyWith(
        phase: VoiceAssistantPhase.thinking,
        clearError: true,
      );
      recordingPath = await _recorder?.stop();
      if (recordingPath == null || !await File(recordingPath).exists()) {
        throw StateError(
          'No microphone recording was saved. Please try again.',
        );
      }
      // Voice farming support is Burmese-first even when the interface is in English.
      const isBurmese = true;
      final response = await ref
          .read(voiceBackendProvider)
          .askAssistantWithAudio(
            audioPath: recordingPath,
            isBurmese: isBurmese,
            weatherAnswer: (question) => _weatherAnswer(question, isBurmese),
          );
      if (!ref.mounted) return;
      final turn = VoiceAssistantTurn(
        question: response.transcription ?? '',
        answer: response.answerText,
        language: 'my',
        audioPath: response.audioPath,
        isAsset: response.isAsset,
      );
      state = state.copyWith(
        phase: VoiceAssistantPhase.speaking,
        currentTurn: turn,
      );
      await _playAudioOutput(
        AudioOutput(
          assetOrFilePath: response.audioPath,
          isAsset: response.isAsset,
        ),
      );
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          phase: VoiceAssistantPhase.idle,
          errorText: '$e',
        );
      }
    } finally {
      _handlingMic = false;
      if (recordingPath != null) {
        final file = File(recordingPath);
        if (await file.exists()) await file.delete();
      }
    }
  }

  Future<String?> _weatherAnswer(String question, bool isBurmese) async {
    final lower = question.toLowerCase();
    if (!lower.contains('weather') &&
        !lower.contains('rain') &&
        !lower.contains('temperature') &&
        !question.contains('မိုး') &&
        !question.contains('ရာသီဥတု') &&
        !question.contains('အပူချိန်')) {
      return null;
    }
    try {
      final location = ref.read(farmLocationControllerProvider).location;
      final weather = await ref
          .read(weatherServiceProvider)
          .forLocation(location);
      final temp = weather.temperatureCelsius.toStringAsFixed(1);
      final source = weather.isFromCache
          ? (isBurmese ? 'သိမ်းထားသော ရာသီဥတုအချက်အလက်' : 'cached weather data')
          : (isBurmese ? 'လက်ရှိ ရာသီဥတုအချက်အလက်' : 'current weather data');
      final chance = weather.rainChancePercent;
      if (isBurmese) {
        return chance == null
            ? '$source အရ အပူချိန် $temp ဒီဂရီစင်တီဂရိတ် ဖြစ်ပါသည်။ မိုးရွာနိုင်ခြေကို ယခု မရရှိနိုင်ပါ။'
            : '$source အရ အပူချိန် $temp ဒီဂရီစင်တီဂရိတ် ဖြစ်ပြီး ယနေ့ မိုးရွာနိုင်ခြေ $chance ရာခိုင်နှုန်း ဖြစ်ပါသည်။';
      }
      return chance == null
          ? 'According to $source, it is $temp°C. Rain probability is unavailable.'
          : 'According to $source, it is $temp°C with a $chance% chance of rain today.';
    } catch (_) {
      return isBurmese
          ? 'ရာသီဥတုအချက်အလက်ကို ယခု မရရှိနိုင်ပါ။ အင်တာနက်ချိတ်ဆက်မှုကို စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။'
          : 'Weather data is unavailable right now. Check your connection and try again.';
    }
  }

  Future<void> speakCurrentAnswer() async {
    final turn = state.currentTurn;
    if (turn == null || turn.answer.isEmpty) return;

    if (state.phase == VoiceAssistantPhase.speaking) {
      await stopSpeaking();
      return;
    }

    state = state.copyWith(
      phase: VoiceAssistantPhase.speaking,
      clearError: true,
    );

    try {
      await _playAudioOutput(
        AudioOutput(assetOrFilePath: turn.audioPath!, isAsset: turn.isAsset),
      );
    } catch (e) {
      state = state.copyWith(errorText: '$e');
    } finally {
      state = state.copyWith(phase: VoiceAssistantPhase.idle);
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _player.stop();
    } finally {
      state = state.copyWith(phase: VoiceAssistantPhase.idle);
    }
  }

  Future<void> _playAudioOutput(AudioOutput audio) async {
    try {
      await _player.play(audio.assetOrFilePath, isAsset: audio.isAsset);
    } finally {
      if (ref.mounted && state.phase == VoiceAssistantPhase.speaking) {
        state = state.copyWith(phase: VoiceAssistantPhase.idle);
      }
    }
  }
}

class AudioOutput {
  const AudioOutput({required this.assetOrFilePath, required this.isAsset});

  final String assetOrFilePath;
  final bool isAsset;
}

final voiceAssistantControllerProvider =
    NotifierProvider<VoiceAssistantController, VoiceAssistantState>(
      VoiceAssistantController.new,
    );
