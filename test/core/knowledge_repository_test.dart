import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/backend/agrilink_public_api.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';

typedef _Handler = Future<AgrilinkApiResponse> Function(
  String method,
  String path,
  Map<String, dynamic>? body,
);

class _MutableTransport implements AgrilinkApiTransport {
  _MutableTransport(this.handler);

  _Handler handler;
  final calls = <String>[];

  @override
  Future<AgrilinkApiResponse> execute({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  }) {
    calls.add('$method $path');
    return handler(method, path, body);
  }
}

AgrilinkApiResponse _json(Object data) {
  return AgrilinkApiResponse(statusCode: 200, body: jsonEncode(data));
}

Map<String, dynamic> _documentRow(
  String id,
  String title,
  String cropType, {
  int version = 1,
  String? runId,
}) {
  return {
    r'$id': id,
    'title': title,
    'category': 'disease',
    'cropType': cropType,
    'language': 'my',
    'source': 'Department of Agriculture',
    'author': 'Extension team',
    'description': 'Published guidance',
    'version': version,
    'contentHash': 'hash-$version',
    'processingRunId': runId,
  };
}

Map<String, dynamic> _chunkRow(
  String id,
  String documentId,
  int position,
  String text, {
  String? runId,
  int documentVersion = 1,
}) {
  return {
    r'$id': id,
    'documentId': documentId,
    'position': position,
    'text': text,
    'documentVersion': documentVersion,
    'runId': runId,
    'language': 'my',
  };
}

