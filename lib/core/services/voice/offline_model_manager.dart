/// Downloads complete model bundles into separate repository directories,
/// with resumable HTTP range downloads, pause/resume and fast verification.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The offline voice assistant needs these three bundles to run fully offline.
const List<String> kRequiredVoiceModelKeys = [
  'nara-sar',
  'nara-mini-v1',
  'gemma-3-4b-it-q4',
];

/// Thrown when the user pauses an in-progress download. The `.part` file is
/// kept so the next download continues from the same byte offset.
class ModelDownloadPaused implements Exception {
  const ModelDownloadPaused(this.modelKey);

  final String modelKey;

  @override
  String toString() => 'Download paused: $modelKey';
}

/// On-disk locations for a downloaded model bundle. [projectorPath] is the
/// multimodal projector GGUF when the bundle has one, such as Gemma 3 vision.
class ModelPaths {
  const ModelPaths({required this.modelPath, this.projectorPath});

  final String modelPath;
  final String? projectorPath;

  bool get hasProjector => projectorPath != null;
}

/// Per-file installation state of a bundle without starting a download.
class ModelAvailability {
  const ModelAvailability({
    required this.modelPath,
    required this.modelReady,
    this.projectorPath,
    this.projectorReady = false,
  });

  final String modelPath;
  final bool modelReady;
  final String? projectorPath;
  final bool projectorReady;

  bool get hasProjector => projectorPath != null;

  bool get ready => modelReady && (!hasProjector || projectorReady);
}

/// Snapshot of one model's on-device download progress.
class ModelDownloadStatus {
  const ModelDownloadStatus({
    required this.key,
    required this.downloadedBytes,
    required this.totalBytes,
    required this.ready,
    required this.partialBytes,
  });

  final String key;
  final int downloadedBytes;
  final int totalBytes;
  final bool ready;
  final int partialBytes;

  double get fraction {
    if (totalBytes <= 0) return ready ? 1 : 0;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }
}

class _DownloadHandle {
  bool pauseRequested = false;
  Future<void> Function()? onPause;
}

class _IncompleteDownloadException implements Exception {
  const _IncompleteDownloadException();
}

class _RetryableHttpException implements Exception {
  const _RetryableHttpException(this.message, this.uri);

  final String message;
  final Uri uri;
}

const List<Duration> _defaultRetryDelays = [
  Duration(seconds: 1),
  Duration(seconds: 3),
];

class OfflineModelManager {
  OfflineModelManager._() : retryDelays = _defaultRetryDelays;

  static final instance = OfflineModelManager._();

  /// Injectable storage and transport for download/integrity contract tests.
  ///
  /// [retryDelays] controls automatic retries for transient network failures.
  /// Tests can pass an empty list to test manual resume, or zero durations to
  /// exercise the retry loop without waiting.
  OfflineModelManager.forTesting({
    required Directory directory,
    required http.Client this._client,
    required Map<String, ModelInfo> this._models,
    this.retryDelays = _defaultRetryDelays,
  }) : _modelsDir = directory;

  Directory? _modelsDir;
  http.Client? _client;
  Map<String, ModelInfo>? _models;

  /// Delays between automatic retries for transient download failures.
  final List<Duration> retryDelays;
  final Map<String, Future<ModelPaths>> _pending = {};
  final Map<String, _DownloadHandle> _active = {};

  Future<Map<String, ModelInfo>> get models async {
    if (_models != null) return _models!;
    final manifest = jsonDecode(
      await rootBundle.loadString('assets/voice/models.json'),
    ) as Map<String, dynamic>;
    return _models = manifest.map(
      (key, value) =>
          MapEntry(key, ModelInfo.fromJson(key, value as Map<String, dynamic>)),
    );
  }

