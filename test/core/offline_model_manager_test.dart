import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nara_models_test_');
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  ModelInfo model(
    String name,
    String repo,
    String path, {
    int size = 4,
    String? hash,
  }) => ModelInfo(
    name: name,
    huggingFaceRepo: repo,
    revision: 'main',
    files: [ModelArtifact(path: path, sizeBytes: size, sha256Hex: hash)],
  );

  test('models with the same filename have independent caches', () async {
    final requests = <String>[];
    final manager = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((request) async {
        requests.add(request.url.toString());
        return http.Response('data', 200);
      }),
      models: {
        'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/model.onnx'),
        'tts': model('tts', 'YeeNyunn/nara-mini-v1', 'onnx/model.onnx'),
      },
    );
    final asr = await manager.getModelPath('asr');
    final tts = await manager.getModelPath('tts');
    expect(asr, isNot(tts));
    expect(requests, hasLength(2));
    await manager.getModelPath('asr');
    expect(requests, hasLength(2));
  });

  test('short download is never accepted and keeps .part for resume', () async {
    final manager = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((_) async => http.Response('bad', 200)),
      models: {'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/acoustic.onnx')},
      retryDelays: const [],
    );
    await expectLater(manager.getModelPath('asr'), throwsStateError);
    expect(await manager.isModelAvailable('asr'), isFalse);
    final installed = File('${directory.path}/asr/onnx/acoustic.onnx');
    expect(await installed.exists(), isFalse);
    final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
    expect(await partial.exists(), isTrue);
    expect(await partial.readAsString(), 'bad');
  });

  test(
    'short body auto-retries and resumes from .part with HTTP Range',
    () async {
      final payload = utf8.encode('abcdefgh');
      final ranges = <String?>[];
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient.streaming((request, _) async {
          final range = request.headers['Range'] ?? request.headers['range'];
          ranges.add(range);
          if (range == null) {
            return http.StreamedResponse(
              Stream.value(payload.sublist(0, 4)),
              200,
              contentLength: 4,
            );
          }
          expect(range, 'bytes=4-');
          return http.StreamedResponse(
            Stream.value(payload.sublist(4)),
            206,
            contentLength: 4,
          );
        }),
        models: {
          'asr': ModelInfo(
            name: 'asr',
            huggingFaceRepo: 'YeeNyunn/nara-sar',
            revision: 'main',
            files: [
              ModelArtifact(
                path: 'onnx/acoustic.onnx',
                sizeBytes: payload.length,
              ),
            ],
          ),
        },
        retryDelays: const [Duration.zero, Duration.zero],
      );

      final path = await manager.getModelPath('asr');
      expect(await File(path).readAsBytes(), payload);
      expect(ranges, [null, 'bytes=4-']);
      expect(
        await File('${directory.path}/asr/onnx/acoustic.onnx.part').exists(),
        isFalse,
      );
      expect(await manager.isModelAvailable('asr'), isTrue);
    },
  );

  test(
    '503 and 429 responses are retried automatically until success',
    () async {
      var calls = 0;
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((_) async {
          calls++;
          if (calls == 1) return http.Response('busy', 503);
          if (calls == 2) return http.Response('slow down', 429);
          return http.Response('data', 200);
        }),
        models: {
          'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/acoustic.onnx'),
        },
        retryDelays: const [Duration.zero, Duration.zero],
      );

      final path = await manager.getModelPath('asr');
      expect(calls, 3);
      expect(await File(path).readAsString(), 'data');
    },
  );

  test('exhausted retryable HTTP errors surface as HttpException', () async {
    var calls = 0;
    final manager = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((_) async {
        calls++;
        return http.Response('down', 503);
      }),
      models: {'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/acoustic.onnx')},
      retryDelays: const [Duration.zero],
    );
    await expectLater(
      manager.getModelPath('asr'),
      throwsA(isA<HttpException>()),
    );
    expect(calls, 2);
    expect(await manager.isModelAvailable('asr'), isFalse);
  });

  test(
    '404 leaves no model, is not retried, and a later call succeeds',
    () async {
      var attempt = 0;
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient(
          (_) async => ++attempt == 1
              ? http.Response('missing', 404)
              : http.Response('data', 200),
        ),
        models: {
          'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/acoustic.onnx'),
        },
        retryDelays: const [Duration.zero, Duration.zero],
      );
      await expectLater(
        manager.getModelPath('asr'),
        throwsA(isA<HttpException>()),
      );
      expect(attempt, 1);
      expect(await manager.isModelAvailable('asr'), isFalse);
      expect(
        await File(await manager.getModelPath('asr')).readAsString(),
        'data',
      );
      expect(attempt, 2);
    },
  );

  test(
    'checksum mismatch is not retried and does not leave a partial model',
    () async {
      var calls = 0;
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((_) async {
          calls++;
          return http.Response('bad!', 200);
        }),
        models: {
          'asr': model(
            'asr',
            'YeeNyunn/nara-sar',
            'onnx/acoustic.onnx',
            hash: sha256.convert(utf8.encode('data')).toString(),
          ),
        },
        retryDelays: const [Duration.zero, Duration.zero],
      );
      await expectLater(manager.getModelPath('asr'), throwsStateError);
      expect(calls, 1);
      expect(await manager.isModelAvailable('asr'), isFalse);
      final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
      expect(await partial.exists(), isFalse);
    },
  );

  test(
    'network interruptions auto-retry from the saved Range offset',
    () async {
      final payload = utf8.encode('abcdefgh');
      final ranges = <String?>[];
      var calls = 0;
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient.streaming((request, _) async {
          calls++;
          final range = request.headers['Range'] ?? request.headers['range'];
          ranges.add(range);
          if (calls == 1) {
            return http.StreamedResponse(
              Stream<List<int>>.fromFutures([
                Future.value(payload.sublist(0, 4)),
                Future.error(const SocketException('connection lost')),
              ]),
              200,
              contentLength: payload.length,
            );
          }
          expect(range, 'bytes=4-');
          return http.StreamedResponse(
            Stream.value(payload.sublist(4)),
            206,
            contentLength: 4,
          );
        }),
        models: {
          'asr': ModelInfo(
            name: 'asr',
            huggingFaceRepo: 'YeeNyunn/nara-sar',
            revision: 'main',
            files: [
              ModelArtifact(
                path: 'onnx/acoustic.onnx',
                sizeBytes: payload.length,
              ),
            ],
          ),
        },
        retryDelays: const [Duration.zero, Duration.zero],
      );

      final path = await manager.getModelPath('asr');
      expect(await File(path).readAsBytes(), payload);
      expect(calls, 2);
      expect(ranges.first, isNull);
      expect(ranges[1], 'bytes=4-');
      expect(await manager.isModelAvailable('asr'), isTrue);
    },
  );

  test('pause interrupts a retry wait and keeps the partial file', () async {
    final payload = utf8.encode('abcdefgh');
    final ranges = <String?>[];
    var calls = 0;
    final manager = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient.streaming((request, _) async {
        calls++;
        final range = request.headers['Range'] ?? request.headers['range'];
        ranges.add(range);
        if (calls == 1) {
          return http.StreamedResponse(
            Stream<List<int>>.fromFutures([
              Future.value(payload.sublist(0, 4)),
              Future.error(const SocketException('connection lost')),
            ]),
            200,
            contentLength: payload.length,
          );
        }
        expect(range, 'bytes=4-');
        return http.StreamedResponse(
          Stream.value(payload.sublist(4)),
          206,
          contentLength: 4,
        );
      }),
      models: {
        'asr': ModelInfo(
          name: 'asr',
          huggingFaceRepo: 'YeeNyunn/nara-sar',
          revision: 'main',
          files: [
            ModelArtifact(
              path: 'onnx/acoustic.onnx',
              sizeBytes: payload.length,
            ),
          ],
        ),
      },
      retryDelays: const [Duration(seconds: 5)],
    );

    final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
    final future = manager.getModelPath('asr');
    for (var i = 0; i < 100; i++) {
      if (await partial.exists()) {
        final length = await partial.length();
        if (length == 4) break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(await partial.readAsBytes(), payload.sublist(0, 4));
    final watch = Stopwatch()..start();
    manager.pauseDownloads('asr');
    await expectLater(future, throwsA(isA<ModelDownloadPaused>()));
    watch.stop();
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(calls, 1);
    expect(await partial.exists(), isTrue);
    expect(await manager.isModelAvailable('asr'), isFalse);

    final path = await manager.getModelPath('asr');
    expect(await File(path).readAsBytes(), payload);
    expect(calls, 2);
    expect(ranges, [null, 'bytes=4-']);
  });

  test(
    'a same-size corrupt cache is replaced using the release checksum',
    () async {
      final file = File('${directory.path}/asr/onnx/acoustic.onnx');
      await file.parent.create(recursive: true);
      await file.writeAsString('oops');
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((_) async => http.Response('data', 200)),
        models: {
          'asr': model(
            'asr',
            'YeeNyunn/nara-sar',
            'onnx/acoustic.onnx',
            hash: sha256.convert(utf8.encode('data')).toString(),
          ),
        },
      );
      expect(await manager.isModelAvailable('asr'), isFalse);
      await manager.getModelPath('asr');
      expect(await file.readAsString(), 'data');
    },
  );

  test(
    'pause keeps .part and resume uses HTTP Range from that offset',
    () async {
      final payload = utf8.encode('0123456789abcdef');
      final requests = <http.BaseRequest>[];
      final firstController = StreamController<List<int>>();
      var requestIndex = 0;
      var paused = false;
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient.streaming((request, _) async {
          requests.add(request);
          requestIndex++;
          if (requestIndex == 1) {
            Future<void>.microtask(() {
              firstController.add(payload.sublist(0, 6));
            });
            return http.StreamedResponse(
              firstController.stream,
              200,
              contentLength: payload.length,
            );
          }
          final range = request.headers['Range'] ?? request.headers['range'];
          expect(range, 'bytes=6-');
          return http.StreamedResponse(
            Stream.value(payload.sublist(6)),
            206,
            contentLength: payload.length - 6,
          );
        }),
        models: {
          'asr': ModelInfo(
            name: 'asr',
            huggingFaceRepo: 'YeeNyunn/nara-sar',
            revision: 'main',
            files: [
              ModelArtifact(
                path: 'onnx/acoustic.onnx',
                sizeBytes: payload.length,
                sha256Hex: sha256.convert(payload).toString(),
              ),
            ],
          ),
        },
      );

      await expectLater(
        manager.getModelPathWithProgress('asr', (received, total) {
          if (!paused && received >= 6) {
            paused = true;
            manager.pauseDownloads('asr');
          }
        }),
        throwsA(isA<ModelDownloadPaused>()),
      );

      final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
      expect(await partial.exists(), isTrue);
      final partialLength = await partial.length();
      expect(partialLength, greaterThanOrEqualTo(6));
      final partialBytes = await partial.readAsBytes();
      expect(partialBytes, payload.sublist(0, partialLength));

      expect(await manager.isModelAvailable('asr'), isFalse);
      final status = await manager.downloadStatus(keys: ['asr']);
      expect(status.single.ready, isFalse);
      expect(status.single.partialBytes, partialLength);
      expect(status.single.downloadedBytes, partialLength);

      await manager.getModelPath('asr');
      expect(requests, hasLength(2));
      expect(await partial.exists(), isFalse);
      final installed = File('${directory.path}/asr/onnx/acoustic.onnx');
      expect(await installed.readAsBytes(), payload);
      expect(await manager.isModelAvailable('asr'), isTrue);
    },
  );

  test(
    'a partial file from a previous run resumes after app restart',
    () async {
      final payload = utf8.encode('abcdefgh');
      final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
      await partial.parent.create(recursive: true);
      await partial.writeAsBytes(payload.sublist(0, 3));

      final ranges = <String?>[];
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((request) async {
          final range = request.headers['Range'] ?? request.headers['range'];
          ranges.add(range);
          if (range == null) return http.Response('ignored', 200);
          final start = int.parse(
            range.replaceFirst('bytes=', '').split('-').first,
          );
          return http.Response.bytes(payload.sublist(start), 206);
        }),
        models: {
          'asr': ModelInfo(
            name: 'asr',
            huggingFaceRepo: 'YeeNyunn/nara-sar',
            revision: 'main',
            files: [
              ModelArtifact(
                path: 'onnx/acoustic.onnx',
                sizeBytes: payload.length,
              ),
            ],
          ),
        },
      );

      expect(await manager.isModelAvailable('asr'), isFalse);
      final path = await manager.getModelPath('asr');
      expect(ranges, ['bytes=3-']);
      expect(await File(path).readAsBytes(), payload);
      expect(await partial.exists(), isFalse);
    },
  );

  test('network interruption keeps .part for a later resume', () async {
    final payload = utf8.encode('abcdefgh');
    final controller = StreamController<List<int>>();
    var calls = 0;
    final manager = OfflineModelManager.forTesting(
      directory: directory,
      retryDelays: const [],
      client: MockClient.streaming((request, _) async {
        calls++;
        if (calls == 1) {
          Future<void>.microtask(() {
            controller.add(payload.sublist(0, 4));
            controller.addError(const SocketException('connection lost'));
            controller.close();
          });
          return http.StreamedResponse(controller.stream, 200);
        }
        final range = request.headers['Range'] ?? request.headers['range'];
        expect(range, 'bytes=4-');
        return http.StreamedResponse(
          Stream.value(payload.sublist(4)),
          206,
          contentLength: 4,
        );
      }),
      models: {
        'asr': ModelInfo(
          name: 'asr',
          huggingFaceRepo: 'YeeNyunn/nara-sar',
          revision: 'main',
          files: [
            ModelArtifact(
              path: 'onnx/acoustic.onnx',
              sizeBytes: payload.length,
            ),
          ],
        ),
      },
    );

    await expectLater(manager.getModelPath('asr'), throwsA(anything));
    final partial = File('${directory.path}/asr/onnx/acoustic.onnx.part');
    expect(await partial.exists(), isTrue);
    expect(await partial.readAsBytes(), payload.sublist(0, 4));

    await manager.getModelPath('asr');
    expect(
      await File('${directory.path}/asr/onnx/acoustic.onnx').readAsBytes(),
      payload,
    );
    expect(await partial.exists(), isFalse);
    expect(calls, 2);
  });

  test('verified models are not downloaded again and status is fast', () async {
    final payload = utf8.encode('data');
    final info = ModelInfo(
      name: 'asr',
      huggingFaceRepo: 'YeeNyunn/nara-sar',
      revision: 'main',
      files: [
        ModelArtifact(
          path: 'onnx/acoustic.onnx',
          sizeBytes: payload.length,
          sha256Hex: sha256.convert(payload).toString(),
        ),
      ],
    );
    var downloads = 0;
    final first = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((_) async {
        downloads++;
        return http.Response.bytes(payload, 200);
      }),
      models: {'asr': info},
    );
    await first.getModelPath('asr');
    expect(downloads, 1);
    expect(
      await File('${directory.path}/asr/onnx/acoustic.onnx.verified').exists(),
      isTrue,
    );

    var secondRequests = 0;
    final second = OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((_) async {
        secondRequests++;
        return http.Response('should not be requested', 500);
      }),
      models: {'asr': info},
    );
    await second.getModelPath('asr');
    expect(secondRequests, 0);
    // isModelAvailable trusts the size/mtime marker and does not redownload.
    expect(await second.isModelAvailable('asr'), isTrue);
    final status = await second.downloadStatus(keys: ['asr']);
    expect(status.single.ready, isTrue);
    expect(status.single.downloadedBytes, payload.length);
    expect(status.single.totalBytes, payload.length);
    expect(status.single.partialBytes, 0);
    expect(status.single.fraction, 1.0);
  });

  test('manifest distinguishes model and projector artifacts', () {
    final explicit = ModelInfo.fromJson('gemma', {
      'repo': 'repo',
      'revision': 'rev',
      'files': [
        {'path': 'model.gguf', 'size': 10, 'role': 'model'},
        {'path': 'mmproj-projector.gguf', 'size': 5, 'role': 'projector'},
      ],
    });
    expect(explicit.modelArtifact?.path, 'model.gguf');
    expect(explicit.projectorArtifact?.path, 'mmproj-projector.gguf');
    expect(explicit.hasProjector, isTrue);

    final inferred = ModelInfo.fromJson('gemma', {
      'repo': 'repo',
      'revision': 'rev',
      'files': [
        {'path': 'model.gguf', 'size': 10},
        {'path': 'mmproj-inferred.gguf', 'size': 5},
      ],
    });
    expect(inferred.modelArtifact?.path, 'model.gguf');
    expect(inferred.projectorArtifact?.path, 'mmproj-inferred.gguf');
  });

  test(
    'shipped Gemma bundle pins both text model and vision projector',
    () async {
      final manifest = jsonDecode(
        await File('assets/voice/models.json').readAsString(),
      ) as Map<String, dynamic>;
      final gemma = ModelInfo.fromJson(
        'gemma-3-4b-it-q4',
        manifest['gemma-3-4b-it-q4'] as Map<String, dynamic>,
      );
      expect(gemma.modelArtifact?.path, 'google_gemma-3-4b-it-Q4_K_M.gguf');
      expect(gemma.modelArtifact?.sizeBytes, 2489758112);
      expect(
        gemma.projectorArtifact?.path,
        'mmproj-google_gemma-3-4b-it-f16.gguf',
      );
      expect(gemma.projectorArtifact?.sizeBytes, 851251104);
      expect(
        gemma.projectorArtifact?.sha256Hex,
        '8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb',
      );
      expect(
        gemma.files.fold<int>(0, (sum, f) => sum + (f.sizeBytes ?? 0)),
        3341009216,
      );
    },
  );

  test(
    'projector bundle downloads both files and reports combined progress',
    () async {
      final modelBytes = utf8.encode('MODEL');
      final projectorBytes = utf8.encode('PROJ!');
      final requests = <String>[];
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((request) async {
          requests.add(request.url.path);
          if (request.url.path.endsWith('mmproj.gguf')) {
            return http.Response.bytes(projectorBytes, 200);
          }
          return http.Response.bytes(modelBytes, 200);
        }),
        models: {
          'gemma-3-4b-it-q4': ModelInfo(
            name: 'gemma-3-4b-it-q4',
            huggingFaceRepo: 'repo',
            revision: 'rev',
            files: [
              ModelArtifact(
                path: 'model.gguf',
                sizeBytes: modelBytes.length,
                role: ModelArtifactRole.model,
              ),
              ModelArtifact(
                path: 'mmproj.gguf',
                sizeBytes: projectorBytes.length,
                role: ModelArtifactRole.projector,
              ),
            ],
          ),
        },
      );

      final modelFile = File('${directory.path}/gemma-3-4b-it-q4/model.gguf');
      await modelFile.parent.create(recursive: true);
      await modelFile.writeAsBytes(modelBytes);

      expect(await manager.isModelAvailable('gemma-3-4b-it-q4'), isFalse);
      final partialAvailability = await manager.modelAvailability(
        'gemma-3-4b-it-q4',
      );
      expect(partialAvailability.modelReady, isTrue);
      expect(partialAvailability.projectorReady, isFalse);
      expect(partialAvailability.ready, isFalse);
      final before = (await manager.downloadStatus(keys: ['gemma-3-4b-it-q4']))
          .single;
      expect(before.ready, isFalse);
      expect(before.totalBytes, modelBytes.length + projectorBytes.length);
      expect(before.downloadedBytes, modelBytes.length);

      final progress = <(int, int)>[];
      final path = await manager.getModelPathWithProgress(
        'gemma-3-4b-it-q4',
        (received, total) => progress.add((received, total)),
      );
      expect(path, modelFile.path);
      expect(requests, hasLength(1));
      expect(requests.single, contains('mmproj.gguf'));
      expect(progress.last, (
        modelBytes.length + projectorBytes.length,
        modelBytes.length + projectorBytes.length,
      ));

      final paths = await manager.getModelPaths('gemma-3-4b-it-q4');
      expect(paths.modelPath, modelFile.path);
      expect(
        paths.projectorPath,
        '${directory.path}/gemma-3-4b-it-q4/mmproj.gguf',
      );
      expect(paths.hasProjector, isTrue);
      expect(await manager.isModelAvailable('gemma-3-4b-it-q4'), isTrue);
      final after = (await manager.downloadStatus(keys: ['gemma-3-4b-it-q4']))
          .single;
      expect(after.ready, isTrue);
      expect(after.totalBytes, before.totalBytes);
      expect(after.downloadedBytes, before.totalBytes);
      expect(after.fraction, 1.0);
      expect(requests, hasLength(1));
    },
  );
}
