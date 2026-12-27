import 'dart:io';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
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
    rawResponse: '',
    createdAt: at,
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
  }) async {
    final source = File('${sourceDir.path}/$imageName');
    await source.writeAsBytes(const [1, 2, 3, 4]);
    return history.save(userId, _detection(at, disease: disease), source);
  }

  test(
    'uploads pending scans once with deterministic ids and marks synced',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final meta = await saveScan(
        history,
        'farmer-1',
        DateTime.utc(2026, 12, 24, 10),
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

      expect(await history.pendingCount('farmer-1'), 0);
      final record = (await history.read('farmer-1')).single;
      expect(record.metadata?.synced, isTrue);
      expect(record.metadata?.remoteId, expectedId);

      // A retry after success is a no-op and never uploads a duplicate.
      expect(await service.syncPending('farmer-1'), 0);
      expect(fake.createCalls, hasLength(1));
    },
  );

  test(
    'treats an existing 409 row as synced and clears the pending scan',
    () async {
      final fake = FakeTablesDB();
      final history = ScanHistory(root: root);
      final meta = await saveScan(
        history,
        'farmer-2',
        DateTime.utc(2026, 12, 24, 11),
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
      expect(await history.pendingCount('farmer-2'), 0);
      final record = (await history.read('farmer-2')).single;
      expect(record.metadata?.synced, isTrue);
      expect(record.metadata?.remoteId, rowId);
      expect(await service.syncPending('farmer-2'), 0);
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