  Future<Directory> get _directory async {
    if (_modelsDir != null) return _modelsDir!;
    const configured = String.fromEnvironment('NARA_MODELS_DIR');
    final development = Directory(p.absolute('.dart_tool', 'nara-models'));
    _modelsDir = configured.isNotEmpty
        ? Directory(configured)
        : await development.exists()
        ? development
        : Directory(
            p.join(
              (await getApplicationDocumentsDirectory()).path,
              'taung_thu_meit_swe',
              'models',
            ),
          );
    await _modelsDir!.create(recursive: true);
    return _modelsDir!;
  }

  /// Downloads (if needed) and resolves every file in a model bundle.
  Future<ModelPaths> getModelPaths(String key) => _pending.putIfAbsent(
    key,
    () => _runDownload(key, null).whenComplete(() {
      _pending.remove(key);
    }),
  );

  /// Downloads (if needed) and returns the main model file path. Keeps the
  /// legacy first/model file contract for text-only callers.
  Future<String> getModelPath(String key) async =>
      (await getModelPaths(key)).modelPath;

  /// Download a model with progress updates for the whole model bundle
  /// (bytes received / total bytes across all its files).
  Future<String> getModelPathWithProgress(
    String key,
    void Function(int received, int total)? onProgress,
  ) {
    return _pending
        .putIfAbsent(
          key,
          () => _runDownload(key, onProgress).whenComplete(() {
            _pending.remove(key);
          }),
        )
        .then((paths) => paths.modelPath);
  }

  Future<ModelPaths> _runDownload(
    String key,
    void Function(int received, int total)? onProgress,
  ) {
    final handle = _DownloadHandle();
    _active[key] = handle;
    return _getModelPathsWithProgress(key, onProgress, handle).whenComplete(() {
      if (identical(_active[key], handle)) _active.remove(key);
    });
  }

  /// Requests all active downloads (or one specific model) to pause. The
  /// partial `.part` file is kept; the in-flight future throws
  /// [ModelDownloadPaused].
  void pauseDownloads([String? key]) {
    for (final entry in _active.entries) {
      if (key != null && entry.key != key) continue;
      final handle = entry.value;
      if (handle.pauseRequested) continue;
      handle.pauseRequested = true;
      final callback = handle.onPause;
      if (callback != null) unawaited(callback());
    }
  }

  bool isDownloading(String key) => _pending.containsKey(key);

  Future<ModelPaths> _getModelPathsWithProgress(
    String key,
    void Function(int received, int total)? onProgress,
    _DownloadHandle handle,
  ) async {
    final info = (await models)[key];
    if (info == null) throw ArgumentError('Unknown model: $key');
    final directory = Directory(p.join((await _directory).path, key));
    final totalModel = info.files.fold<int>(
      0,
      (sum, file) => sum + (file.sizeBytes ?? 0),
    );
    var completedBytes = 0;
    for (final artifact in info.files) {
      if (handle.pauseRequested) throw ModelDownloadPaused(key);
      final file = File(p.join(directory.path, artifact.path));
      if (await _valid(file, artifact, cacheMarker: true)) {
        completedBytes += artifact.sizeBytes ?? await file.length();
        onProgress?.call(completedBytes, totalModel);
        continue;
      }
      await _download(
        info,
        artifact,
        file,
        handle,
        onProgress: onProgress,
        baseBytes: completedBytes,
        totalModelBytes: totalModel,
      );
      completedBytes += artifact.sizeBytes ?? await file.length();
      onProgress?.call(completedBytes, totalModel);
    }
    return _resolvePaths(directory.path, info);
  }

  ModelPaths _resolvePaths(String directory, ModelInfo info) {
    final model = info.modelArtifact;
    final projector = info.projectorArtifact;
    return ModelPaths(
      modelPath: p.join(
        directory,
        model?.path ?? (info.files.isEmpty ? '' : info.files.first.path),
      ),
      projectorPath: projector == null
          ? null
          : p.join(directory, projector.path),
    );
  }

  Future<String> getModelDirectory(String key) async {
    await getModelPath(key);
    return p.join((await _directory).path, key);
  }

