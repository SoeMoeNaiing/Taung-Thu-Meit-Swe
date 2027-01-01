import 'dart:convert';
import 'dart:io';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_detections_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_search.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_record_details.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_hooks.dart';

import '../helpers/fake_tables_db.dart';

DiseaseDetection _detection(DateTime at, {String disease = 'Rice blast'}) {
  return DiseaseDetection(
    plant: 'Paddy',
    isHealthy: false,
    disease: disease,
    confidence: 0.91,
    symptoms: const ['Brown spots'],
    treatment: 'Apply fungicide',
    prevention: 'Avoid excess nitrogen',
    medications: const [],
    model: 'test-model',
    rawResponse: '{"disease":"$disease"}',
    createdAt: at,
  );
}

ScanRecordDetails _details({String productName = 'Fungicide Plus'}) {
  const hit = KnowledgeSearchHit(
    document: KnowledgeDocumentInfo(
      id: 'doc-1',
      title: 'Rice blast guide',
      category: 'disease',
      cropType: 'Paddy',
      language: 'en',
      source: 'Department of Agriculture',
      author: 'Extension team',
      version: 1,
    ),
    chunk: KnowledgeChunk(
      id: 'chunk-1',
      documentId: 'doc-1',
      position: 0,
      text: 'Apply mancozeb fungicide when rice blast symptoms appear.',
      embedding: [],
    ),
    score: 0.9,
    snippet: 'Apply mancozeb fungicide when rice blast symptoms appear.',
    matchedTerms: ['rice', 'blast'],
  );
  return ScanRecordDetails(
    knowledge: const KnowledgeSearchResult(
      query: 'Rice blast',
      hits: [hit],
      version: 3,
      fromCache: true,
    ),
    guidance: const [
      RagMedicationGuidance(
        ingredient: 'Mancozeb',
        detail: 'Apply mancozeb fungicide when symptoms appear.',
        sourceTitle: 'Rice blast guide',
        source: 'Department of Agriculture',
        documentId: 'doc-1',
        chunkId: 'chunk-1',
        score: 0.9,
      ),
    ],
    suggestions: [
      SuggestedProduct(
        product: Product(
          id: 'product-1',
          name: productName,
          category: 'Fungicide',
          price: 12000,
          stock: 4,
          unit: 'bottle',
          shopId: 'shop-1',
          available: true,
        ),
        shop: Shop(
          id: 'shop-1',
          name: 'Taungoo Agro',
          township: 'Taungoo',
          lat: 18.94,
          lng: 96.43,
          status: 'verified',
        ),
        matched: true,
      ),
    ],
  );
}

