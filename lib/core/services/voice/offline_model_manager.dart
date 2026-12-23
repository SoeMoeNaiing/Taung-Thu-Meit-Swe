/// Downloads complete model bundles into separate repository directories.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class OfflineModelManager {
  OfflineModelManager._();
  static final instance = OfflineModelManager._();

  /// Injectable storage and transport for download/integrity contract tests.
  OfflineModelManager.forTesting({
    required Directory directory,
    required http.Client this._client,
    required Map<String, ModelInfo> this._models,
  }) : _modelsDir = directory;

  Directory? _modelsDir;
  http.Client? _client;
  Map<String, ModelInfo>? _models;
  final Map<String, Future<String>> _pending = {};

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

  Future<String> getModelPath(String key) => _pending.putIfAbsent(
    key,
    () => _getModelPath(key).whenComplete(() {
      _pending.remove(key);
    }),
  );

  /// Download model with progress updates (bytes received / total bytes).
  Future<String> getModelPathWithProgress(
    String key,
    void Function(int received, int total)? onProgress,
  ) => _pending.putIfAbsent(
    key,
    () => _getModelPathWithProgress(key, onProgress).whenComplete(() {
      _pending.remove(key);
    }),
  );

  Future<String> _getModelPath(String key) async {
    return _getModelPathWithProgress(key, null);
  }

  Future<String> _getModelPathWithProgress(
    String key,
    void Function(int received, int total)? onProgress,
  ) async {
    final info = (await models)[key];
    if (info == null) throw ArgumentError('Unknown model: $key');
    final directory = Directory(p.join((await _directory).path, key));
    for (final artifact in info.files) {
      final file = File(p.join(directory.path, artifact.path));
      if (!await _valid(file, artifact)) {
        await _download(info, artifact, file, onProgress);
      }
    }
    return p.join(directory.path, info.files.first.path);
  }

  Future<String> getModelDirectory(String key) async {
    await getModelPath(key);
    return p.join((await _directory).path, key);
  }

  Future<bool> _valid(File file, ModelArtifact artifact) async {
    if (!await file.exists()) return false;
    final length = await file.length();
    // Empty __init__.py is legitimate. Never accept empty model weights.
    if (artifact.sizeBytes != null && length != artifact.sizeBytes) {
      return false;
    }
    if (length == 0 && artifact.sizeBytes != 0) return false;
    if (artifact.sha256Hex != null) {
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != artifact.sha256Hex) return false;
    }
    return true;
  }

  Future<void> _download(
    ModelInfo info,
    ModelArtifact artifact,
    File file,
    void Function(int received, int total)? onProgress,
  ) async {
    await file.parent.create(recursive: true);
    final partial = File('${file.path}.part');
    final client = _client ?? http.Client();
    final totalBytes = artifact.sizeBytes ?? 0;
    try {
      try {
        final url = Uri.https(
          'huggingface.co',
          '/${info.huggingFaceRepo}/resolve/${info.revision}/${artifact.path}',
        );
        final response = await client
            .send(http.Request('GET', url)..followRedirects = true)
            .timeout(const Duration(seconds: 120));
        if (response.statusCode != 200) {
          await response.stream.drain<void>();
          throw HttpException(
            'Failed to download ${info.name}/${artifact.path}: '
            'HTTP ${response.statusCode}',
            uri: url,
          );
        }
        final contentLength = response.contentLength ?? totalBytes;
        int received = 0;
        if (await partial.exists()) await partial.delete();
        received = 0;
        await response.stream
            .transform(
              _progressTransformer(contentLength, (r) {
                received = r;
                onProgress?.call(received, contentLength);
              }),
            )
            .timeout(const Duration(minutes: 30))
            .pipe(partial.openWrite());
        if (!await _valid(partial, artifact)) {
          throw StateError(
            'Incomplete or corrupt download: ${info.name}/${artifact.path}. Retry setup.',
          );
        }
        await partial.rename(file.path);
        return;
      } catch (_) {
        // Preserve an incomplete .part file for diagnosis. The next explicit
        // retry starts cleanly; never silently restart a multi-GB download.
        rethrow;
      }
    } finally {
      if (_client == null) client.close();
    }
  }

  static StreamTransformer<List<int>, List<int>> _progressTransformer(
    int total,
    void Function(int) onUpdate,
  ) {
    var received = 0;
    return StreamTransformer.fromHandlers(
      handleData: (data, sink) {
        received += data.length;
        onUpdate(received);
        sink.add(data);
      },
    );
  }

  Future<bool> isModelAvailable(String key) async {
    final info = (await models)[key];
    if (info == null) return false;
    final directory = p.join((await _directory).path, key);
    for (final artifact in info.files) {
      if (!await _valid(File(p.join(directory, artifact.path)), artifact)) {
        return false;
      }
    }
    return true;
  }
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
        files: (json['files'] as List)
            .map(
              (value) => ModelArtifact(
                path: value['path'] as String,
                sizeBytes: value['size'] as int?,
                sha256Hex: value['sha256'] as String?,
              ),
            )
            .toList(),
      );

  final String name;
  final String huggingFaceRepo;
  final String revision;
  final List<ModelArtifact> files;
}

class ModelArtifact {
  const ModelArtifact({required this.path, this.sizeBytes, this.sha256Hex});
  final String path;
  final int? sizeBytes;
  final String? sha256Hex;
}
