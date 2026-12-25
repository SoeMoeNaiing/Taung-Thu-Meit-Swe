import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/sync/appwrite_observation_sync_service.dart';

import '../helpers/fake_tables_db.dart';

Observation _observation({
  int id = 7,
  String userId = 'farmer-1',
  String? remoteId,
}) {
  final created = DateTime.utc(2026, 12, 25, 8, 30);
  return Observation(
    id: id,
    remoteId: remoteId,
    userId: userId,
    title: 'Monsoon paddy check',
    body: 'Water level steady in plot 2',
    cropType: 'paddy',
    lat: 18.942134,
    lng: 96.4378,
    createdAt: created,
    updatedAt: created,
    synced: false,
  );
}

void main() {
  late FakeTablesDB fake;

  setUp(() {
    fake = FakeTablesDB();
    fake.uniqueIndexes['farmer_observations'] = [
      ['userId', 'localKey'],
    ];
  });

  test(
    'pushes device-prefixed localKey without legacy localId or permissions',
    () async {
      final service = AppwriteObservationSyncService(
        tablesDb: fake,
        deviceId: 'dev-phone-a',
      );
      final observation = _observation();

      final remoteId = await service.pushObservation(observation);
      expect(remoteId, hasLength(32));

      final call = fake.createCalls.single;
      expect(call.tableId, 'farmer_observations');
      expect(call.permissions, isNull);
      expect(call.rowId, remoteId);
      expect(call.data['userId'], 'farmer-1');
      expect(call.data['localKey'], 'dev-phone-a:7');
      expect(call.data.containsKey('localId'), isFalse);
      expect(call.data['title'], 'Monsoon paddy check');
      expect(call.data['body'], 'Water level steady in plot 2');
      expect(call.data['cropType'], 'paddy');
      expect(call.data['lat'], 18.942134);
      expect(call.data['lng'], 96.4378);
      expect(call.data['createdAt'], '2026-12-25T08:30:00.000Z');
      expect(call.data['updatedAt'], '2026-12-25T08:30:00.000Z');
      expect(DateTime.tryParse(call.data['syncedAt'] as String), isNotNull);

      // Deterministic row id based on user + localKey.
      final expectedId = sha256
          .convert(utf8.encode('farmer-1|dev-phone-a:7'))
          .toString()
          .substring(0, 32);
      expect(remoteId, expectedId);
    },
  );

  test(
    'falls back to the device prefix when no device id is supplied',
    () async {
      final service = AppwriteObservationSyncService(tablesDb: fake);
      await service.pushObservation(_observation());
      expect(fake.createCalls.single.data['localKey'], 'device:7');
    },
  );

  test('recovers the existing row id on a 409 conflict', () async {
    final service = AppwriteObservationSyncService(
      tablesDb: fake,
      deviceId: 'dev-phone-a',
    );
    final observation = _observation();
    final expectedId = await service.pushObservation(observation);

    // A second device with the same local observation id has a distinct key.
    final second = await AppwriteObservationSyncService(
      tablesDb: fake,
      deviceId: 'dev-phone-b',
    ).pushObservation(observation);
    expect(second, isNot(expectedId));

    // Retrying the same device hits 409 and resolves the original row.
    final retried = await service.pushObservation(observation);
    expect(retried, expectedId);
    expect(fake.rowsOf('farmer_observations'), hasLength(2));
  });

  test('rethrows 409 when no matching row can be found', () async {
    final service = AppwriteObservationSyncService(
      tablesDb: fake,
      deviceId: 'dev-phone-a',
    );
    fake.onCreateRow = (_, _, _) =>
        AppwriteException('Conflict', 409, 'row_already_exists');

    await expectLater(
      service.pushObservation(_observation()),
      throwsA(isA<AppwriteException>().having((e) => e.code, 'code', 409)),
    );
  });

  test('refuses to push guest observations', () async {
    final service = AppwriteObservationSyncService(tablesDb: fake);
    await expectLater(
      service.pushObservation(_observation(userId: 'local-guest')),
      throwsStateError,
    );
    expect(fake.createCalls, isEmpty);
  });
}