void main() {
  late Directory root;
  late Directory sourceDir;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('scan_sync_root_');
    sourceDir = await Directory.systemTemp.createTemp('scan_sync_source_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
    if (await sourceDir.exists()) await sourceDir.delete(recursive: true);
  });

  Future<ScanSyncMetadata> saveScan(
    ScanHistory history,
    String userId,
    DateTime at, {
    String disease = 'Rice blast',
    String imageName = 'leaf.jpg',
    ScanRecordDetails? details,
  }) async {
    final source = File('${sourceDir.path}/$imageName');
    await source.writeAsBytes(const [1, 2, 3, 4]);
    return history.save(
      userId,
      _detection(at, disease: disease),
      source,
      details,
    );
  }

  test(
    'uploads pending scans once with deterministic ids and full record details',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final meta = await saveScan(
        history,
        'farmer-1',
        DateTime.utc(2026, 12, 24, 10),
        details: _details(),
      );
      expect(await history.pendingCount('farmer-1'), 1);
      final service = ScanSyncService(tablesDb: fake, history: history);

      expect(await service.syncPending('farmer-1'), 1);

      final expectedId = deterministicRowId(
        'disease_detection',
        'farmer-1:${meta.localKey}',
      );
      expect(fake.createCalls, hasLength(1));
      final call = fake.createCalls.single;
      expect(call.tableId, 'disease_detections');
      expect(call.rowId, expectedId);
      expect(call.permissions, isNull);
      expect(call.data['userId'], 'farmer-1');
      expect(call.data['imageName'], 'leaf.jpg');
      expect(call.data['disease'], 'Rice blast');
      expect(call.data['confidence'], 0.91);
      expect(call.data['rawResponse'], '{"disease":"Rice blast"}');
      final encoded = call.data['recordDetails'];
      expect(encoded, isA<String>());
      final decoded = jsonDecode(encoded as String) as Map<String, dynamic>;
      expect((decoded['knowledge'] as Map)['query'], 'Rice blast');
      final savedHit =
          ((decoded['knowledge'] as Map)['hits'] as List).single as Map;
      expect((savedHit['chunk'] as Map)[r'$id'], 'chunk-1');
      expect((savedHit['document'] as Map)['title'], 'Rice blast guide');
      expect((decoded['guidance'] as List).single['ingredient'], 'Mancozeb');
      final product = (decoded['suggestions'] as List).single as Map;
      expect((product['product'] as Map)['name'], 'Fungicide Plus');
      expect((product['shop'] as Map)['name'], 'Taungoo Agro');

      expect(await history.pendingCount('farmer-1'), 0);
      final record = (await history.read('farmer-1')).single;
      expect(record.metadata?.synced, isTrue);
      expect(record.metadata?.remoteId, expectedId);

      // A retry after success is a no-op and never uploads a duplicate.
      expect(await service.syncPending('farmer-1'), 0);
      expect(fake.createCalls, hasLength(1));
    },
  );

  test('legacy local scans upload without a recordDetails field', () async {
    final fake = FakeTablesDB();
    final history = ScanHistory(root: root);
    await saveScan(history, 'farmer-legacy', DateTime.utc(2026, 12, 24, 10));
    final service = ScanSyncService(tablesDb: fake, history: history);

    expect(await service.syncPending('farmer-legacy'), 1);
    expect(fake.createCalls.single.data.containsKey('recordDetails'), isFalse);
  });

  test(
    'treats an existing 409 row as synced and updates legacy cloud rows',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final meta = await saveScan(
        history,
        'farmer-2',
        DateTime.utc(2026, 12, 24, 11),
        details: _details(),
      );
      final rowId = deterministicRowId(
        'disease_detection',
        'farmer-2:${meta.localKey}',
      );
      fake.seedRow('disease_detections', rowId, {
        'userId': 'farmer-2',
        'disease': 'Rice blast',
      });

      final service = ScanSyncService(tablesDb: fake, history: history);
      expect(await service.syncPending('farmer-2'), 1);

      expect(fake.createCalls, hasLength(1));
      expect(fake.createCalls.single.rowId, rowId);
      expect(fake.updateCalls, hasLength(1));
      expect(fake.updateCalls.single.rowId, rowId);
      final row = fake.rowsOf('disease_detections').single;
      expect(row['userId'], 'farmer-2');
      expect(row['recordDetails'], isA<String>());
      expect(await history.pendingCount('farmer-2'), 0);
      final record = (await history.read('farmer-2')).single;
      expect(record.metadata?.synced, isTrue);
      expect(record.metadata?.remoteId, rowId);
      expect(await service.syncPending('farmer-2'), 0);
    },
  );

  test(
    'refreshed details mark a synced scan pending and update its cloud row',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final at = DateTime.utc(2026, 12, 24, 13);
      final meta = await saveScan(
        history,
        'farmer-update',
        at,
        details: _details(),
      );
      final rowId = deterministicRowId(
        'disease_detection',
        'farmer-update:${meta.localKey}',
      );
      final service = ScanSyncService(tablesDb: fake, history: history);
      expect(await service.syncPending('farmer-update'), 1);
      expect((await history.read('farmer-update')).single.isPending, isFalse);

      final updated = _details(productName: 'Garden Lime');
      expect(await history.updateDetails('farmer-update', at, updated), isTrue);
      final local = (await history.read('farmer-update')).single;
      expect(local.isPending, isTrue);
      expect(local.metadata?.remoteId, rowId);
      expect(local.details?.suggestions?.single.product.name, 'Garden Lime');

      expect(await service.syncPending('farmer-update'), 1);
      expect(fake.createCalls, hasLength(2));
      expect(fake.updateCalls, hasLength(1));
      expect(fake.updateCalls.single.rowId, rowId);
      final decoded = jsonDecode(
        fake.rowsOf('disease_detections').single['recordDetails'] as String,
      ) as Map<String, dynamic>;
      final suggestion = (decoded['suggestions'] as List).single as Map;
      expect((suggestion['product'] as Map)['name'], 'Garden Lime');
      final synced = (await history.read('farmer-update')).single;
      expect(synced.isPending, isFalse);
      expect(synced.details?.suggestions?.single.product.name, 'Garden Lime');
    },
  );

  test(
    'listForUser parses full details and falls back for legacy rows',
    () async {
      final fake = FakeTablesDB();
      fake.seedRow('disease_detections', 'legacy-row', {
        'userId': 'farmer-4',
        'disease': 'Old scan',
        'isHealthy': false,
        'confidence': 0.5,
        'createdAt': '2026-12-24T10:00:00.000Z',
      });
      fake.seedRow('disease_detections', 'malformed-row', {
        'userId': 'farmer-4',
        'disease': 'Broken details scan',
        'isHealthy': false,
        'confidence': 0.6,
        'createdAt': '2026-12-24T11:00:00.000Z',
        'recordDetails': '{not valid json',
      });
      fake.seedRow('disease_detections', 'full-row', {
        'userId': 'farmer-4',
        'disease': 'Rice blast',
        'isHealthy': false,
        'confidence': 0.91,
        'createdAt': '2026-12-24T12:00:00.000Z',
        'recordDetails': jsonEncode(_details().toJson()),
      });
      final repository = DiseaseDetectionsRepository(fake);

      final rows = await repository.listForUser('farmer-4');
      expect(rows, hasLength(3));
      final legacy = rows.firstWhere((r) => r.result.disease == 'Old scan');
      expect(legacy.details, isNull);
      final malformed = rows.firstWhere(
        (r) => r.result.disease == 'Broken details scan',
      );
      expect(malformed.details, isNull);
      final full = rows.firstWhere((r) => r.result.disease == 'Rice blast');
      expect(full.details, isNotNull);
      expect(full.details?.knowledge?.query, 'Rice blast');
      expect(full.details?.knowledge?.fromCache, isTrue);
      expect(full.details?.guidance.single.ingredient, 'Mancozeb');
      expect(full.details?.suggestions?.single.product.name, 'Fungicide Plus');
      expect(full.details?.suggestions?.single.shop?.name, 'Taungoo Agro');
    },
  );

  test(
    'keeps pending scans after a network failure and resumes idempotently',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final meta = await saveScan(
        history,
        'farmer-3',
        DateTime.utc(2026, 12, 24, 12),
      );
      var offline = true;
      fake.onCreateRow = (table, rowId, data) {
        if (offline) throw AppwriteException('Offline', null, 'network_error');
        return null;
      };
      final service = ScanSyncService(tablesDb: fake, history: history);

      await expectLater(
        service.syncPending('farmer-3'),
        throwsA(isA<AppwriteException>()),
      );
      expect(await history.pendingCount('farmer-3'), 1);
      final pending = (await history.read('farmer-3')).single;
      expect(pending.isPending, isTrue);
      expect(pending.metadata?.synced, isFalse);

      offline = false;
      expect(await service.syncPending('farmer-3'), 1);
      expect(fake.createCalls, hasLength(2));
      expect(fake.createCalls[0].rowId, fake.createCalls[1].rowId);
      expect(
        fake.createCalls[0].rowId,
        deterministicRowId('disease_detection', 'farmer-3:${meta.localKey}'),
      );
      expect(await history.pendingCount('farmer-3'), 0);
      expect((await history.read('farmer-3')).single.metadata?.synced, isTrue);
    },
  );
}
