import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/backend/agrilink_public_api.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';

class _Call {
  const _Call({required this.method, required this.path, this.body});

  final String method;
  final String path;
  final Map<String, dynamic>? body;
}

class _FakeTransport implements AgrilinkApiTransport {
  _FakeTransport(this.handler);

  Future<AgrilinkApiResponse> Function(
    String method,
    String path,
    Map<String, dynamic>? body,
  )
  handler;

  final calls = <_Call>[];

  @override
  Future<AgrilinkApiResponse> execute({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  }) {
    calls.add(_Call(method: method, path: path, body: body));
    return handler(method, path, body);
  }
}

AgrilinkApiResponse _json(Object data, {int status = 200}) {
  return AgrilinkApiResponse(statusCode: status, body: jsonEncode(data));
}

void main() {
  test('announcements parses rows and skips blank entries', () async {
    final transport = _FakeTransport((_, _, _) async {
      return _json({
        'rows': [
          {
            r'$id': 'a1',
            'title': 'Paddy pest alert',
            'body': 'Check leaves this week.',
            'category': 'alert',
            'townships': ['Taungoo', 'တောင်ငူ'],
            'publishAt': '2026-12-26T00:00:00.000+00:00',
            'expiresAt': '2027-01-10T00:00:00.000+00:00',
            'authorId': 'dept-1',
          },
          {r'$id': 'a2', 'title': '  ', 'body': ''},
          {
            r'$id': 'a3',
            'title': 'All townships',
            'body': 'General notice',
            'townships': '["Taungoo", "Bago"]',
          },
        ],
      });
    });
    final api = AgrilinkPublicApi(transport);

    final rows = await api.announcements();

    expect(rows, hasLength(2));
    expect(rows.first.id, 'a1');
    expect(rows.first.title, 'Paddy pest alert');
    expect(rows.first.category, 'alert');
    expect(rows.first.townships, ['Taungoo', 'တောင်ငူ']);
    expect(rows.first.authorId, 'dept-1');
    expect(rows.first.publishAt, DateTime.utc(2026, 12, 26));
    expect(rows.first.expiresAt, DateTime.utc(2027, 1, 10));
    expect(rows.last.townships, ['Taungoo', 'Bago']);
    expect(transport.calls.single.method, 'GET');
    expect(transport.calls.single.path, '/public/announcements');
    expect(transport.calls.single.body, isNull);
  });

  test(
    'knowledgeChanges sends after/until and parses string versions',
    () async {
      final transport = _FakeTransport((method, path, _) async {
        expect(method, 'GET');
        expect(path, '/public/knowledge/changes?after=5&until=9');
        return _json({
          'rows': [
            {
              r'$id': 'c1',
              'documentId': 'd1',
              'documentVersion': 2,
              'action': 'publish',
              'version': '7',
              'runId': 'run-1',
              'publishedAt': '2026-12-14T17:32:26.994+00:00',
            },
            {
              r'$id': 'c2',
              'documentId': 'd2',
              'action': 'unpublish',
              'syncVersion': 8,
              'documentVersion': '3',
            },
          ],
          'next': '9',
          'hasMore': true,
        });
      });
      final api = AgrilinkPublicApi(transport);

      final page = await api.knowledgeChanges(after: 5, until: 9);

      expect(page.rows, hasLength(2));
      expect(page.rows.first.version, 7);
      expect(page.rows.first.documentVersion, 2);
      expect(page.rows.first.runId, 'run-1');
      expect(
        page.rows.first.publishedAt,
        DateTime.parse('2026-12-14T17:32:26.994+00:00'),
      );
      expect(page.rows.last.version, 8);
      expect(page.rows.last.documentVersion, 3);
      expect(page.next, 9);
      expect(page.hasMore, isTrue);
    },
  );

  test(
    'knowledgeChanges falls back to last row version when next is absent',
    () async {
      final transport = _FakeTransport((_, _, _) async {
        return _json({
          'rows': [
            {'documentId': 'd1', 'action': 'publish', 'version': 11},
            {'documentId': 'd2', 'action': 'publish', 'version': 12},
          ],
        });
      });
      final api = AgrilinkPublicApi(transport);

      final page = await api.knowledgeChanges(after: 10);

      expect(transport.calls.single.path, '/public/knowledge/changes?after=10');
      expect(page.next, 12);
      expect(page.hasMore, isFalse);
    },
  );

  test('knowledgeChanges keeps fallback cursor when page is empty', () async {
    final api = AgrilinkPublicApi(
      _FakeTransport((_, _, _) async => _json({'rows': []})),
    );

    final page = await api.knowledgeChanges(after: 42);

    expect(page.rows, isEmpty);
    expect(page.next, 42);
    expect(page.hasMore, isFalse);
  });

  test('knowledgeDocument builds cursor path and parses chunks', () async {
    final transport = _FakeTransport((method, path, _) async {
      expect(method, 'GET');
      expect(path, '/public/knowledge/documents/doc_1?cursor=chunk-2');
      return _json({
        'document': {
          r'$id': 'doc_1',
          'title': 'Rice blast',
          'category': 'disease',
          'cropType': 'paddy',
          'language': 'my',
          'source': 'Department',
          'author': 'Dr. A',
          'description': 'Leaf spots',
          'version': 2,
          'contentHash': 'abc123',
        },
        'chunks': [
          {
            r'$id': 'ch_1',
            'documentId': 'doc_1',
            'position': 3,
            'text': 'Apply fungicide at first sign.',
            'embedding': [0.1, '0.2', 0.3],
            'documentVersion': 2,
            'runId': 'run-1',
            'language': 'my',
            'cropType': 'paddy',
            'category': 'disease',
            'source': 'Department',
          },
        ],
        'next': 'chunk-3',
      });
    });
    final api = AgrilinkPublicApi(transport);

    final result = await api.knowledgeDocument('doc_1', cursor: 'chunk-2');

    expect(result.document.id, 'doc_1');
    expect(result.document.title, 'Rice blast');
    expect(result.document.category, 'disease');
    expect(result.document.cropType, 'paddy');
    expect(result.document.version, 2);
    expect(result.chunks, hasLength(1));
    expect(result.chunks.single.position, 3);
    expect(result.chunks.single.embedding, [0.1, 0.2, 0.3]);
    expect(result.chunks.single.documentVersion, 2);
    expect(result.nextCursor, 'chunk-3');
  });

  test('track posts lookup fields and parses status', () async {
    final transport = _FakeTransport((method, path, body) async {
      expect(method, 'POST');
      expect(path, '/public/track');
      expect(body, {
        'type': 'shop_order',
        'reference': 'ORD-1',
        'trackingToken': 'token-1',
      });
      return _json({
        r'$id': 'row-1',
        'status': 'processing',
        'reference': 'ORD-1',
        'submittedAt': '2026-12-20T10:00:00.000Z',
        'officerComments': 'Being packed',
        'total': '12000',
        r'$updatedAt': '2026-12-21T10:00:00.000Z',
      });
    });
    final api = AgrilinkPublicApi(transport);

    final status = await api.track(
      type: 'shop_order',
      reference: 'ORD-1',
      trackingToken: 'token-1',
    );

    expect(status.id, 'row-1');
    expect(status.status, 'processing');
    expect(status.officerComments, 'Being packed');
    expect(status.total, 12000);
    expect(status.updatedAt, DateTime.utc(2026, 12, 21, 10));
  });

  test(
    'submitReport validates photo count and omits blank optional fields',
    () async {
      final transport = _FakeTransport((method, path, body) async {
        expect(method, 'POST');
        expect(path, '/public/reports');
        expect(body, containsPair('township', 'Taungoo'));
        expect(body, containsPair('city', 'Taungoo'));
        expect(body, containsPair('cropType', 'paddy'));
        expect(body!.containsKey('village'), isFalse);
        expect(body.containsKey('aiDiseasePrediction'), isFalse);
        expect(body.containsKey('aiModelVersion'), isFalse);
        expect(body['images'], [
          {'name': 'leaf.jpg', 'content': 'base64-1'},
          {'name': 'stem.jpg', 'content': 'base64-2'},
        ]);
        return _json({
          'reportId': 'rep-1',
          'trackingToken': 'tok-2',
        }, status: 201);
      });
      final api = AgrilinkPublicApi(transport);

      final image = ReportImage(name: 'leaf.jpg', base64Content: 'base64-1');
      await expectLater(
        api.submitReport(
          township: 'Taungoo',
          city: 'Taungoo',
          cropType: 'paddy',
          images: const [],
        ),
        throwsA(
          isA<PublicApiException>().having((e) => e.statusCode, 'status', 422),
        ),
      );
      await expectLater(
        api.submitReport(
          township: 'Taungoo',
          city: 'Taungoo',
          cropType: 'paddy',
          images: List.filled(
            4,
            ReportImage(name: 'a.jpg', base64Content: 'x'),
          ),
        ),
        throwsA(
          isA<PublicApiException>().having((e) => e.statusCode, 'status', 422),
        ),
      );
      expect(transport.calls, isEmpty);

      final submitted = await api.submitReport(
        township: 'Taungoo',
        city: 'Taungoo',
        village: '  ',
        cropType: 'paddy',
        aiDiseasePrediction: '  ',
        aiModelVersion: '  ',
        images: [
          image,
          const ReportImage(name: 'stem.jpg', base64Content: 'base64-2'),
        ],
      );

      expect(submitted.reportId, 'rep-1');
      expect(submitted.trackingToken, 'tok-2');
      expect(transport.calls, hasLength(1));
    },
  );

  test('non-2xx responses surface message and rate-limit flag', () async {
    final transport = _FakeTransport((_, _, _) async {
      return _json({'error': 'Too many requests'}, status: 429);
    });
    final api = AgrilinkPublicApi(transport);

    await expectLater(
      api.announcements(),
      throwsA(
        isA<PublicApiException>()
            .having((e) => e.message, 'message', 'Too many requests')
            .having((e) => e.statusCode, 'status', 429)
            .having((e) => e.path, 'path', '/public/announcements')
            .having((e) => e.isRateLimited, 'isRateLimited', isTrue),
      ),
    );
  });

  test('non-JSON error bodies keep the raw response as message', () async {
    final api = AgrilinkPublicApi(
      _FakeTransport(
        (_, _, _) async =>
            const AgrilinkApiResponse(statusCode: 502, body: 'Bad gateway'),
      ),
    );

    await expectLater(
      api.knowledgeManifest(),
      throwsA(
        isA<PublicApiException>()
            .having((e) => e.message, 'message', 'Bad gateway')
            .having((e) => e.statusCode, 'status', 502),
      ),
    );
  });

  test('AppwriteException is translated to PublicApiException', () async {
    final api = AgrilinkPublicApi(
      _FakeTransport(
        (_, _, _) async => throw AppwriteException('Function failed', 500),
      ),
    );

    await expectLater(
      api.announcements(),
      throwsA(
        isA<PublicApiException>()
            .having((e) => e.message, 'message', 'Function failed')
            .having((e) => e.statusCode, 'status', 500),
      ),
    );
  });

  test('unexpected non-object JSON response is rejected', () async {
    final api = AgrilinkPublicApi(
      _FakeTransport((_, _, _) async => _json([1, 2, 3])),
    );

    await expectLater(
      api.announcements(),
      throwsA(
        isA<PublicApiException>().having(
          (e) => e.message,
          'message',
          'Unexpected response from the server.',
        ),
      ),
    );
  });

  test('searchKnowledge encodes params and parses grounded hits', () async {
    final transport = _FakeTransport((method, path, _) async {
      expect(method, 'GET');
      expect(path, startsWith('/public/knowledge/search?'));
      final uri = Uri.parse(path);
      expect(uri.queryParameters['q'], 'စပါးဂုတ်ကျိုးရောဂါ');
      expect(uri.queryParameters['crop'], 'စပါး');
      expect(uri.queryParameters['category'], 'disease');
      expect(uri.queryParameters['limit'], '3');
      return _json({
        'query': 'စပါးဂုတ်ကျိုးရောဂါ',
        'version': '14',
        'count': 1,
        'rows': [
          {
            'document': {
              r'$id': 'doc_rice',
              'title': 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
              'category': 'disease',
              'cropType': 'စပါး',
              'language': 'my',
              'source': 'Department of Agriculture',
              'version': 2,
              'contentHash': 'hash-1',
            },
            'chunk': {
              r'$id': 'chunk_1',
              'documentId': 'doc_rice',
              'position': 0,
              'text': 'Apply fungicide when symptoms appear.',
              'documentVersion': 2,
              'runId': 'run-1',
              'language': 'my',
            },
            'score': 0.98,
            'snippet': 'Apply fungicide when symptoms appear.',
            'matchedTerms': ['rice', 'blast'],
          },
        ],
      });
    });
    final api = AgrilinkPublicApi(transport);

    final result = await api.searchKnowledge(
      query: '  စပါးဂုတ်ကျိုးရောဂါ  ',
      cropType: 'စပါး',
      category: 'disease',
      limit: 3,
    );

    expect(result.query, 'စပါးဂုတ်ကျိုးရောဂါ');
    expect(result.version, 14);
    expect(result.fromCache, isFalse);
    expect(result.hits, hasLength(1));
    final hit = result.hits.single;
    expect(hit.document.id, 'doc_rice');
    expect(hit.document.title, 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)');
    expect(hit.document.cropType, 'စပါး');
    expect(hit.document.version, 2);
    expect(hit.chunk.id, 'chunk_1');
    expect(hit.chunk.documentId, 'doc_rice');
    expect(hit.chunk.documentVersion, 2);
    expect(hit.chunk.runId, 'run-1');
    expect(hit.score, 0.98);
    expect(hit.snippet, 'Apply fungicide when symptoms appear.');
    expect(hit.matchedTerms, ['rice', 'blast']);

    final cached = result.asCached();
    expect(cached.fromCache, isTrue);
    expect(cached.hits.single.document.id, 'doc_rice');
  });

  test(
    'searchKnowledge clamps limit and skips calls for empty input',
    () async {
      final transport = _FakeTransport((_, path, _) async {
        expect(Uri.parse(path).queryParameters['limit'], '10');
        return _json({'query': 'blast', 'version': '1', 'rows': []});
      });
      final api = AgrilinkPublicApi(transport);

      final empty = await api.searchKnowledge(query: '   ');
      expect(empty.hits, isEmpty);
      expect(transport.calls, isEmpty);

      await api.searchKnowledge(query: 'blast', limit: 99);
      expect(transport.calls, hasLength(1));
      final uri = Uri.parse(transport.calls.single.path);
      expect(uri.queryParameters.containsKey('crop'), isFalse);
      expect(uri.queryParameters.containsKey('category'), isFalse);
      expect(uri.queryParameters['limit'], '10');
    },
  );

  test('KnowledgeManifest parses defaults and optional fields', () {
    final manifest = KnowledgeManifest.fromJson({
      'version': '12',
      'diseaseVersion': '4',
      'embeddingModel': 'intfloat/multilingual-e5-small',
      'dimensions': 384,
      'onnxModel': 'Xenova/multilingual-e5-small',
      'vectorBackend': 'database-embedding-array',
    });

    expect(manifest.version, 12);
    expect(manifest.diseaseVersion, '4');
    expect(manifest.embeddingModel, 'intfloat/multilingual-e5-small');
    expect(manifest.dimensions, 384);
    expect(manifest.queryPrefix, 'query: ');
    expect(manifest.passagePrefix, 'passage: ');

    final fallback = KnowledgeManifest.fromJson({});
    expect(fallback.version, 0);
    expect(fallback.dimensions, 384);
  });
}