  Future<bool> _valid(
    File file,
    ModelArtifact artifact, {
    bool cacheMarker = false,
  }) async {
    if (!await file.exists()) {
      await _clearMarker(file);
      return false;
    }
    final length = await file.length();
    // Empty __init__.py is legitimate. Never accept empty model weights.
    if (artifact.sizeBytes != null && length != artifact.sizeBytes) {
      await _clearMarker(file);
      return false;
    }
    if (length == 0 && artifact.sizeBytes != 0) {
      await _clearMarker(file);
      return false;
    }
    final expectedHash = artifact.sha256Hex;
    if (expectedHash == null) return true;

    final marker = File('${file.path}.verified');
    if (await marker.exists()) {
      try {
        final parts = (await marker.readAsString()).split(':');
        final mtime = (await file.lastModified()).millisecondsSinceEpoch;
        if (parts.length == 3 &&
            parts[0] == '$length' &&
            parts[1] == '$mtime' &&
            parts[2] == expectedHash) {
          return true;
        }
      } catch (_) {
        // Ignore unreadable/stale markers and verify the real hash below.
      }
    }

    final digest = await sha256.bind(file.openRead()).first;
    if (digest.toString() != expectedHash) {
      await _clearMarker(file);
      return false;
    }
    if (cacheMarker) await _writeMarker(file, artifact);
    return true;
  }

  /// Quick check used for download progress display. A previously verified
  /// file is trusted via its marker; unverified files still require an exact
  /// size match. Full integrity is confirmed before models are initialized.
  Future<bool> _present(File file, ModelArtifact artifact) async {
    if (!await file.exists()) return false;
    final length = await file.length();
    if (artifact.sizeBytes != null && length != artifact.sizeBytes) {
      return false;
    }
    if (length == 0 && artifact.sizeBytes != 0) return false;
    final expectedHash = artifact.sha256Hex;
    if (expectedHash == null) return true;
    final marker = File('${file.path}.verified');
    if (!await marker.exists()) return true;
    try {
      final parts = (await marker.readAsString()).split(':');
      final mtime = (await file.lastModified()).millisecondsSinceEpoch;
      return parts.length == 3 &&
          parts[0] == '$length' &&
          parts[1] == '$mtime' &&
          parts[2] == expectedHash;
    } catch (_) {
      return true;
    }
  }

  Future<void> _writeMarker(File file, ModelArtifact artifact) async {
    final hash = artifact.sha256Hex;
    if (hash == null) return;
    try {
      final length = await file.length();
      final mtime = (await file.lastModified()).millisecondsSinceEpoch;
      await File('${file.path}.verified')
          .writeAsString('$length:$mtime:$hash', flush: true);
    } catch (_) {
      // A marker is only a cache; failure just means the next verify re-hashes.
    }
  }

  Future<void> _clearMarker(File file) async {
    try {
      final marker = File('${file.path}.verified');
      if (await marker.exists()) await marker.delete();
    } catch (_) {}
  }

  bool _isRetryableDownloadError(Object error) {
    return error is _IncompleteDownloadException ||
        error is _RetryableHttpException ||
        error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException ||
        error is HandshakeException ||
        error is TlsException;
  }

  Future<void> _waitBeforeRetry(
    Duration delay,
    _DownloadHandle handle,
    String modelKey,
  ) async {
    var remaining = delay;
    const step = Duration(milliseconds: 50);
    while (remaining > Duration.zero) {
      if (handle.pauseRequested) throw ModelDownloadPaused(modelKey);
      final chunk = remaining > step ? step : remaining;
      await Future<void>.delayed(chunk);
      remaining -= chunk;
    }
    if (handle.pauseRequested) throw ModelDownloadPaused(modelKey);
  }

