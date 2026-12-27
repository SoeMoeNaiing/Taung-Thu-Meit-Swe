import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/enums.dart' as enums;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../auth/auth_providers.dart';
import 'public_api_models.dart';

/// Error raised when a public backend route rejects a request.
class PublicApiException implements Exception {
  const PublicApiException(this.message, {this.statusCode, this.path});

  final String message;
  final int? statusCode;
  final String? path;

  bool get isRateLimited => statusCode == 429;

  @override
  String toString() => message;
}

class AgrilinkApiResponse {
  const AgrilinkApiResponse({required this.statusCode, required this.body});

  final int? statusCode;
  final String body;
}

/// Small transport seam so the API client can be tested without Appwrite.
abstract class AgrilinkApiTransport {
  Future<AgrilinkApiResponse> execute({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  });
}

/// Calls the anonymous-executable `agrilink-api` Function using custom paths.
class AppwriteFunctionTransport implements AgrilinkApiTransport {
  AppwriteFunctionTransport(
    this._functions, {
    this.functionId = AppwriteConfig.apiFunctionId,
  });

  final Functions _functions;
  final String functionId;

  @override
  Future<AgrilinkApiResponse> execute({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  }) async {
    final execution = await _functions.createExecution(
      functionId: functionId,
      body: body == null ? '' : jsonEncode(body),
      xasync: false,
      path: path,
      method: switch (method.toUpperCase()) {
        'GET' => enums.ExecutionMethod.gET,
        'PATCH' => enums.ExecutionMethod.pATCH,
        'PUT' => enums.ExecutionMethod.pUT,
        'DELETE' => enums.ExecutionMethod.dELETE,
        _ => enums.ExecutionMethod.pOST,
      },
      headers: const {'content-type': 'application/json'},
    );
    return AgrilinkApiResponse(
      statusCode: execution.responseStatusCode,
      body: execution.responseBody,
    );
  }
}

/// Typed client for the public routes exposed by the `agrilink-api` Function.
class AgrilinkPublicApi {
  const AgrilinkPublicApi(this._transport);

  final AgrilinkApiTransport _transport;

  Future<List<Announcement>> announcements() async {
    final data = await _requestJson('GET', '/public/announcements');
    final rows = data['rows'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Announcement.fromRow(Map<String, dynamic>.from(e)))
        .where((a) => a.title.trim().isNotEmpty || a.body.trim().isNotEmpty)
        .toList(growable: false);
  }

  Future<KnowledgeManifest> knowledgeManifest() async {
    final data = await _requestJson('GET', '/public/knowledge/manifest');
    return KnowledgeManifest.fromJson(data);
  }

  Future<KnowledgeChangesPage> knowledgeChanges({
    int after = 0,
    int? until,
  }) async {
    final data = await _requestJson(
      'GET',
      '/public/knowledge/changes',
      query: {'after': '$after', if (until != null) 'until': '$until'},
    );
    return KnowledgeChangesPage.fromJson(data, fallbackAfter: after);
  }

  Future<PublicKnowledgeDocument> knowledgeDocument(
    String documentId, {
    String? cursor,
  }) async {
    final data = await _requestJson(
      'GET',
      '/public/knowledge/documents/${Uri.encodeComponent(documentId)}',
      query: {if (cursor != null && cursor.isNotEmpty) 'cursor': cursor},
    );
    return PublicKnowledgeDocument.fromJson(data);
  }

