import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:record/record.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/services/voice/offline_model_manager.dart';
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

const Map<String, int> _fallbackVoiceModelBytes = {
  'nara-sar': 449902513,
  'nara-mini-v1': 190044774,
  'gemma-3-4b-it-q4': 3341009216,
};

/// Human readable byte size used by the model download panel.
String formatVoiceBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  const kb = 1024;
  const mb = 1024 * 1024;
  const gb = 1024 * 1024 * 1024;
  if (bytes < kb) return '$bytes B';
  if (bytes < mb) return '${(bytes / kb).toStringAsFixed(0)} KB';
  if (bytes < gb) {
    final value = bytes / mb;
    return value >= 100
        ? '${value.toStringAsFixed(0)} MB'
        : '${value.toStringAsFixed(1)} MB';
  }
  return '${(bytes / gb).toStringAsFixed(2)} GB';
}

/// Download progress for one offline voice model bundle.
class VoiceModelProgress {
  const VoiceModelProgress({
    required this.key,
    required this.downloadedBytes,
    required this.totalBytes,
    required this.ready,
  });

  final String key;
  final int downloadedBytes;
  final int totalBytes;
  final bool ready;

  double get fraction {
    if (totalBytes <= 0) return ready ? 1 : 0;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }

  int get percent => (fraction * 100).round();

  int get remainingBytes {
    final left = totalBytes - downloadedBytes;
    return left < 0 ? 0 : left;
  }

  VoiceModelProgress copyWith({
    int? downloadedBytes,
    int? totalBytes,
    bool? ready,
  }) {
    return VoiceModelProgress(
      key: key,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      ready: ready ?? this.ready,
    );
  }
}

List<VoiceModelProgress> _initialVoiceModels() {
  return [
    for (final key in kRequiredVoiceModelKeys)
      VoiceModelProgress(
        key: key,
        downloadedBytes: 0,
        totalBytes: _fallbackVoiceModelBytes[key] ?? 0,
        ready: false,
      ),
  ];
}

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
    this.isDownloadPaused = false,
    this.downloadErrorText,
    this.downloadStatusLoaded = false,
    this.models = const [],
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
  final bool isDownloadPaused;
  final String? downloadErrorText;
  final bool downloadStatusLoaded;
  final List<VoiceModelProgress> models;

  bool get allModelsDownloaded =>
      models.isNotEmpty && models.every((model) => model.ready);

  bool get isDownloaded => isInitialized || allModelsDownloaded;

  bool get hasPartialDownload =>
      models.any((model) => !model.ready && model.downloadedBytes > 0);

  bool get hasDownloadError =>
      downloadErrorText != null && downloadErrorText!.isNotEmpty;

  /// A paused, failed or interrupted (but resumable) download. The floating
  /// download resource is visible only while this is true so completed
  /// downloads leave no UI trace.
  bool get showDownloadResource =>
      isDownloading ||
      isDownloadPaused ||
      hasDownloadError ||
      hasPartialDownload;

  int get totalModelBytes =>
      models.fold<int>(0, (sum, model) => sum + model.totalBytes);

  int get totalDownloadedBytes =>
      models.fold<int>(0, (sum, model) => sum + model.downloadedBytes);

  int get remainingDownloadBytes {
    final remaining = totalModelBytes - totalDownloadedBytes;
    return remaining < 0 ? 0 : remaining;
  }

  double get downloadFraction {
    final total = totalModelBytes;
    if (total <= 0) return 0;
    return (totalDownloadedBytes / total).clamp(0.0, 1.0);
  }

  int get downloadPercent => (downloadFraction * 100).round();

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
    bool? isDownloadPaused,
    String? downloadErrorText,
    bool? downloadStatusLoaded,
    List<VoiceModelProgress>? models,
    bool clearError = false,
    bool clearDownloadError = false,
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
      isDownloadPaused: isDownloadPaused ?? this.isDownloadPaused,
      downloadErrorText: clearDownloadError
          ? null
          : (downloadErrorText ?? this.downloadErrorText),
      downloadStatusLoaded: downloadStatusLoaded ?? this.downloadStatusLoaded,
      models: models ?? this.models,
    );
  }
}

class VoiceAssistantController extends Notifier<VoiceAssistantState> {
  final VoiceAudioPlayer _player = VoiceAudioPlayer();
  AudioRecorder? _recorder;
  bool _handlingMic = false;
  bool _isInitializing = false;
  bool _downloading = false;
  bool _pauseRequested = false;
  Future<void>? _downloadFuture;

  @override
  VoiceAssistantState build() {
    ref.onDispose(_player.dispose);
    ref.onDispose(() {
      _recorder?.dispose();
    });
    // Check installed models from disk without touching the network.
    Future<void>.microtask(() {
      if (ref.mounted) unawaited(refreshDownloadStatus());
    });
    return VoiceAssistantState(models: _initialVoiceModels());
  }