  Future<void> _download(
    ModelInfo info,
    ModelArtifact artifact,
    File file,
    _DownloadHandle handle, {
    required void Function(int received, int total)? onProgress,
    required int baseBytes,
    required int totalModelBytes,
  }) async {
    await file.parent.create(recursive: true);
    var failures = 0;
    while (true) {
      if (handle.pauseRequested) throw ModelDownloadPaused(info.name);
      try {
        await _downloadOnce(
          info,
          artifact,
          file,
          handle,
          onProgress: onProgress,
          baseBytes: baseBytes,
          totalModelBytes: totalModelBytes,
        );
        return;
      } on ModelDownloadPaused {
        rethrow;
      } catch (error) {
        if (handle.pauseRequested) throw ModelDownloadPaused(info.name);
        final canRetry =
            _isRetryableDownloadError(error) && failures < retryDelays.length;
        if (!canRetry) {
          if (error is _IncompleteDownloadException) {
            throw StateError(
              'Incomplete or corrupt download: ${info.name}/${artifact.path}. Retry setup.',
            );
          }
          if (error is _RetryableHttpException) {
            throw HttpException(error.message, uri: error.uri);
          }
          rethrow;
        }
        final delay = retryDelays[failures];
        failures++;
        await _waitBeforeRetry(delay, handle, info.name);
      }
    }
  }

