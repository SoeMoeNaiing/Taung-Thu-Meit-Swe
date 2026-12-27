import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';

import 'offline_model_manager.dart';

/// Result of one generation on the shared Gemma llama.cpp engine.
class GemmaEngineResult {
  const GemmaEngineResult({
    required this.text,
    this.thinking = '',
    this.finishReason,
    this.promptTokens,
    this.completionTokens,
  });

  final String text;
  final String thinking;
  final String? finishReason;
  final int? promptTokens;
  final int? completionTokens;
}

/// Runtime capabilities exposed by the shared Gemma engine.
class GemmaCapabilities {
  const GemmaCapabilities({
    required this.isSupported,
    required this.supportsVision,
    this.unsupportedReason,
  });

  final bool isSupported;
  final bool supportsVision;
  final String? unsupportedReason;
}

/// Minimal adapter over [LlamaEngine] so the shared loader and vision service
/// can be unit-tested without loading multi-gigabyte weights.
abstract class GemmaEngineAdapter {
  Future<GemmaCapabilities> get capabilities;

  Future<GemmaEngineResult> create({
    required List<LlamaChatMessage> messages,
    required int maxTokens,
    required double temperature,
    required bool enableThinking,
  });

  Future<void> dispose();
}

typedef GemmaEngineLoader = Future<GemmaEngineAdapter> Function({
  required String modelPath,
  String? projectorPath,
  required int contextSize,
});

/// Owns the single Gemma engine used by offline voice text generation and
/// offline disease image analysis. Sharing one loaded engine avoids keeping
/// two copies of the ~3.3 GB text model + projector stack in memory.
class GemmaEngineService {
  GemmaEngineService._()
    : modelManager = null,
      loader = null,
      contextSize = defaultContextSize;

  @visibleForTesting
  GemmaEngineService.forTesting({
    required this.modelManager,
    required this.loader,
    this.contextSize = defaultContextSize,
  });

  static final GemmaEngineService instance = GemmaEngineService._();

  static const String modelKey = 'gemma-3-4b-it-q4';
  static const int defaultContextSize = 3072;

  final OfflineModelManager? modelManager;
  final GemmaEngineLoader? loader;
  final int contextSize;

  GemmaEngineAdapter? _adapter;
  Future<GemmaEngineAdapter>? _loading;

  bool get isLoaded => _adapter != null;

  Future<GemmaEngineAdapter> ensureLoaded() {
    final existing = _adapter;
    if (existing != null) return Future.value(existing);
    final inFlight = _loading;
    if (inFlight != null) return inFlight;
    final future = _load()
        .then((adapter) {
          _adapter = adapter;
          return adapter;
        })
        .whenComplete(() {
          _loading = null;
        });
    _loading = future;
    return future;
  }

  Future<GemmaEngineAdapter> _load() async {
    final manager = modelManager ?? OfflineModelManager.instance;
    final paths = await manager.getModelPaths(modelKey);
    final engineLoader = loader ?? loadLlamaCppGemmaEngine;
    return engineLoader(
      modelPath: paths.modelPath,
      projectorPath: paths.projectorPath,
      contextSize: contextSize,
    );
  }

  Future<GemmaCapabilities> capabilities() async {
    final adapter = await ensureLoaded();
    return adapter.capabilities;
  }

  Future<bool> supportsVision() async {
    final caps = await capabilities();
    return caps.isSupported && caps.supportsVision;
  }

  Future<GemmaEngineResult> complete({
    required List<LlamaChatMessage> messages,
    required int maxTokens,
    double temperature = 0.3,
    bool enableThinking = false,
  }) async {
    final adapter = await ensureLoaded();
    return adapter.create(
      messages: messages,
      maxTokens: maxTokens,
      temperature: temperature,
      enableThinking: enableThinking,
    );
  }

  Future<void> dispose() async {
    final adapter = _adapter;
    _adapter = null;
    _loading = null;
    await adapter?.dispose();
  }
}

Future<GemmaEngineAdapter> loadLlamaCppGemmaEngine({
  required String modelPath,
  String? projectorPath,
  required int contextSize,
}) async {
  final engine = await LlamaEngine.load(
    LlamaModel(
      ModelSource.path(modelPath),
      projector: projectorPath == null ? null : ModelSource.path(projectorPath),
    ),
    params: ModelParams(contextSize: contextSize, device: ComputeDevice.cpu),
  );
  return _LlamaCppGemmaEngineAdapter(engine);
}

class _LlamaCppGemmaEngineAdapter implements GemmaEngineAdapter {
  _LlamaCppGemmaEngineAdapter(this._engine);

  final LlamaEngine _engine;

  @override
  Future<GemmaCapabilities> get capabilities async {
    final caps = await _engine.capabilities;
    return GemmaCapabilities(
      isSupported: caps.isSupported,
      supportsVision: caps.supportsVision,
      unsupportedReason: caps.unsupportedReason,
    );
  }

  @override
  Future<GemmaEngineResult> create({
    required List<LlamaChatMessage> messages,
    required int maxTokens,
    required double temperature,
    required bool enableThinking,
  }) async {
    final completion = await _engine
        .create(
          messages,
          enableThinking: enableThinking,
          params: GenerationParams(maxTokens: maxTokens, temp: temperature),
        )
        .collect();
    return GemmaEngineResult(
      text: completion.text,
      thinking: completion.thinking,
      finishReason: completion.finishReason?.wireValue,
      promptTokens: completion.usage?.promptTokens,
      completionTokens: completion.usage?.completionTokens,
    );
  }

  @override
  Future<void> dispose() => _engine.dispose();
}
