import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:llamadart/llamadart.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_providers.dart';
import 'package:taung_thu_meit_swe/core/services/ai/gemma_disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/ai/gemma_vision_service.dart';
import 'package:taung_thu_meit_swe/core/services/ai/plant_doctor_prompt.dart';
import 'package:taung_thu_meit_swe/core/services/voice/gemma_engine_service.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_llm_service.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';

class _CreateCall {
  _CreateCall({
    required this.messages,
    required this.maxTokens,
    required this.temperature,
    required this.enableThinking,
  });

  final List<LlamaChatMessage> messages;
  final int maxTokens;
  final double temperature;
  final bool enableThinking;
}

class _FakeAdapter implements GemmaEngineAdapter {
  _FakeAdapter({
    this.caps = const GemmaCapabilities(
      isSupported: true,
      supportsVision: true,
    ),
    this.result = const GemmaEngineResult(text: 'ok'),
    this.createError,
    this.capabilitiesError,
  });

  final GemmaCapabilities caps;
  final GemmaEngineResult result;
  final Object? createError;
  final Object? capabilitiesError;
  final List<_CreateCall> calls = [];
  int capabilityChecks = 0;
  int disposeCount = 0;

  @override
  Future<GemmaCapabilities> get capabilities async {
    capabilityChecks++;
    if (capabilitiesError != null) throw capabilitiesError!;
    return caps;
  }