  Future<void> _downloadOnce(
    ModelInfo info,
    ModelArtifact artifact,
    File file,
    _DownloadHandle handle, {
    required void Function(int received, int total)? onProgress,
    required int baseBytes,
    required int totalModelBytes,
  }) async {
    final partial = File('${file.path}.part');
    final url = Uri.https(
      'huggingface.co',
      '/${info.huggingFaceRepo}/resolve/${info.revision}/${artifact.path}',
    );

    while (true) {
      if (handle.pauseRequested) throw ModelDownloadPaused(info.name);
      var existing = await partial.exists() ? await partial.length() : 0;

      if (artifact.sizeBytes != null &&
          existing > 0 &&
          existing > artifact.sizeBytes!) {
        await partial.delete();
        existing = 0;
      }
      if (existing > 0 &&
          artifact.sizeBytes != null &&
          existing == artifact.sizeBytes) {
        if (await _valid(partial, artifact)) {
          await _commitPartial(partial, file, artifact);
          onProgress?.call(
            baseBytes + (artifact.sizeBytes ?? existing),
            totalModelBytes,
          );
          return;
        }
        await partial.delete();
        existing = 0;
      }

      final client = _client ?? http.Client();
      final ownsClient = _client == null;
      final request = http.Request('GET', url)..followRedirects = true;
      if (existing > 0) {
        request.headers['Range'] = 'bytes=$existing-';
      }
      http.StreamedResponse response;
      try {
        handle.onPause = () async {
          if (ownsClient) client.close();
        };
        response = await client
            .send(request)
            .timeout(const Duration(seconds: 120));
      } catch (error) {
        handle.onPause = null;
        if (ownsClient) client.close();
        if (handle.pauseRequested) throw ModelDownloadPaused(info.name);
        rethrow;
      }

      if (handle.pauseRequested) {
        handle.onPause = null;
        unawaited(response.stream.drain<void>().catchError((_) {}));
        if (ownsClient) client.close();
        throw ModelDownloadPaused(info.name);
      }

      if (response.statusCode == 416 && existing > 0) {
        await response.stream.drain<void>().catchError((_) {});
        handle.onPause = null;
        if (ownsClient) client.close();
        if (await _valid(partial, artifact)) {
          await _commitPartial(partial, file, artifact);
          onProgress?.call(
            baseBytes + (artifact.sizeBytes ?? existing),
            totalModelBytes,
          );
          return;
        }
        await partial.delete();
        continue;
      }

      if (response.statusCode == 206 && existing > 0) {
        // Resume from the byte offset already on disk.
      } else if (response.statusCode == 200) {
        if (existing > 0) {
          await partial.delete();
          existing = 0;
        }
      } else {
        final code = response.statusCode;
        await response.stream.drain<void>().catchError((_) {});
        handle.onPause = null;
        if (ownsClient) client.close();
        if (handle.pauseRequested) throw ModelDownloadPaused(info.name);
        final message =
            'Failed to download ${info.name}/${artifact.path}: HTTP $code';
        if (code == 408 || code == 429 || code >= 500) {
          throw _RetryableHttpException(message, url);
        }
        if (code == 404 || (code >= 400 && code < 500)) {
          if (await partial.exists()) await partial.delete();
        }
        throw HttpException(message, uri: url);
      }

      final sink = partial.openWrite(
        mode: existing > 0 ? FileMode.append : FileMode.write,
      );
      final done = Completer<void>();
      var received = existing;
      var stopped = false;
      var sinkClosed = false;
      late StreamSubscription<List<int>> subscription;

      Future<void> closeSink() async {
        if (sinkClosed) return;
        sinkClosed = true;
        try {
          await sink.flush();
        } catch (_) {}
        try {
          await sink.close();
        } catch (_) {}
      }

      handle.onPause = () async {
        if (stopped) return;
        stopped = true;
        await subscription.cancel();
        await closeSink();
        if (!done.isCompleted) {
          done.completeError(ModelDownloadPaused(info.name));
        }
      };

      final expectedTotal = existing + (response.contentLength ?? 0);
      final progressTotal = totalModelBytes > 0
          ? totalModelBytes
          : (artifact.sizeBytes ?? expectedTotal);

      subscription = response.stream.listen(
        (chunk) {
          if (stopped) return;
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(baseBytes + received, progressTotal);
        },
        onDone: () async {
          if (stopped) return;
          await closeSink();
          if (!done.isCompleted) done.complete();
        },
        onError: (Object error, StackTrace stack) async {
          if (stopped) return;
          stopped = true;
          await closeSink();
          if (!done.isCompleted) done.completeError(error, stack);
        },
        cancelOnError: true,
      );

      try {
        await done.future;
      } catch (error) {
        handle.onPause = null;
        if (ownsClient) client.close();
        if (error is ModelDownloadPaused || handle.pauseRequested) {
          // Keep `.part` so the next resume continues from this byte offset.
          if (await partial.exists()) {
            final partialLength = await partial.length();
            if (partialLength > 0) {
              onProgress?.call(
                baseBytes +
                    math.min(
                      partialLength,
                      artifact.sizeBytes ?? partialLength,
                    ),
                progressTotal,
              );
            }
          }
          throw ModelDownloadPaused(info.name);
        }
        // Network interruptions keep the partial file for resume.
        rethrow;
      }
      handle.onPause = null;
      if (ownsClient) client.close();

      if (artifact.sizeBytes != null && received < artifact.sizeBytes!) {
        // Keep `.part` so the next attempt continues from the saved offset.
        throw const _IncompleteDownloadException();
      }
      final length = await partial.length();
      if (artifact.sizeBytes != null && length < artifact.sizeBytes!) {
        throw const _IncompleteDownloadException();
      }
      if (!await _valid(partial, artifact)) {
        await partial.delete();
        throw StateError(
          'Incomplete or corrupt download: ${info.name}/${artifact.path}. Retry setup.',
        );
      }
      await _commitPartial(partial, file, artifact);
      onProgress?.call(baseBytes + length, progressTotal);
      return;
    }
  }

  Future<void> _commitPartial(
    File partial,
    File file,
    ModelArtifact artifact,
  ) async {
    await _clearMarker(file);
    if (await file.exists()) await file.delete();
    await partial.rename(file.path);
    await _writeMarker(file, artifact);
  }

  Future<bool> isModelAvailable(String key) async =>
      (await modelAvailability(key)).ready;

  /// Checks each artifact of a bundle on disk without downloading anything.
  /// Distinguishes a missing model file from a missing projector so vision
  /// callers can show a clear error and the download panel can resume.
  Future<ModelAvailability> modelAvailability(String key) async {
    final info = (await models)[key];
    if (info == null) {
      return const ModelAvailability(modelPath: '', modelReady: false);
    }
    final directory = p.join((await _directory).path, key);
    final model = info.modelArtifact;
    final modelPath = p.join(directory, model?.path ?? '');
    final modelReady =
        model != null &&
        await _valid(File(modelPath), model, cacheMarker: true);
    final projector = info.projectorArtifact;
    final projectorPath = projector == null
        ? null
        : p.join(directory, projector.path);
    final projectorReady =
        projector != null &&
        await _valid(File(projectorPath!), projector, cacheMarker: true);
    return ModelAvailability(
      modelPath: modelPath,
      modelReady: modelReady,
      projectorPath: projectorPath,
      projectorReady: projectorReady,
    );
  }

