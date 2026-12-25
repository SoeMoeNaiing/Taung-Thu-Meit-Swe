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

  test(
    'interrupted/short download is never accepted as an installed model',
    () async {
      final manager = OfflineModelManager.forTesting(
        directory: directory,
        client: MockClient((_) async => http.Response('bad', 200)),
        models: {
          'asr': model('asr', 'YeeNyunn/nara-sar', 'onnx/acoustic.onnx'),
        },
      );
      await expectLater(manager.getModelPath('asr'), throwsStateError);
      expect(await manager.isModelAvailable('asr'), isFalse);
      expect(
        await File('${directory.path}/asr/onnx/acoustic.onnx.part').exists(),
        isFalse,
      );
    },
  );

  test(
    '404 leaves no model and a subsequent call retries successfully',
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
      );
      await expectLater(
        manager.getModelPath('asr'),
        throwsA(isA<HttpException>()),
      );
      expect(await manager.isModelAvailable('asr'), isFalse);
      expect(
        await File(await manager.getModelPath('asr')).readAsString(),
        'data',
      );
    },
  );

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
}