  @override
  Future<GemmaEngineResult> create({
    required List<LlamaChatMessage> messages,
    required int maxTokens,
    required double temperature,
    required bool enableThinking,
  }) async {
    calls.add(
      _CreateCall(
        messages: messages,
        maxTokens: maxTokens,
        temperature: temperature,
        enableThinking: enableThinking,
      ),
    );
    if (createError != null) throw createError!;
    return result;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

class _FakeVisionService implements GemmaVisionService {
  _FakeVisionService({this.response, this.error});

  GemmaVisionResponse? response;
  Object? error;
  final List<({String imagePath, String prompt, int maxTokens})> calls = [];

  @override
  Future<GemmaVisionResponse> analyzeImage({
    required String imagePath,
    required String prompt,
    int maxTokens = OfflineGemmaVisionService.defaultMaxTokens,
  }) async {
    calls.add((imagePath: imagePath, prompt: prompt, maxTokens: maxTokens));
    if (error != null) throw error!;
    return response ?? const GemmaVisionResponse(text: '{}');
  }
}

class _ThrowingAvailabilityManager extends OfflineModelManager {
  _ThrowingAvailabilityManager()
    : super.forTesting(
        directory: Directory.systemTemp,
        client: MockClient((_) async => http.Response('no', 500)),
        models: const {},
      );

  @override
  Future<ModelAvailability> modelAvailability(String key) async {
    throw StateError('disk unavailable');
  }
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('gemma_vision_test_');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  void writeModelFile(String relativePath, List<int> bytes) {
    final file = File('${directory.path}/$relativePath');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
  }

  OfflineModelManager manager({
    bool model = true,
    bool projector = true,
    List<String> downloadLog = const [],
  }) {
    final modelBytes = [1, 2, 3, 4];
    final projectorBytes = [5, 6];
    if (model) {
      writeModelFile('gemma-3-4b-it-q4/model.gguf', modelBytes);
    }
    if (projector) {
      writeModelFile('gemma-3-4b-it-q4/mmproj.gguf', projectorBytes);
    }
    return OfflineModelManager.forTesting(
      directory: directory,
      client: MockClient((request) async {
        downloadLog.add(request.url.toString());
        return http.Response('unexpected', 500);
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
  }

  Future<File> createImage() async {
    final leaf = File('${directory.path}/leaf.jpg');
    await leaf.writeAsBytes([1, 2, 3]);
    return leaf;
  }

  group('extractPlantDoctorJson', () {
    test('parses plain, fenced and prose-wrapped JSON', () {
      expect(extractPlantDoctorJson('{"plant":"စပါး"}')['plant'], 'စပါး');
      expect(
        extractPlantDoctorJson('```json\n{"plant":"စပါး"}\n```')['plant'],
        'စပါး',
      );
      expect(
        extractPlantDoctorJson(
          'Here is the result:\n{"disease":"ရွက်ခြောက်"}\nThanks',
        )['disease'],
        'ရွက်ခြောက်',
      );
    });

    test('repairs literal newlines inside JSON strings', () {
      final parsed = extractPlantDoctorJson(
        '{"plant":"စပါး","treatment":"line one\nline two"}',
      );
      expect(parsed['treatment'], 'line one\nline two');
    });

    test('handles braces inside strings', () {
      final parsed = extractPlantDoctorJson(
        '{"plant":"စပါး","treatment":"use {carefully}"}',
      );
      expect(parsed['treatment'], 'use {carefully}');
    });

    test('rejects missing, unbalanced and non-object JSON', () {
      expect(
        () => extractPlantDoctorJson('no json here'),
        throwsFormatException,
      );
      expect(
        () => extractPlantDoctorJson('{"plant":"စပါး"'),
        throwsFormatException,
      );
      expect(() => extractPlantDoctorJson('[1,2,3]'), throwsFormatException);
    });
  });

  group('GemmaEngineService', () {
    test(
      'resolves model + projector through the manager and loads once',
      () async {
        final m = manager();
        final calls =
            <({String modelPath, String? projectorPath, int contextSize})>[];
        final completer = Completer<GemmaEngineAdapter>();
        final loaderCalled = Completer<void>();
        final service = GemmaEngineService.forTesting(
          modelManager: m,
          contextSize: 3072,
          loader: ({required modelPath, projectorPath, required contextSize}) {
            calls.add((
              modelPath: modelPath,
              projectorPath: projectorPath,
              contextSize: contextSize,
            ));
            if (!loaderCalled.isCompleted) loaderCalled.complete();
            return completer.future;
          },
        );
        expect(service.isLoaded, isFalse);

        final first = service.ensureLoaded();
        final second = service.ensureLoaded();
        await loaderCalled.future;
        expect(calls, hasLength(1));
        expect(
          calls.single.modelPath,
          '${directory.path}/gemma-3-4b-it-q4/model.gguf',
        );
        expect(
          calls.single.projectorPath,
          '${directory.path}/gemma-3-4b-it-q4/mmproj.gguf',
        );
        expect(calls.single.contextSize, 3072);

        final adapter = _FakeAdapter(
          result: const GemmaEngineResult(
            text: 'answer',
            thinking: 'reason',
            finishReason: 'stop',
            promptTokens: 12,
            completionTokens: 4,
          ),
        );
        completer.complete(adapter);
        expect(await first, same(adapter));
        expect(await second, same(adapter));
        expect(service.isLoaded, isTrue);

        final result = await service.complete(
          messages: [
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: 'hello'),
          ],
          maxTokens: 32,
          temperature: 0.2,
          enableThinking: false,
        );
        expect(result.text, 'answer');
        expect(result.thinking, 'reason');
        expect(result.finishReason, 'stop');
        expect(result.promptTokens, 12);
        expect(result.completionTokens, 4);
        expect(adapter.calls.single.maxTokens, 32);
        expect(adapter.calls.single.temperature, 0.2);
        expect(adapter.calls.single.enableThinking, isFalse);

        await service.dispose();
        expect(adapter.disposeCount, 1);
        expect(service.isLoaded, isFalse);
        expect(calls, hasLength(1));
      },
    );

    test('retries loading after a failed load', () async {
      final m = manager();
      var attempts = 0;
      final adapter = _FakeAdapter();
      final service = GemmaEngineService.forTesting(
        modelManager: m,
        loader:
            ({required modelPath, projectorPath, required contextSize}) async {
              attempts++;
              if (attempts == 1) throw StateError('load failed');
              return adapter;
            },
      );
      await expectLater(service.ensureLoaded(), throwsStateError);
      expect(service.isLoaded, isFalse);
      expect(await service.ensureLoaded(), same(adapter));
      expect(service.isLoaded, isTrue);
      expect(attempts, 2);
    });
  });

  group('OfflineGemmaVisionService', () {
    Future<OfflineGemmaVisionService> serviceFor({
      required OfflineModelManager m,
      required _FakeAdapter adapter,
      List<({String modelPath, String? projectorPath, int contextSize})>?
      loadCalls,
    }) async {
      final engine = GemmaEngineService.forTesting(
        modelManager: m,
        loader:
            ({required modelPath, projectorPath, required contextSize}) async {
              loadCalls?.add((
                modelPath: modelPath,
                projectorPath: projectorPath,
                contextSize: contextSize,
              ));
              return adapter;
            },
      );
      return OfflineGemmaVisionService(modelManager: m, engineService: engine);
    }

    test('rejects a missing model before loading or downloading', () async {
      final downloads = <String>[];
      final m = manager(model: false, projector: false, downloadLog: downloads);
      final loadCalls =
          <({String modelPath, String? projectorPath, int contextSize})>[];
      final service = await serviceFor(
        m: m,
        adapter: _FakeAdapter(),
        loadCalls: loadCalls,
      );

      await expectLater(
        service.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>().having(
            (e) => e.error,
            'error',
            GemmaVisionError.modelUnavailable,
          ),
        ),
      );
      expect(downloads, isEmpty);
      expect(loadCalls, isEmpty);
    });

    test('rejects a missing projector without loading the engine', () async {
      final m = manager(projector: false);
      final loadCalls =
          <({String modelPath, String? projectorPath, int contextSize})>[];
      final service = await serviceFor(
        m: m,
        adapter: _FakeAdapter(),
        loadCalls: loadCalls,
      );

      await expectLater(
        service.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>().having(
            (e) => e.error,
            'error',
            GemmaVisionError.projectorMissing,
          ),
        ),
      );
      expect(loadCalls, isEmpty);
    });

    test('reports availability check failures as modelUnavailable', () async {
      final m = _ThrowingAvailabilityManager();
      final engine = GemmaEngineService.forTesting(
        modelManager: m,
        loader:
            ({required modelPath, projectorPath, required contextSize}) async {
              throw StateError('loader must not run');
            },
      );
      final service = OfflineGemmaVisionService(
        modelManager: m,
        engineService: engine,
      );

      await expectLater(
        service.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>().having(
            (e) => e.error,
            'error',
            GemmaVisionError.modelUnavailable,
          ),
        ),
      );
    });

    test(
      'maps an unsupported runtime to generationFailed with reason',
      () async {
        final m = manager();
        final service = await serviceFor(
          m: m,
          adapter: _FakeAdapter(
            caps: const GemmaCapabilities(
              isSupported: false,
              supportsVision: false,
              unsupportedReason: 'no native runtime',
            ),
          ),
        );

        await expectLater(
          service.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
          throwsA(
            isA<GemmaVisionException>()
                .having(
                  (e) => e.error,
                  'error',
                  GemmaVisionError.generationFailed,
                )
                .having(
                  (e) => e.message,
                  'message',
                  contains('no native runtime'),
                ),
          ),
        );
      },
    );

    test('maps a runtime without vision to visionUnsupported', () async {
      final m = manager();
      final service = await serviceFor(
        m: m,
        adapter: _FakeAdapter(
          caps: const GemmaCapabilities(
            isSupported: true,
            supportsVision: false,
          ),
        ),
      );

      await expectLater(
        service.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>().having(
            (e) => e.error,
            'error',
            GemmaVisionError.visionUnsupported,
          ),
        ),
      );
    });

    test('sends shared prompt + image and returns response metadata', () async {
      final m = manager();
      final adapter = _FakeAdapter(
        result: const GemmaEngineResult(
          text: '{"plant":"စပါး"}',
          finishReason: 'stop',
          promptTokens: 400,
          completionTokens: 20,
        ),
      );
      final service = await serviceFor(m: m, adapter: adapter);

      final response = await service.analyzeImage(
        imagePath: '/tmp/leaf.jpg',
        prompt: kPlantDoctorPrompt,
      );

      expect(response.text, '{"plant":"စပါး"}');
      expect(response.finishReason, 'stop');
      expect(response.promptTokens, 400);
      expect(response.completionTokens, 20);
      final call = adapter.calls.single;
      expect(call.maxTokens, OfflineGemmaVisionService.defaultMaxTokens);
      expect(call.maxTokens, 1200);
      expect(call.temperature, 0.1);
      expect(call.enableThinking, isFalse);
      expect(call.messages, hasLength(1));
      final message = call.messages.single;
      expect(message.role, LlamaChatRole.user);
      expect(message.parts, hasLength(2));
      expect(message.parts[0], isA<LlamaTextContent>());
      expect((message.parts[0] as LlamaTextContent).text, kPlantDoctorPrompt);
      expect(message.parts[1], isA<LlamaImageContent>());
      expect((message.parts[1] as LlamaImageContent).path, '/tmp/leaf.jpg');
    });

    test('wraps capability and generation failures', () async {
      final m = manager();
      final capFail = await serviceFor(
        m: m,
        adapter: _FakeAdapter(capabilitiesError: StateError('cap boom')),
      );
      await expectLater(
        capFail.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>()
              .having(
                (e) => e.error,
                'error',
                GemmaVisionError.generationFailed,
              )
              .having((e) => e.cause, 'cause', isA<StateError>()),
        ),
      );

      final generationFail = await serviceFor(
        m: m,
        adapter: _FakeAdapter(createError: StateError('gen boom')),
      );
      await expectLater(
        generationFail.analyzeImage(imagePath: '/tmp/leaf.jpg', prompt: 'p'),
        throwsA(
          isA<GemmaVisionException>()
              .having(
                (e) => e.error,
                'error',
                GemmaVisionError.generationFailed,
              )
              .having((e) => e.cause, 'cause', isA<StateError>()),
        ),
      );
    });
  });

  group('GemmaVisionDiseaseDetector', () {
    late File image;

    setUp(() async {
      image = File('${directory.path}/leaf.jpg');
      await image.writeAsBytes([10, 20, 30]);
    });

    test('validates missing, empty and oversized image files', () async {
      final vision = _FakeVisionService();
      final detector = GemmaVisionDiseaseDetector(vision);

      final missing = await detector.detect('${directory.path}/missing.jpg');
      expect(missing.success, isFalse);
      expect(missing.errorCode, 'imageInvalid');

      final empty = File('${directory.path}/empty.jpg');
      await empty.writeAsBytes([]);
      final emptyOutcome = await detector.detect(empty.path);
      expect(emptyOutcome.success, isFalse);
      expect(emptyOutcome.errorCode, 'imageInvalid');

      final huge = File('${directory.path}/huge.jpg');
      final raf = await huge.open(mode: FileMode.write);
      await raf.truncate(15 * 1024 * 1024 + 1);
      await raf.close();
      final hugeOutcome = await detector.detect(huge.path);
      expect(hugeOutcome.success, isFalse);
      expect(hugeOutcome.errorCode, 'imageInvalid');

      expect(vision.calls, isEmpty);
    });

    test('maps GemmaVisionException codes and unknown errors', () async {
      for (final code in GemmaVisionError.values) {
        final vision = _FakeVisionService(
          error: GemmaVisionException(code, 'boom-${code.name}'),
        );
        final outcome = await GemmaVisionDiseaseDetector(vision)
            .detect(image.path);
        expect(outcome.success, isFalse);
        expect(outcome.errorCode, code.name);
        expect(outcome.error, contains(code.name));
      }

      final vision = _FakeVisionService(
        error: const SocketException('offline'),
      );
      final outcome = await GemmaVisionDiseaseDetector(vision)
          .detect(image.path);
      expect(outcome.success, isFalse);
      expect(outcome.errorCode, 'generationFailed');
    });

    test('reports empty model responses with metadata', () async {
      final vision = _FakeVisionService(
        response: const GemmaVisionResponse(
          text: '   ',
          finishReason: 'length',
          promptTokens: 500,
          completionTokens: 0,
        ),
      );
      final outcome = await GemmaVisionDiseaseDetector(vision)
          .detect(image.path);
      expect(outcome.success, isFalse);
      expect(outcome.errorCode, 'emptyResponse');
      expect(outcome.finishReason, 'length');
      expect(outcome.promptTokens, 500);
      expect(outcome.completionTokens, 0);
    });

    test('rejects invalid JSON and JSON without plant-doctor keys', () async {
      final invalid = _FakeVisionService(
        response: const GemmaVisionResponse(
          text: 'not json',
          finishReason: 'stop',
          promptTokens: 10,
          completionTokens: 2,
        ),
      );
      final invalidOutcome = await GemmaVisionDiseaseDetector(invalid)
          .detect(image.path);
      expect(invalidOutcome.success, isFalse);
      expect(invalidOutcome.errorCode, 'invalidJson');
      expect(invalidOutcome.rawContent, 'not json');
      expect(invalidOutcome.finishReason, 'stop');
      expect(invalidOutcome.promptTokens, 10);
      expect(invalidOutcome.completionTokens, 2);

      final wrongKeys = _FakeVisionService(
        response: const GemmaVisionResponse(text: '{"foo":"bar"}'),
      );
      final wrongOutcome = await GemmaVisionDiseaseDetector(wrongKeys)
          .detect(image.path);
      expect(wrongOutcome.success, isFalse);
      expect(wrongOutcome.errorCode, 'invalidJson');
      expect(wrongOutcome.rawContent, '{"foo":"bar"}');
    });

    test('parses fenced Burmese JSON with tolerant field types', () async {
      const raw = '''Here is my answer:
```json
{
  "plant": "စပါး",
  "isHealthy": "false",
  "disease": "ရွက်ခြောက်ရောဂါ",
  "confidence": "0.86",
  "symptoms": ["အစက်များ", 42],
  "treatment": "line one
line two",
  "prevention": "လေဝင်လေထွက် ကောင်းအောင် ထားပါ။",
  "medications": [
    {
      "name": "မှိုသတ်ဆေး",
      "activeIngredient": "မန်ကိုဇက်",
      "dosage": "၁၅ ဂရမ်",
      "note": null
    }
  ]
}
```
''';
      final vision = _FakeVisionService(
        response: const GemmaVisionResponse(
          text: raw,
          finishReason: 'stop',
          promptTokens: 700,
          completionTokens: 180,
        ),
      );
      final detector = GemmaVisionDiseaseDetector(vision, maxTokens: 900);
      final outcome = await detector.detect(image.path);

      expect(outcome.success, isTrue);
      expect(outcome.error, isNull);
      expect(outcome.finishReason, 'stop');
      expect(outcome.promptTokens, 700);
      expect(outcome.completionTokens, 180);
      expect(outcome.rawContent, raw);
      final detection = outcome.detection!;
      expect(detection.plant, 'စပါး');
      expect(detection.isHealthy, isFalse);
      expect(detection.disease, 'ရွက်ခြောက်ရောဂါ');
      expect(detection.confidence, 0.86);
      expect(detection.symptoms, ['အစက်များ', '42']);
      expect(detection.treatment, 'line one\nline two');
      expect(detection.medications, hasLength(1));
      expect(detection.medications.single.activeIngredient, 'မန်ကိုဇက်');
      expect(detection.medications.single.note, '');
      expect(detection.model, GemmaVisionDiseaseDetector.model);
      expect(detection.model, GemmaEngineService.modelKey);
      expect(detection.rawResponse, raw);

      final call = vision.calls.single;
      expect(call.imagePath, image.path);
      expect(call.prompt, kPlantDoctorPrompt);
      expect(call.maxTokens, 900);
    });

    test('defaults to 1200 max tokens and accepts string booleans', () async {
      final detection = DiseaseDetection.fromModelJson(
        {
          'plant': 123,
          'isHealthy': 'true',
          'confidence': 1,
          'symptoms': null,
          'medications': [
            {'name': 7, 'activeIngredient': 'x', 'dosage': 'y'},
          ],
        },
        model: 'm',
        rawResponse: '',
      );
      expect(detection.plant, '123');
      expect(detection.isHealthy, isTrue);
      expect(detection.confidence, 1.0);
      expect(detection.symptoms, isEmpty);
      expect(detection.medications.single.name, '7');

      final vision = _FakeVisionService(
        response: const GemmaVisionResponse(
          text: '{"plant":"စပါး","isHealthy":false}',
        ),
      );
      final detector = GemmaVisionDiseaseDetector(vision);
      expect(detector.maxTokens, 1200);
      final outcome = await detector.detect(image.path);
      expect(outcome.success, isTrue);
      expect(vision.calls.single.maxTokens, 1200);
    });
  });

  group('OfflineLlmService + vision sharing', () {
    test('voice and vision share one loaded engine and adapter', () async {
      final m = manager();
      final adapter = _FakeAdapter(
        result: const GemmaEngineResult(text: '  မင်္ဂလာပါ  '),
      );
      var loads = 0;
      final engine = GemmaEngineService.forTesting(
        modelManager: m,
        loader:
            ({required modelPath, projectorPath, required contextSize}) async {
              loads++;
              return adapter;
            },
      );
      final llm = OfflineLlmService.forTesting(engine);
      final vision = OfflineGemmaVisionService(
        modelManager: m,
        engineService: engine,
      );

      final answer = await llm.generate(
        prompt: 'စပါးရွက်မှာ အစက်တွေပေါ်နေတယ်',
        isBurmese: true,
        maxTokens: 64,
        history: [('မင်္ဂလာပါ', 'မင်္ဂလာပါ ခင်ဗျာ')],
      );
      expect(answer, 'မင်္ဂလာပါ');
      expect(llm.isInitialized, isTrue);
      expect(loads, 1);
      final textCall = adapter.calls.single;
      expect(textCall.maxTokens, 64);
      expect(textCall.temperature, 0.3);
      expect(textCall.enableThinking, isFalse);
      expect(textCall.messages.map((m) => m.role).toList(), [
        LlamaChatRole.system,
        LlamaChatRole.user,
        LlamaChatRole.assistant,
        LlamaChatRole.user,
      ]);
      expect(textCall.messages.last.content, 'စပါးရွက်မှာ အစက်တွေပေါ်နေတယ်');

      final response = await vision.analyzeImage(
        imagePath: '/tmp/leaf.jpg',
        prompt: 'describe leaf',
      );
      expect(response.text, '  မင်္ဂလာပါ  ');
      expect(loads, 1);
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls.last.messages.single.parts, hasLength(2));

      await engine.dispose();
      expect(adapter.disposeCount, 1);
    });

    test('empty model text throws a helpful state error', () async {
      final m = manager();
      final engine = GemmaEngineService.forTesting(
        modelManager: m,
        loader:
            ({required modelPath, projectorPath, required contextSize}) async {
              return _FakeAdapter(result: const GemmaEngineResult(text: '   '));
            },
      );
      final llm = OfflineLlmService.forTesting(engine);
      await expectLater(
        llm.generate(prompt: 'hi', isBurmese: false),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('no answer'),
          ),
        ),
      );
    });
  });

  group('diseaseDetectorProvider', () {
    test('wires the offline Gemma detector to the vision service', () async {
      final image = await createImage();
      final vision = _FakeVisionService(
        response: const GemmaVisionResponse(
          text:
              '{"plant":"စပါး","isHealthy":true,"disease":"","confidence":0.9}',
        ),
      );
      final container = ProviderContainer(
        overrides: [gemmaVisionServiceProvider.overrideWithValue(vision)],
      );
      addTearDown(container.dispose);

      final detector = await container.read(diseaseDetectorProvider.future);
      expect(detector, isA<GemmaVisionDiseaseDetector>());
      final outcome = await detector.detect(image.path);
      expect(outcome.success, isTrue);
      expect(outcome.detection!.model, GemmaVisionDiseaseDetector.model);
      expect(vision.calls, hasLength(1));
    });

    test('default provider uses OfflineGemmaVisionService', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(gemmaVisionServiceProvider),
        isA<OfflineGemmaVisionService>(),
      );
      final detector = await container.read(diseaseDetectorProvider.future);
      expect(detector, isA<GemmaVisionDiseaseDetector>());
    });
  });
}