  /// Detailed per-model byte progress, including resumable `.part` files.
  Future<List<ModelDownloadStatus>> downloadStatus({
    List<String> keys = kRequiredVoiceModelKeys,
  }) async {
    final infoMap = await models;
    final directory = await _directory;
    final result = <ModelDownloadStatus>[];
    for (final key in keys) {
      final info = infoMap[key];
      if (info == null) continue;
      var total = 0;
      var downloaded = 0;
      var partialBytes = 0;
      var ready = true;
      for (final artifact in info.files) {
        final expected = artifact.sizeBytes ?? 0;
        total += expected;
        final file = File(p.join(directory.path, key, artifact.path));
        if (await _present(file, artifact)) {
          final length = await file.length();
          downloaded += expected > 0 ? expected : length;
          continue;
        }
        ready = false;
        final part = File('${file.path}.part');
        if (await part.exists()) {
          final partLength = await part.length();
          final counted = expected > 0
              ? math.min(partLength, expected)
              : partLength;
          partialBytes += counted;
          downloaded += counted;
        }
      }
      result.add(
        ModelDownloadStatus(
          key: key,
          downloadedBytes: downloaded,
          totalBytes: total,
          ready: ready,
          partialBytes: partialBytes,
        ),
      );
    }
    return result;
  }
}

enum ModelArtifactRole {
  model,
  projector;

  static ModelArtifactRole parse(String? raw, {String? path}) {
    final value = raw?.trim().toLowerCase();
    if (value == 'projector' || value == 'mmproj' || value == 'vision') {
      return projector;
    }
    if (value == 'model' || value == 'weights' || value == 'text') {
      return model;
    }
    if (path != null && _looksLikeProjectorPath(path)) return projector;
    return model;
  }
}

bool _looksLikeProjectorPath(String path) {
  final name = p.basename(path).toLowerCase();
  return name.startsWith('mmproj') || name.contains('mmproj');
}

class ModelInfo {
  const ModelInfo({
    required this.name,
    required this.huggingFaceRepo,
    required this.revision,
    required this.files,
  });

  factory ModelInfo.fromJson(String name, Map<String, dynamic> json) =>
      ModelInfo(
        name: name,
        huggingFaceRepo: json['repo'] as String,
        revision: json['revision'] as String,
        files: (json['files'] as List).map((value) {
          final path = value['path'] as String;
          return ModelArtifact(
            path: path,
            sizeBytes: value['size'] as int?,
            sha256Hex: value['sha256'] as String?,
            role: ModelArtifactRole.parse(value['role'] as String?, path: path),
          );
        }).toList(),
      );

  final String name;
  final String huggingFaceRepo;
  final String revision;
  final List<ModelArtifact> files;

  ModelArtifact? get modelArtifact {
    for (final file in files) {
      if (!file.isProjector) return file;
    }
    return files.isEmpty ? null : files.first;
  }

  ModelArtifact? get projectorArtifact {
    for (final file in files) {
      if (file.isProjector) return file;
    }
    return null;
  }

  bool get hasProjector => projectorArtifact != null;
}

class ModelArtifact {
  const ModelArtifact({
    required this.path,
    this.sizeBytes,
    this.sha256Hex,
    this.role = ModelArtifactRole.model,
  });

  final String path;
  final int? sizeBytes;
  final String? sha256Hex;
  final ModelArtifactRole role;

  bool get isProjector =>
      role == ModelArtifactRole.projector || _looksLikeProjectorPath(path);
}