  /// Re-read on-device model status (fast: verified files use a size/mtime
  /// marker and partial `.part` files contribute to progress).
  Future<void> refreshDownloadStatus() async {
    if (_downloading) return;
    try {
      final statuses = await ref
          .read(voiceBackendProvider)
          .getOfflineDownloadStatus();
      if (!ref.mounted || _downloading) return;
      final byKey = {for (final status in statuses) status.key: status};
      final models = <VoiceModelProgress>[];
      for (final key in kRequiredVoiceModelKeys) {
        final status = byKey[key];
        if (status == null) {
          models.add(
            VoiceModelProgress(
              key: key,
              downloadedBytes: 0,
              totalBytes: _fallbackVoiceModelBytes[key] ?? 0,
              ready: false,
            ),
          );
          continue;
        }
        models.add(
          VoiceModelProgress(
            key: key,
            downloadedBytes: status.downloadedBytes,
            totalBytes: status.totalBytes > 0
                ? status.totalBytes
                : (_fallbackVoiceModelBytes[key] ?? 0),
            ready: status.ready,
          ),
        );
      }
      final total = models.fold<int>(0, (sum, m) => sum + m.totalBytes);
      final downloaded = models.fold<int>(
        0,
        (sum, m) => sum + m.downloadedBytes,
      );
      final allReady = models.every((m) => m.ready);
      state = state.copyWith(
        models: models,
        downloadedBytes: downloaded,
        downloadTotalBytes: total,
        downloadStatusLoaded: true,
        isDownloadPaused: state.isDownloadPaused && !allReady,
        clearDownloadError: allReady,
      );
    } catch (_) {
      if (!ref.mounted || _downloading) return;
      // Manifest fallback sizes keep the download UI usable even if storage
      // status cannot be read right now.
      state = state.copyWith(downloadStatusLoaded: true);
    }
  }

  void _applyDownloadProgress(String key, int received, int total) {
    if (!ref.mounted) return;
    final next = <VoiceModelProgress>[];
    var found = false;
    for (final model in state.models) {
      if (model.key == key) {
        found = true;
        final totalBytes = total > 0 ? total : model.totalBytes;
        final downloaded = totalBytes > 0
            ? received.clamp(0, totalBytes)
            : received;
        next.add(
          model.copyWith(
            downloadedBytes: downloaded,
            totalBytes: totalBytes,
            ready: totalBytes > 0 && downloaded >= totalBytes,
          ),
        );
      } else {
        next.add(model);
      }
    }
    if (!found) {
      final totalBytes = total > 0
          ? total
          : (_fallbackVoiceModelBytes[key] ?? 0);
      final downloaded = totalBytes > 0
          ? received.clamp(0, totalBytes)
          : received;
      next.add(
        VoiceModelProgress(
          key: key,
          downloadedBytes: downloaded,
          totalBytes: totalBytes,
          ready: totalBytes > 0 && downloaded >= totalBytes,
        ),
      );
    }
    final totalAll = next.fold<int>(0, (sum, m) => sum + m.totalBytes);
    final downloadedAll = next.fold<int>(
      0,
      (sum, m) => sum + m.downloadedBytes,
    );
    state = state.copyWith(
      models: next,
      downloadModel: key,
      downloadedBytes: downloadedAll,
      downloadTotalBytes: totalAll,
      downloadStatusLoaded: true,
    );
  }

  /// Explicitly start (or continue) downloading all required voice models.
  /// Existing verified files and `.part` files are reused instead of being
  /// downloaded again.
  Future<void> startDownload() async {
    if (_downloading) return;
    if (state.allModelsDownloaded) {
      await refreshDownloadStatus();
      if (state.allModelsDownloaded) return;
    }
    final future = _runDownload();
    _downloadFuture = future;
    await future;
  }

