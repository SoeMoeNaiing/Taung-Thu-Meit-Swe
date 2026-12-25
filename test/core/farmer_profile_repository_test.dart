import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile_repository.dart';

import '../helpers/fake_tables_db.dart';

const _profile = FarmerProfileData(
  userId: 'farmer-1',
  recoveryCode: 'ABC234',
  phone: '+959123456789',
  localeCode: 'en',
  locationSource: 'manual',
  regionId: 'bago',
  townId: 'taungoo',
);

void main() {
  late FakeTablesDB fake;
  late FarmerProfileRepository repo;

  setUp(() {
    fake = FakeTablesDB();
    fake.uniqueIndexes['farmer_profiles'] = [
      ['recovery_code'],
    ];
    repo = FarmerProfileRepository(tablesDb: fake);
  });

  test('findByOwner and findByCode return matching rows or null', () async {
    expect(await repo.findByOwner('farmer-1'), isNull);
    expect(await repo.findByCode('ABC234'), isNull);

    fake.seedRow('farmer_profiles', 'profile-1', {
      'owner_user_id': 'farmer-1',
      'recovery_code': 'ABC234',
      'owner_token_hash': ownerTokenHash('farmer-1', 'ABC234'),
    });

    final byOwner = await repo.findByOwner('farmer-1');
    expect(byOwner?.$id, 'profile-1');
    expect(byOwner?.data['recovery_code'], 'ABC234');

    final byCode = await repo.findByCode('ABC234');
    expect(byCode?.$id, 'profile-1');

    final ownerQuery = fake.listCalls.first.parsedQueries;
    expect(
      ownerQuery.any(
        (q) =>
            q['method'] == 'equal' &&
            q['attribute'] == 'owner_user_id' &&
            (q['values'] as List).first == 'farmer-1',
      ),
      isTrue,
    );
  });

  test(
    'ensureProfile creates a minimal profile without clearing fields',
    () async {
      final id = await repo.ensureProfile(
        userId: 'farmer-1',
        recoveryCode: 'ABC234',
      );
      expect(id, isNotEmpty);
      expect(fake.createCalls, hasLength(1));
      final call = fake.createCalls.single;
      expect(call.tableId, 'farmer_profiles');
      expect(call.permissions, isNull);
      expect(call.data, {
        'owner_user_id': 'farmer-1',
        'recovery_code': 'ABC234',
        'owner_token_hash': ownerTokenHash('farmer-1', 'ABC234'),
        'updated_at': isA<String>(),
      });
      expect(fake.rowsOf('farmer_profiles').single['recovery_code'], 'ABC234');
    },
  );

  test('ensureProfile reuses an existing row', () async {
    fake.seedRow('farmer_profiles', 'existing', {
      'owner_user_id': 'farmer-1',
      'recovery_code': 'ABC234',
      'owner_token_hash': ownerTokenHash('farmer-1', 'ABC234'),
      'farmer_phone': '+959111222333',
    });

    final id = await repo.ensureProfile(
      userId: 'farmer-1',
      recoveryCode: 'ZZZ999',
    );
    expect(id, 'existing');
    expect(fake.createCalls, isEmpty);
    expect(
      fake.rowsOf('farmer_profiles').single['farmer_phone'],
      '+959111222333',
    );
  });

  test(
    'ensureProfile recovers from a create 409 by re-querying owner',
    () async {
      fake.onCreateRow = (tableId, rowId, data) {
        if (tableId != 'farmer_profiles') return null;
        fake.seedRow('farmer_profiles', 'raced-profile', {
          'owner_user_id': 'farmer-1',
          'recovery_code': 'ABC234',
          'owner_token_hash': ownerTokenHash('farmer-1', 'ABC234'),
        });
        return AppwriteException('Conflict', 409, 'row_already_exists');
      };

      final id = await repo.ensureProfile(
        userId: 'farmer-1',
        recoveryCode: 'ABC234',
      );
      expect(id, 'raced-profile');
      expect(fake.rowsOf('farmer_profiles'), hasLength(1));
    },
  );

  test('upsertProfile creates when absent and updates when present', () async {
    final created = await repo.upsertProfile(_profile);
    expect(created.$id, isNotEmpty);
    expect(fake.createCalls, hasLength(1));
    expect(fake.createCalls.single.permissions, isNull);
    expect(
      fake.rowsOf('farmer_profiles').single['farmer_phone'],
      '+959123456789',
    );

    final updated = await repo.upsertProfile(
      _profile.copyWith(phone: '+959999888777'),
    );
    expect(updated.$id, created.$id);
    expect(fake.createCalls, hasLength(1));
    expect(fake.updateCalls, hasLength(1));
    expect(fake.updateCalls.single.rowId, created.$id);
    expect(fake.updateCalls.single.data['farmer_phone'], '+959999888777');
    expect(
      fake.updateCalls.single.data['owner_token_hash'],
      ownerTokenHash('farmer-1', 'ABC234'),
    );
  });

  test(
    'upsertProfile recovers from a create 409 by updating the raced row',
    () async {
      fake.onCreateRow = (tableId, rowId, data) {
        if (tableId != 'farmer_profiles') return null;
        fake.seedRow('farmer_profiles', 'raced-profile', {
          'owner_user_id': 'farmer-1',
          'recovery_code': 'ABC234',
          'owner_token_hash': ownerTokenHash('farmer-1', 'ABC234'),
          'farmer_phone': '',
        });
        return AppwriteException('Conflict', 409, 'row_already_exists');
      };

      final row = await repo.upsertProfile(_profile);
      expect(row.$id, 'raced-profile');
      expect(fake.updateCalls, hasLength(1));
      expect(fake.updateCalls.single.rowId, 'raced-profile');
      expect(
        fake.rowsOf('farmer_profiles').single['farmer_phone'],
        '+959123456789',
      );
    },
  );
}