  /// Searches published knowledge documents and returns grounded excerpts with
  /// document citations. An empty query can be combined with [cropType] or
  /// [category] to list relevant guidance for that crop/category.
  Future<KnowledgeSearchResult> searchKnowledge({
    String query = '',
    String? cropType,
    String? category,
    int limit = 5,
  }) async {
    final trimmedQuery = query.trim();
    final trimmedCrop = cropType?.trim() ?? '';
    final trimmedCategory = category?.trim() ?? '';
    if (trimmedQuery.isEmpty &&
        trimmedCrop.isEmpty &&
        trimmedCategory.isEmpty) {
      return const KnowledgeSearchResult(query: '', hits: []);
    }
    final data = await _requestJson(
      'GET',
      '/public/knowledge/search',
      query: {
        if (trimmedQuery.isNotEmpty) 'q': trimmedQuery,
        if (trimmedCrop.isNotEmpty) 'crop': trimmedCrop,
        if (trimmedCategory.isNotEmpty) 'category': trimmedCategory,
        'limit': '${limit.clamp(1, 10)}',
      },
    );
    return KnowledgeSearchResult.fromJson(data, fallbackQuery: trimmedQuery);
  }

  Future<TrackedStatus> track({
    required String type,
    required String reference,
    required String trackingToken,
  }) async {
    final data = await _requestJson(
      'POST',
      '/public/track',
      body: {
        'type': type,
        'reference': reference,
        'trackingToken': trackingToken,
      },
    );
    return TrackedStatus.fromJson(data);
  }

  Future<SubmittedReport> submitReport({
    required String township,
    required String city,
    String? village,
    double? latitude,
    double? longitude,
    required String cropType,
    String? aiDiseasePrediction,
    double? aiConfidence,
    String? aiModelVersion,
    required List<ReportImage> images,
  }) async {
    if (images.isEmpty || images.length > 3) {
      throw const PublicApiException(
        'Attach between 1 and 3 crop photos to submit a report.',
        statusCode: 422,
        path: '/public/reports',
      );
    }
    final body = <String, dynamic>{
      'township': township,
      'city': city,
      'cropType': cropType,
    };
    final trimmedVillage = village?.trim();
    if (trimmedVillage != null && trimmedVillage.isNotEmpty) {
      body['village'] = trimmedVillage;
    }
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    final prediction = aiDiseasePrediction?.trim();
    if (prediction != null && prediction.isNotEmpty) {
      body['aiDiseasePrediction'] = prediction;
    }
    if (aiConfidence != null) body['aiConfidence'] = aiConfidence;
    final modelVersion = aiModelVersion?.trim();
    if (modelVersion != null && modelVersion.isNotEmpty) {
      body['aiModelVersion'] = modelVersion;
    }
    body['images'] = [
      for (final image in images)
        {'name': image.name, 'content': image.base64Content},
    ];
    final data = await _requestJson('POST', '/public/reports', body: body);
    return SubmittedReport.fromJson(data);
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final fullPath = (query == null || query.isEmpty)
        ? path
        : Uri(path: path, queryParameters: query).toString();
    AgrilinkApiResponse response;
    try {
      response = await _transport.execute(
        method: method,
        path: fullPath,
        body: body,
      );
    } on AppwriteException catch (error) {
      throw PublicApiException(
        error.message ?? 'The server rejected this request.',
        statusCode: error.code,
        path: fullPath,
      );
    }

    final status = response.statusCode ?? 0;
    final raw = response.body.trim();
    dynamic decoded;
    if (raw.isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        decoded = raw;
      }
    }
    if (status < 200 || status >= 300) {
      final message = decoded is Map && decoded['error'] != null
          ? decoded['error'].toString()
          : (raw.isNotEmpty ? raw : 'The server rejected this request.');
      throw PublicApiException(message, statusCode: status, path: fullPath);
    }
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw PublicApiException(
      'Unexpected response from the server.',
      statusCode: status,
      path: fullPath,
    );
  }
}

final appwriteFunctionsProvider = Provider<Functions>((ref) {
  return Functions(ref.watch(appwriteClientProvider));
});

final agrilinkPublicApiProvider = Provider<AgrilinkPublicApi>((ref) {
  return AgrilinkPublicApi(
    AppwriteFunctionTransport(ref.watch(appwriteFunctionsProvider)),
  );
});