  Future<void> _runDownload() async {
    if (_downloading) return;
    _downloading = true;
    _pauseRequested = false;
    state = state.copyWith(
      phase: VoiceAssistantPhase.initializing,
      isDownloading: true,
      isDownloadPaused: false,
      initProgress: 0,
      clearError: true,
      clearDownloadError: true,
    );
    var paused = false;
    var failed = false;
    try {
      final backend = ref.read(voiceBackendProvider);
      await backend.downloadOfflineModels((model, received, total) {
        if (_pauseRequested) return;
        _applyDownloadProgress(model, received, total);
      });
    } on ModelDownloadPaused {
      paused = true;
    } catch (e) {
      failed = true;
      debugPrint('Voice model download failed: $e');
    } finally {
      _downloading = false;
      _downloadFuture = null;
    }
    if (!ref.mounted) return;
    if (paused) {
      state = state.copyWith(
        isDownloading: false,
        isDownloadPaused: true,
        phase: VoiceAssistantPhase.idle,
        initProgress: 0,
        clearDownloadError: true,
      );
    } else if (failed) {
      state = state.copyWith(
        isDownloading: false,
        isDownloadPaused: false,
        phase: VoiceAssistantPhase.idle,
        initProgress: 0,
        downloadErrorText: _tr(
          'Download failed. Check your connection and tap Retry — saved progress is kept.',
          'ဒေါင်းလုဒ် မအောင်မြင်ပါ။ အင်တာနက် စစ်ဆေးပြီး ထပ်စမ်းပါ — သိမ်းထားသည့် တိုးတက်မှု မပျောက်ပါ။',
        ),
      );
    } else {
      state = state.copyWith(
        isDownloading: false,
        isDownloadPaused: false,
        phase: VoiceAssistantPhase.idle,
        initProgress: 0,
        clearDownloadError: true,
      );
    }
    await refreshDownloadStatus();
    if (paused && ref.mounted) {
      state = state.copyWith(isDownloadPaused: true);
    }
  }

  /// Pause the active download; partial `.part` files stay on disk.
  Future<void> pauseDownload() async {
    if (!_downloading) return;
    _pauseRequested = true;
    state = state.copyWith(isDownloadPaused: true);
    ref.read(voiceBackendProvider).pauseOfflineDownloads();
    final future = _downloadFuture;
    if (future != null) await future;
  }

  /// Continue a paused, failed, or app-restart-interrupted download from the
  /// saved `.part` byte offset.
  Future<void> continueDownload() async {
    if (_downloading) return;
    state = state.copyWith(
      isDownloadPaused: false,
      clearError: true,
      clearDownloadError: true,
    );
    await startDownload();
  }

  /// Retry a failed download. Already saved bytes are reused.
  Future<void> retryDownload() => continueDownload();

  /// Continue a paused or interrupted download from the saved byte offset.
  Future<void> resumeDownload() => continueDownload();

  /// Initialize offline models runtime. Models must already be downloaded;
  /// this never starts a download implicitly.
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
        if (!ref.mounted) return;
        state = state.copyWith(
          phase: VoiceAssistantPhase.idle,
          initProgress: 0.0,
          isInitialized: false,
          errorText: _tr(
            'Download voice help first.',
            'အသံအကူအညီကို ဦးစွာ ဒေါင်းလုဒ်လုပ်ပါ။',
          ),
        );
        return;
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
        errorText: _tr(
          'Could not start voice help. Please try again.',
          'အသံအကူအညီ စတင်၍မရပါ။ ထပ်စမ်းပါ။',
        ),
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
        state.phase == VoiceAssistantPhase.thinking ||
        state.isDownloading) {
      return;
    }
    _handlingMic = true;
    String? recordingPath;
    try {
      if (state.phase == VoiceAssistantPhase.idle) {
        final recorder = _recorder ??= AudioRecorder();
        if (!await recorder.hasPermission()) {
          throw StateError(
            _tr(
              'Microphone permission is required. Enable it and try again.',
              'မိုက်ခရိုဖုန်းခွင့်ပြုချက် လိုအပ်ပါသည်။ ဖွင့်ပြီး ထပ်စမ်းပါ။',
            ),
          );
        }
        if (!state.isInitialized) {
          if (!state.downloadStatusLoaded) {
            await refreshDownloadStatus();
          }
          if (!state.isDownloaded) {
            if (ref.mounted) {
              state = state.copyWith(
                errorText: _tr(
                  'Download voice help first.',
                  'အသံအကူအညီကို ဦးစွာ ဒေါင်းလုဒ်လုပ်ပါ။',
                ),
              );
            }
            return;
          }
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
          _tr(
            'No recording was saved. Please try again.',
            'အသံဖမ်းယူမှု မသိမ်းနိုင်ပါ။ ထပ်စမ်းပါ။',
          ),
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
          errorText: e is StateError
              ? e.message
              : _tr(
                  'Voice help could not answer. Please try again.',
                  'အသံအကူအညီ ဖြေကြား၍မရပါ။ ထပ်စမ်းပါ။',
                ),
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

  String _tr(String en, String my) {
    final code = ref.read(localeControllerProvider).languageCode;
    return code == 'my' ? my : en;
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
          ? (isBurmese ? 'သိမ်းထားသော ရာသီဥတု' : 'saved weather')
          : (isBurmese ? 'လက်ရှိ ရာသီဥတု' : 'current weather');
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
          : 'Weather is unavailable right now. Check your connection and try again.';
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
      state = state.copyWith(
        errorText: _tr(
          'Could not play the spoken reply. Please try again.',
          'အသံပြန်ဖြေမှုကို ဖွင့်၍မရပါ။ ထပ်စမ်းပါ။',
        ),
      );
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