_Handler _scriptedBackend({required int Function() version}) {
  return (method, path, _) async {
    final uri = Uri.parse(path);
    if (uri.path == '/public/knowledge/manifest') {
      return _json({
        'version': '${version()}',
        'embeddingModel': 'intfloat/multilingual-e5-small',
        'dimensions': 384,
      });
    }
    if (uri.path == '/public/knowledge/changes') {
      final after = int.tryParse(uri.queryParameters['after'] ?? '') ?? 0;
      final until = int.tryParse(uri.queryParameters['until'] ?? '') ?? 0;
      if (after == 0) {
        return _json({
          'rows': [
            {
              r'$id': 'v1',
              'documentId': 'doc_rice',
              'documentVersion': 1,
              'action': 'publish',
              'version': '1',
              'runId': 'run-rice',
              'publishedAt': '2026-12-20T00:00:00.000Z',
            },
          ],
          'next': '1',
          'hasMore': true,
        });
      }
      if (after == 1) {
        return _json({
          'rows': [
            {
              r'$id': 'v2',
              'documentId': 'doc_mung',
              'documentVersion': 1,
              'action': 'publish',
              'version': '2',
              'runId': 'run-mung',
            },
            {
              r'$id': 'v3',
              'documentId': 'doc_peanut',
              'documentVersion': 1,
              'action': 'publish',
              'version': '3',
            },
          ],
          'next': '3',
          'hasMore': false,
        });
      }
      if (after == 3 && until >= 5) {
        return _json({
          'rows': [
            {
              r'$id': 'v4',
              'documentId': 'doc_mung',
              'documentVersion': 1,
              'action': 'archive',
              'version': '4',
            },
            {
              r'$id': 'v5',
              'documentId': 'doc_rice',
              'documentVersion': 2,
              'action': 'publish',
              'version': '5',
              'runId': 'run-rice',
            },
          ],
          'next': '5',
          'hasMore': false,
        });
      }
      return _json({'rows': [], 'next': '${after}', 'hasMore': false});
    }
    if (uri.path == '/public/knowledge/documents/doc_rice') {
      if (version() >= 5) {
        return _json({
          'document': _documentRow(
            'doc_rice',
            'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
            'စပါး',
            version: 2,
            runId: 'run-rice',
          ),
          'chunks': [
            _chunkRow(
              'chunk_new',
              'doc_rice',
              0,
              'စပါးဂုတ်ကျိုးရောဂါ မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။',
              runId: 'run-rice',
              documentVersion: 2,
            ),
          ],
          'next': null,
        });
      }
      final cursor = uri.queryParameters['cursor'];
      if (cursor == null) {
        return _json({
          'document': _documentRow(
            'doc_rice',
            'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
            'စပါး',
            runId: 'run-rice',
          ),
          'chunks': [
            _chunkRow(
              'chunk_2',
              'doc_rice',
              1,
              'ရောဂါလက္ခဏာများကို စောစီးစွာ စစ်ဆေးပါ။',
              runId: 'run-rice',
            ),
            _chunkRow(
              'chunk_1',
              'doc_rice',
              0,
              'စပါးဂုတ်ကျိုးရောဂါသည် စပါးခင်းတွင် အဖြစ်များသည်။',
              runId: 'run-rice',
            ),
          ],
          'next': 'chunk_2',
        });
      }
      if (cursor == 'chunk_2') {
        return _json({
          'document': _documentRow(
            'doc_rice',
            'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
            'စပါး',
            runId: 'run-rice',
          ),
          'chunks': [
            _chunkRow(
              'chunk_3',
              'doc_rice',
              2,
              'မန်ကိုဇက် မှိုသတ်ဆေးကို အညွှန်းအတိုင်း ဖျန်းပါ။',
              runId: 'run-rice',
            ),
          ],
          'next': null,
        });
      }
    }
    if (uri.path == '/public/knowledge/documents/doc_mung') {
      return _json({
        'document': _documentRow(
          'doc_mung',
          'မတ်ပဲ ပဲတီစိမ်း ဖားဥမှိုရောဂါ',
          'မတ်ပဲ ပဲတီစိမ်း',
          runId: 'run-mung',
        ),
        'chunks': [
          _chunkRow(
            'mung_1',
            'doc_mung',
            0,
            'ဖားဥမှိုရောဂါကို မှိုသတ်ဆေးဖြင့် ကာကွယ်ပါ။',
            runId: 'run-mung',
          ),
        ],
      });
    }
    if (uri.path == '/public/knowledge/documents/doc_peanut') {
      return _json({
        'document': _documentRow('doc_peanut', 'မြေပဲသံချေးရောဂါ', 'မြေပဲ'),
        'chunks': [
          _chunkRow(
            'peanut_1',
            'doc_peanut',
            0,
            'မြေပဲသံချေးရောဂါအတွက် Propiconazole မှိုသတ်ဆေး အသုံးပြုပါ။',
          ),
        ],
      });
    }
    throw Exception('Unexpected request $method $path');
  };
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test(
    'sync follows manifest, paged changes and paged document chunks',
    () async {
      var version = 3;
      final transport = _MutableTransport(
        _scriptedBackend(version: () => version),
      );
      final repo = KnowledgeRepository(
        api: AgrilinkPublicApi(transport),
        prefs: prefs,
        clock: () => DateTime.utc(2026, 12, 27, 9),
      );

      final first = await repo.syncIfNeeded();

      expect(first.version, 3);
      expect(first.documentCount, 3);
      expect(first.updated, isTrue);
      expect(first.offline, isFalse);
      expect(repo.cachedVersion, 3);
      expect(repo.cachedDocuments(), hasLength(3));

      final rice = repo.cachedDocuments().firstWhere(
        (doc) => doc.document.id == 'doc_rice',
      );
      expect(rice.chunks.map((chunk) => chunk.id).toList(), [
        'chunk_1',
        'chunk_2',
        'chunk_3',
      ]);
      expect(rice.chunks.map((chunk) => chunk.position).toList(), [0, 1, 2]);

      expect(transport.calls, [
        'GET /public/knowledge/manifest',
        'GET /public/knowledge/changes?after=0&until=3',
        'GET /public/knowledge/documents/doc_rice',
        'GET /public/knowledge/documents/doc_rice?cursor=chunk_2',
        'GET /public/knowledge/changes?after=1&until=3',
        'GET /public/knowledge/documents/doc_mung',
        'GET /public/knowledge/documents/doc_peanut',
      ]);

      final raw = prefs.getString(KnowledgeRepository.cacheKey);
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect(decoded['version'], 3);
      expect(decoded['savedAt'], '2026-12-27T09:00:00.000Z');
      expect((decoded['documents'] as List), hasLength(3));

      transport.calls.clear();
      final second = await repo.syncIfNeeded();
      expect(second.updated, isFalse);
      expect(second.version, 3);
      expect(transport.calls, ['GET /public/knowledge/manifest']);

      version = 5;
      transport.calls.clear();
      final third = await repo.syncIfNeeded();
      expect(third.version, 5);
      expect(third.updated, isTrue);
      expect(third.documentCount, 2);
      expect(transport.calls, [
        'GET /public/knowledge/manifest',
        'GET /public/knowledge/changes?after=3&until=5',
        'GET /public/knowledge/documents/doc_rice',
      ]);

      final ids = repo.cachedDocuments().map((d) => d.document.id).toSet();
      expect(ids, {'doc_rice', 'doc_peanut'});
      final updatedRice = repo.cachedDocuments().firstWhere(
        (doc) => doc.document.id == 'doc_rice',
      );
      expect(updatedRice.document.version, 2);
      expect(updatedRice.chunks.single.id, 'chunk_new');
    },
  );

  test(
    'offline sync keeps cached snapshot and search falls back locally',
    () async {
      var version = 3;
      final transport = _MutableTransport(
        _scriptedBackend(version: () => version),
      );
      final repo = KnowledgeRepository(
        api: AgrilinkPublicApi(transport),
        prefs: prefs,
      );
      await repo.syncIfNeeded();
      expect(repo.cachedDocuments(), hasLength(3));

      transport.handler = (_, _, _) async => throw Exception('offline');
      transport.calls.clear();

      final rice = await repo.search(
        query: 'စပါးဂုတ်ကျိုးရောဂါ',
        cropType: 'စပါး',
      );
      expect(rice.fromCache, isTrue);
      expect(rice.version, 3);
      expect(rice.hits.first.document.id, 'doc_rice');
      expect(rice.hits.first.snippet, contains('စပါးဂုတ်ကျိုးရောဂါ'));
      expect(
        transport.calls.single,
        startsWith('GET /public/knowledge/search?'),
      );

      final mung = await repo.search(
        query: 'powdery mildew',
        cropType: 'mungbean',
      );
      expect(mung.fromCache, isTrue);
      expect(mung.hits.first.document.id, 'doc_mung');

      final cached = repo.cachedSearch(query: 'rust', cropType: 'groundnut');
      expect(cached.fromCache, isTrue);
      expect(cached.hits.first.document.id, 'doc_peanut');

      version = 9;
      final sync = await repo.syncIfNeeded();
      expect(sync.offline, isTrue);
      expect(sync.updated, isFalse);
      expect(sync.version, 3);
      expect(sync.documentCount, 3);
      expect(repo.cachedVersion, 3);
      expect(repo.cachedDocuments(), hasLength(3));
    },
  );

  test('online search upserts returned hits for later offline use', () async {
    final transport = _MutableTransport((method, path, _) async {
      if (path.startsWith('/public/knowledge/search?')) {
        return _json({
          'query': 'blast',
          'version': '14',
          'rows': [
            {
              'document': _documentRow(
                'doc_extra',
                'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
                'စပါး',
                runId: 'run-extra',
              ),
              'chunk': _chunkRow(
                'chunk_extra',
                'doc_extra',
                0,
                'Apply copper fungicide at the first sign of rice blast.',
                runId: 'run-extra',
              ),
              'score': 0.97,
              'snippet':
                  'Apply copper fungicide at the first sign of rice blast.',
              'matchedTerms': ['blast'],
            },
          ],
        });
      }
      throw Exception('offline');
    });
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
    );

    final online = await repo.search(query: 'blast', limit: 2);
    expect(online.fromCache, isFalse);
    expect(online.version, 14);
    expect(online.hits.single.document.id, 'doc_extra');
    expect(
      transport.calls.single,
      'GET /public/knowledge/search?q=blast&limit=2',
    );

    final cachedDocs = repo.cachedDocuments();
    expect(cachedDocs, hasLength(1));
    expect(cachedDocs.single.document.id, 'doc_extra');
    expect(cachedDocs.single.chunks.single.id, 'chunk_extra');

    transport.handler = (_, _, _) async => throw Exception('offline');
    final offline = await repo.search(query: 'blast');
    expect(offline.fromCache, isTrue);
    expect(offline.hits.first.document.id, 'doc_extra');
    expect(offline.version, 0);

    final offlineSync = await repo.syncIfNeeded();
    expect(offlineSync.offline, isTrue);
    expect(offlineSync.documentCount, 1);
  });

  test('empty server search response is not treated as a failure', () async {
    final transport = _MutableTransport((_, path, _) async {
      expect(path, startsWith('/public/knowledge/search?'));
      return _json({'query': 'nothing', 'version': '3', 'rows': []});
    });
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
    );

    final result = await repo.search(query: 'nothing');
    expect(result.fromCache, isFalse);
    expect(result.hits, isEmpty);
  });

  test('malformed cache is ignored and sync rebuilds from zero', () async {
    await prefs.setString(KnowledgeRepository.cacheKey, '{not-json');
    var version = 3;
    final transport = _MutableTransport(
      _scriptedBackend(version: () => version),
    );
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
    );
    expect(repo.cachedDocuments(), isEmpty);
    expect(repo.cachedVersion, 0);

    final result = await repo.syncIfNeeded();
    expect(result.version, 3);
    expect(result.documentCount, 3);

    // A single malformed document is skipped while valid cached entries stay.
    await prefs.setString(
      KnowledgeRepository.cacheKey,
      jsonEncode({
        'version': 2,
        'documents': [
          {
            'document': {'id': ''},
            'chunks': [],
          },
          'not-a-map',
          {
            'document': {
              r'$id': 'doc_valid',
              'title': 'Saved doc',
              'category': 'disease',
            },
            'chunks': [
              {
                'id': 'c1',
                'documentId': 'doc_valid',
                'position': 0,
                'text': 'x',
              },
              {
                'id': 'c2',
                'documentId': 'doc_valid',
                'position': 1,
                'text': '  ',
              },
            ],
          },
        ],
      }),
    );
    expect(repo.cachedVersion, 2);
    final docs = repo.cachedDocuments();
    expect(docs, hasLength(1));
    expect(docs.single.document.id, 'doc_valid');
    expect(docs.single.chunks.single.id, 'c1');

    // When no valid document survives, the next sync rebuilds from version 0.
    await prefs.setString(
      KnowledgeRepository.cacheKey,
      jsonEncode({
        'version': 2,
        'documents': [
          {
            'document': {'id': ''},
            'chunks': [],
          },
          'not-a-map',
        ],
      }),
    );
    transport.calls.clear();
    final rebuilt = await repo.syncIfNeeded();
    expect(rebuilt.version, 3);
    expect(rebuilt.documentCount, 3);
    expect(
      transport.calls,
      contains('GET /public/knowledge/changes?after=0&until=3'),
    );
  });

  test('concurrent sync calls share a single in-flight request', () async {
    final gate = Completer<AgrilinkApiResponse>();
    var manifestCalls = 0;
    final transport = _MutableTransport((method, path, _) async {
      if (path == '/public/knowledge/manifest') {
        manifestCalls++;
        return gate.future;
      }
      if (path.startsWith('/public/knowledge/changes')) {
        return _json({'rows': [], 'next': '0', 'hasMore': false});
      }
      throw Exception('unexpected $path');
    });
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
    );

    final first = repo.syncIfNeeded();
    final second = repo.syncIfNeeded();
    expect(identical(first, second), isTrue);
    gate.complete(
      _json({
        'version': '1',
        'embeddingModel': 'intfloat/multilingual-e5-small',
        'dimensions': 384,
      }),
    );
    final results = await Future.wait([first, second]);
    expect(results.every((r) => r.version == 1), isTrue);
    expect(manifestCalls, 1);

    transport.calls.clear();
    final third = await repo.syncIfNeeded();
    expect(third.updated, isFalse);
    expect(manifestCalls, 2);
    expect(transport.calls, ['GET /public/knowledge/manifest']);
  });

  test('legacy v1 cache is ignored and v2 key is used', () async {
    expect(KnowledgeRepository.cacheKey, 'knowledge_cache_v2');
    expect(KnowledgeRepository.legacyCacheKey, 'knowledge_cache_v1');
    await prefs.setString(
      KnowledgeRepository.legacyCacheKey,
      jsonEncode({
        'version': 9,
        'documents': [
          {
            'document': _documentRow('doc_legacy', 'စပါးရောဂါ', 'စပါး'),
            'chunks': [
              _chunkRow(
                'legacy_1',
                'doc_legacy',
                0,
                'စပါးဂုတ်ကျိုးရောဂါ မန်ကိုဇက် မှိုသတ်ဆေး',
              ),
            ],
          },
        ],
      }),
    );
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(
        _MutableTransport((_, _, _) async => throw Exception('offline')),
      ),
      prefs: prefs,
    );

    expect(repo.cachedVersion, 0);
    expect(repo.cachedDocuments(), isEmpty);
    expect(repo.cachedSearch(query: 'စပါးဂုတ်ကျိုး').hits, isEmpty);
    // Reading v2 must not mutate or delete the old cache blob.
    expect(prefs.getString(KnowledgeRepository.legacyCacheKey), isNotNull);
    expect(prefs.getString(KnowledgeRepository.cacheKey), isNull);
  });

  test('cache parse drops corrupted chunks but keeps clean ones', () async {
    const corruptText = 'စပ ါးခင်ါးမ ာါးတွင် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';
    await prefs.setString(
      KnowledgeRepository.cacheKey,
      jsonEncode({
        'version': 4,
        'documents': [
          {
            'document': _documentRow('doc_rice', 'စပါးဂုတ်ကျိုးရောဂါ', 'စပါး'),
            'chunks': [
              _chunkRow('chunk_corrupt', 'doc_rice', 0, corruptText),
              _chunkRow(
                'chunk_clean',
                'doc_rice',
                1,
                'စပါးဂုတ်ကျိုးရောဂါအတွက် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။',
              ),
            ],
          },
          {
            'document': _documentRow('doc_bad', 'စပါးဂုတ်ကျိုးရောဂါ', 'စပါး'),
            'chunks': [_chunkRow('only_bad', 'doc_bad', 0, corruptText)],
          },
        ],
      }),
    );
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(
        _MutableTransport((_, _, _) async => throw Exception('offline')),
      ),
      prefs: prefs,
    );

    expect(repo.cachedVersion, 4);
    final docs = repo.cachedDocuments();
    final rice = docs.firstWhere((doc) => doc.document.id == 'doc_rice');
    expect(rice.chunks.map((chunk) => chunk.id), ['chunk_clean']);
    final bad = docs.firstWhere((doc) => doc.document.id == 'doc_bad');
    expect(bad.chunks, isEmpty);

    final result = repo.cachedSearch(query: 'စပါးဂုတ်ကျိုးရောဂါ');
    expect(result.hits, hasLength(1));
    expect(result.hits.single.chunk.id, 'chunk_clean');
  });

  test('sync document fetch skips corrupted chunks', () async {
    const corruptText = 'စပ ါးခင်ါးမ ာါးတွင် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';
    final transport = _MutableTransport((method, path, _) async {
      final uri = Uri.parse(path);
      if (uri.path == '/public/knowledge/manifest') {
        return _json({
          'version': '1',
          'embeddingModel': 'intfloat/multilingual-e5-small',
          'dimensions': 384,
        });
      }
      if (uri.path == '/public/knowledge/changes') {
        return _json({
          'rows': [
            {
              r'$id': 'v1',
              'documentId': 'doc_rice',
              'documentVersion': 1,
              'action': 'publish',
              'version': '1',
              'runId': 'run-rice',
            },
          ],
          'next': '1',
          'hasMore': false,
        });
      }
      if (uri.path == '/public/knowledge/documents/doc_rice') {
        return _json({
          'document': _documentRow(
            'doc_rice',
            'စပါးဂုတ်ကျိုးရောဂါ',
            'စပါး',
            runId: 'run-rice',
          ),
          'chunks': [
            _chunkRow(
              'chunk_corrupt',
              'doc_rice',
              0,
              corruptText,
              runId: 'run-rice',
            ),
            _chunkRow(
              'chunk_clean',
              'doc_rice',
              1,
              'စပါးဂုတ်ကျိုးရောဂါအတွက် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။',
              runId: 'run-rice',
            ),
          ],
          'next': null,
        });
      }
      throw Exception('Unexpected request $method $path');
    });
    final repo = KnowledgeRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
    );

    final result = await repo.syncIfNeeded();
    expect(result.version, 1);
    expect(result.updated, isTrue);
    expect(result.documentCount, 1);
    final doc = repo.cachedDocuments().single;
    expect(doc.chunks.map((chunk) => chunk.id), ['chunk_clean']);

    final cached = repo.cachedSearch(query: 'စပါးဂုတ်ကျိုးရောဂါ');
    expect(cached.hits.single.chunk.id, 'chunk_clean');
  });

  test(
    'online search filters corrupted hits before returning or caching',
    () async {
      const corruptText =
          'စပ ါးခင်ါးမ ာါးတွင် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';
      const cleanText =
          'စပါးဂုတ်ကျိုးရောဂါအတွက် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';
      final transport = _MutableTransport((_, path, _) async {
        expect(path, startsWith('/public/knowledge/search?'));
        return _json({
          'query': 'စပါးဂုတ်ကျိုးရောဂါ',
          'version': '12',
          'rows': [
            {
              'document': _documentRow(
                'doc_clean',
                'စပါးဂုတ်ကျိုးရောဂါ',
                'စပါး',
                runId: 'run-clean',
              ),
              'chunk': _chunkRow(
                'chunk_clean',
                'doc_clean',
                0,
                cleanText,
                runId: 'run-clean',
              ),
              'score': 0.91,
              'snippet': cleanText,
              'matchedTerms': ['စပါးဂုတ်ကျိုးရောဂါ'],
            },
            {
              'document': _documentRow(
                'doc_corrupt_snippet',
                'စပါးဂုတ်ကျိုးရောဂါ',
                'စပါး',
              ),
              'chunk': _chunkRow(
                'chunk_ok_text',
                'doc_corrupt_snippet',
                0,
                cleanText,
              ),
              'score': 0.97,
              'snippet': corruptText,
            },
            {
              'document': _documentRow(
                'doc_corrupt_chunk',
                'စပါးဂုတ်ကျိုးရောဂါ',
                'စပါး',
              ),
              'chunk': _chunkRow(
                'chunk_bad',
                'doc_corrupt_chunk',
                0,
                corruptText,
              ),
              'score': 0.95,
              'snippet': cleanText,
            },
          ],
        });
      });
      final repo = KnowledgeRepository(
        api: AgrilinkPublicApi(transport),
        prefs: prefs,
      );

      final result = await repo.search(query: 'စပါးဂုတ်ကျိုးရောဂါ');
      expect(result.fromCache, isFalse);
      expect(result.version, 12);
      expect(result.hits, hasLength(1));
      expect(result.hits.single.document.id, 'doc_clean');
      expect(result.hits.single.chunk.id, 'chunk_clean');

      final cachedDocs = repo.cachedDocuments();
      expect(cachedDocs, hasLength(1));
      expect(cachedDocs.single.document.id, 'doc_clean');
      expect(cachedDocs.single.chunks.map((chunk) => chunk.id), [
        'chunk_clean',
      ]);
    },
  );
}
