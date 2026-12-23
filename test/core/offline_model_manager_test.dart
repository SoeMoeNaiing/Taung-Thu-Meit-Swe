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
}
