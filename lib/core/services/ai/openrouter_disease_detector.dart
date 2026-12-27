import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import 'disease_detector.dart';
import 'detection_outcome.dart';
import 'model_chain.dart';
import 'plant_doctor_prompt.dart';

class OpenRouterDiseaseDetector implements DiseaseDetector {
  OpenRouterDiseaseDetector(this._dio, {required this.apiKey});
  final Dio _dio;
  final String apiKey;

  static const String model = String.fromEnvironment(
    'OPENROUTER_MODEL',
    defaultValue: 'nvidia/nemotron-3.5-super-vl:free',
  );
  static const String _url = 'https://openrouter.ai/api/v1/chat/completions';
  static const int _maxBytes = 15 * 1024 * 1024;

  /// Keep this small: every attempt (including failed ones) counts against
  /// OpenRouter's 50 free requests/day allowance.
  static const int _maxModelsPerDetect = 2;
  static const int _maxAttemptsPerModel = 2;
  static const Duration _defaultBackoff = Duration(seconds: 3);

  static const String _prompt = kPlantDoctorPrompt;

  @override
  Future<DetectionOutcome> detect(String imagePath) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      return DetectionOutcome.failure(error: 'Image not found: $imagePath');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      return DetectionOutcome.failure(
        error:
            'Image too large (${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB)',
      );
    }

    final ext = p.extension(imagePath).toLowerCase();
    final mime = ext == '.png' ? 'image/png' : 'image/jpeg';
    final b64 = base64Encode(bytes);

    Response<Map<String, dynamic>>? res;
    String usedModel = model;
    String? lastError;
    int? lastStatus;

    final chain = buildModelChain(model).take(_maxModelsPerDetect).toList();

    outer:
    for (final candidate in chain) {
      for (var attempt = 1; attempt <= _maxAttemptsPerModel; attempt++) {
        try {
          final r = await _dio.post<Map<String, dynamic>>(
            _url,
            data: {
              'model': candidate,
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {'type': 'text', 'text': _prompt},
                    {
                      'type': 'image_url',
                      'image_url': {'url': 'data:$mime;base64,$b64'},
                    },
                  ],
                },
              ],
              'max_tokens': 2000,
              'temperature': 0.1,
              'reasoning': {'effort': 'none'},
            },
            options: Options(
              headers: {
                'Authorization': 'Bearer $apiKey',
                'Content-Type': 'application/json',
                'HTTP-Referer': 'https://taungthumeitswe.app',
                'X-Title': 'Taung Thu Meit Swe',
                'X-OpenRouter-Cache': 'false',
              },
              receiveTimeout: const Duration(seconds: 120),
              sendTimeout: const Duration(seconds: 60),
            ),
          );
          if (r.statusCode == 200 && r.data?['choices'] != null) {
            res = r;
            usedModel = candidate;
            break outer;
          }
          lastError = 'HTTP ${r.statusCode} with no choices';
          break;
        } on DioException catch (e) {
          final code = e.response?.statusCode;
          lastStatus = code;
          lastError = _errorSummary(e);

          if (code == 429) {
            final wait = _retryAfter(e.response?.headers) ?? _defaultBackoff;
            if (attempt < _maxAttemptsPerModel) {
              await Future<void>.delayed(wait);
              continue;
            }
            break; // try the next model
          }
          if (code == 404 || code == 503) {
            break; // model unavailable — try next
          }
          // 400 / 401 / 402 / 403: do not retry
          return DetectionOutcome.failure(
            error: lastError,
            httpStatus: code,
            rawContent: e.response?.data?.toString(),
          );
        }
      }
    }

    if (res == null) {
      return DetectionOutcome.failure(
        error: 'All models failed. Last error: $lastError',
        httpStatus: lastStatus,
      );
    }

    final data = res.data!;
    final usage = data['usage'] as Map<String, dynamic>?;
    final completionDetails =
        usage?['completion_tokens_details'] as Map<String, dynamic>?;
    final choices = data['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      return DetectionOutcome.failure(
        error: 'No choices returned',
        httpStatus: res.statusCode,
        promptTokens: (usage?['prompt_tokens'] as num?)?.toInt(),
        completionTokens: (usage?['completion_tokens'] as num?)?.toInt(),
      );
    }
    final first = choices.first as Map<String, dynamic>;
    final message = first['message'] as Map<String, dynamic>;
    final content = (message['content'] as String?) ?? '';
    final finishReason = first['finish_reason'] as String?;

    final promptTokens = (usage?['prompt_tokens'] as num?)?.toInt();
    final completionTokens = (usage?['completion_tokens'] as num?)?.toInt();
    final reasoningTokens = (completionDetails?['reasoning_tokens'] as num?)
        ?.toInt();

    if (content.trim().isEmpty) {
      return DetectionOutcome.failure(
        error:
            'Empty content — finish_reason=$finishReason, '
            'reasoning_tokens=$reasoningTokens',
        httpStatus: res.statusCode,
        finishReason: finishReason,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        reasoningTokens: reasoningTokens,
      );
    }

    Map<String, dynamic>? parsed;
    String? parseError;
    try {
      parsed = extractPlantDoctorJson(content);
    } catch (e) {
      parseError = e.toString();
    }

    if (parsed == null) {
      return DetectionOutcome.failure(
        error: parseError ?? 'Could not parse JSON',
        httpStatus: res.statusCode,
        finishReason: finishReason,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        reasoningTokens: reasoningTokens,
        rawContent: content,
      );
    }

    return DetectionOutcome.success(
      detection: DiseaseDetection.fromModelJson(
        parsed,
        model: usedModel,
        rawResponse: content,
      ),
      httpStatus: res.statusCode,
      finishReason: finishReason,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      reasoningTokens: reasoningTokens,
      rawContent: content,
    );
  }

  Duration? _retryAfter(Headers? headers) {
    final raw = headers?.value('retry-after');
    if (raw == null) return null;
    final secs = int.tryParse(raw.trim());
    if (secs == null) return null;
    return Duration(seconds: secs.clamp(1, 15));
  }

  String _errorSummary(DioException e) {
    final code = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map) {
      final err = data['error'];
      if (err is Map) {
        final msg = err['message']?.toString();
        final meta = err['metadata'];
        final provider = meta is Map ? meta['provider_name']?.toString() : null;
        final detail = provider == null ? '' : ' [provider: $provider]';
        return 'HTTP $code: $msg$detail';
      }
    }
    return 'HTTP $code: ${e.message}';
  }
}
