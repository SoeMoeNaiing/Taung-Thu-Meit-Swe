import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/database/observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile_repository.dart';
import 'package:taung_thu_meit_swe/core/services/sync/appwrite_observation_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/farmer_cloud_sync_service.dart';

import '../helpers/fake_tables_db.dart';

void main() {
  late FakeTablesDB fake;
  late AppDatabase db;
  late DriftObservationRepository repo;
  late FarmerProfileRepository profiles;
  late List<FarmerProfileData> applied;

  setUp(() {
    fake = FakeTablesDB();
    fake.uniqueIndexes['farmer_profiles'] = [
      ['recovery_code'],
    ];
    fake.uniqueIndexes['farmer_observations'] = [
      ['userId', 'localKey'],
    ];
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftObservationRepository(db);
    profiles = FarmerProfileRepository(tablesDb: fake);
    applied = [];
  });

  tearDown(() async {
    await db.close();
  });

  FarmerCloudSyncService service({required FarmerProfileData profile}) {
    return FarmerCloudSyncService(
      tablesDb: fake,
      profileRepository: profiles,
      observationRepository: repo,
      observationSyncService: AppwriteObservationSyncService(
        tablesDb: fake,
        deviceId: 'dev-phone-a',
      ),
      readLocalProfile: (userId) async => profile,
      applyRestoredProfile: (restored) async => applied.add(restored),
    );
  }

  test(
    'syncNow upserts profile, pushes pending notes and pulls cloud notes',
    () async {
      await repo.createObservation(
        const NewObservationInput(
          userId: 'farmer-1',
          title: 'Local note A',
          body: 'First local note',
          cropType: 'paddy',
          lat: 18.9,
          lng: 96.4,
        ),
      );
      await repo.createObservation(
        const NewObservationInput(
          userId: 'farmer-1',
          title: 'Local note B',
          body: 'Second local note',
          cropType: 'maize',
        ),
      );
      fake.seedRow('farmer_observations', 'cloud-row-1', {
        'userId': 'farmer-1',
        'localKey': 'dev-phone-b:1',
        'title': 'Cloud note',
        'body': 'From the other phone',
        'cropType': 'beans',
        'createdAt': '2026-12-24T10:00:00.000Z',
        'updatedAt': '2026-12-24T10:00:00.000Z',
      });

      const localProfile = FarmerProfileData(
        userId: 'farmer-1',
        recoveryCode: 'ABC234',
        phone: '+959123456789',
        localeCode: 'my',
        locationSource: 'gps',
        regionId: 'bago',
        townId: 'taungoo',
        latitude: 18.942134,
        longitude: 96.4378,
        placeEn: 'Taungoo • Bago',
        placeMy: 'တောင်ငူ • ပဲခူး',
      );
      final sync = service(profile: localProfile);

      final pushed = await sync.syncNow('farmer-1');
      expect(pushed, 2);

      // Profile row was created with the full payload.
      final profileRows = fake.rowsOf('farmer_profiles');
      expect(profileRows, hasLength(1));
      expect(profileRows.single['owner_user_id'], 'farmer-1');
      expect(profileRows.single['recovery_code'], 'ABC234');
      expect(profileRows.single['farmer_phone'], '+959123456789');
      expect(profileRows.single['location_source'], 'gps');
      expect(profileRows.single['latitude'], 18.942134);

      // Pushed notes now exist in the cloud plus the pre-existing cloud note.
      expect(fake.rowsOf('farmer_observations'), hasLength(3));

      // Pulled cloud note is stored locally and deduped on the next sync.
      var localNotes = await repo.getObservationsForUser('farmer-1');
      expect(localNotes, hasLength(3));
      expect(localNotes.where((n) => n.title == 'Cloud note'), hasLength(1));
      expect(localNotes.every((n) => n.synced && n.remoteId != null), isTrue);

      final secondPush = await sync.syncNow('farmer-1');
      expect(secondPush, 0);
      localNotes = await repo.getObservationsForUser('farmer-1');
      expect(localNotes, hasLength(3));
      expect(fake.updateCalls, hasLength(1));
      expect(fake.updateCalls.single.rowId, isNotEmpty);
    },
  );

  test('restoreFromCloud applies profile, pulls notes and falls back to latest order phone', () async {
    fake.seedRow('farmer_profiles', 'profile-2', {
      'owner_user_id': 'farmer-2',
      'recovery_code': 'XYZ789',
      'owner_token_hash': ownerTokenHash('farmer-2', 'XYZ789'),
      'farmer_phone': '',
      'locale_code': 'en',
      'location_source': 'manual',
      'region_id': 'bago',
      'town_id': 'taungoo',
      'place_en': '',
      'place_my': '',
    });
    fake.seedRow('shop_orders', 'order-old', {
      'owner_user_id': 'farmer-2',
      'farmer_phone': '+959111111111',
      'created_at': '2026-12-20T08:00:00.000Z',
    });
    fake.seedRow('shop_orders', 'order-new', {
      'owner_user_id': 'farmer-2',
      'farmer_phone': '+959777888999',
      'created_at': '2026-12-24T08:00:00.000Z',
    });
    fake.seedRow('farmer_observations', 'remote-note-2', {
      'userId': 'farmer-2',
      'localKey': 'dev-phone-b:4',
      'title': 'Restored note',
      'body': 'Note carried across phones',
      'cropType': 'paddy',
      'createdAt': '2026-12-23T09:00:00.000Z',
      'updatedAt': '2026-12-23T09:00:00.000Z',
    });

    final sync = service(
      profile: const FarmerProfileData(
        userId: 'farmer-2',
        recoveryCode: 'XYZ789',
      ),
    );

    final found = await sync.restoreFromCloud('farmer-2');
    expect(found, isTrue);
    expect(applied, hasLength(1));
    final restored = applied.single;
    expect(restored.userId, 'farmer-2');
    expect(restored.recoveryCode, 'XYZ789');
    expect(restored.phone, '+959777888999');
    expect(restored.localeCode, 'en');
    expect(restored.isManualLocation, isTrue);
    expect(restored.regionId, 'bago');
    expect(restored.townId, 'taungoo');

    final notes = await repo.getObservationsForUser('farmer-2');
    expect(notes, hasLength(1));
    expect(notes.single.title, 'Restored note');
    expect(notes.single.remoteId, 'remote-note-2');
    expect(notes.single.synced, isTrue);

    final orderQuery = fake.listCalls
        .where((call) => call.tableId == 'shop_orders')
        .single;
    expect(
      orderQuery.parsedQueries.any(
        (q) => q['method'] == 'orderDesc' && q['attribute'] == 'created_at',
      ),
      isTrue,
    );
  });

  test('restoreFromCloud keeps profile phone when present', () async {
    fake.seedRow('farmer_profiles', 'profile-3', {
      'owner_user_id': 'farmer-3',
      'recovery_code': 'PQR234',
      'owner_token_hash': ownerTokenHash('farmer-3', 'PQR234'),
      'farmer_phone': '+959222333444',
      'location_source': '',
    });
    fake.seedRow('shop_orders', 'order-3', {
      'owner_user_id': 'farmer-3',
      'farmer_phone': '+959999999999',
      'created_at': '2026-12-24T08:00:00.000Z',
    });

    final sync = service(
      profile: const FarmerProfileData(
        userId: 'farmer-3',
        recoveryCode: 'PQR234',
      ),
    );

    expect(await sync.restoreFromCloud('farmer-3'), isTrue);
    expect(applied.single.phone, '+959222333444');
    expect(
      fake.listCalls.where((call) => call.tableId == 'shop_orders'),
      isEmpty,
    );
  });

  test(
    'restoreFromCloud still pulls notes when profile row is missing',
    () async {
      fake.seedRow('farmer_observations', 'remote-note-4', {
        'userId': 'farmer-4',
        'localKey': 'dev-phone-b:9',
        'title': 'Orphaned note',
        'body': 'Profile row missing',
        'cropType': 'paddy',
        'createdAt': '2026-12-23T09:00:00.000Z',
        'updatedAt': '2026-12-23T09:00:00.000Z',
      });

      final sync = service(
        profile: const FarmerProfileData(
          userId: 'farmer-4',
          recoveryCode: 'MNO234',
        ),
      );

      expect(await sync.restoreFromCloud('farmer-4'), isFalse);
      expect(applied, isEmpty);
      final notes = await repo.getObservationsForUser('farmer-4');
      expect(notes, hasLength(1));
      expect(notes.single.title, 'Orphaned note');
    },
  );
}
