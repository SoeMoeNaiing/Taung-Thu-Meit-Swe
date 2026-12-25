import 'dart:math';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/appwrite_recovery_code_service.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile_repository.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_service.dart';

import '../helpers/fake_tables_db.dart';

class _MemoryStore {
  final values = <String, String>{};

  Future<String?> read(String key) async => values[key];

  Future<bool> write(String key, String value) async {
    values[key] = value;
    return true;
  }

  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }
}

class _SequenceRandom implements Random {
  _SequenceRandom(this.indices);

  final List<int> indices;
  int _cursor = 0;

  @override
  int nextInt(int max) {
    final value = indices[_cursor % indices.length];
    _cursor++;
    return value % max;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

LocalRecoveryCodeService _local(
  _MemoryStore store, {
  List<int> indices = const [0, 0, 0, 0, 0, 0],
}) {
  return LocalRecoveryCodeService(
    readString: store.read,
    writeString: store.write,
    removeString: store.remove,
    random: _SequenceRandom(indices),
  );
}

void main() {
  late FakeTablesDB fake;
  late FarmerProfileRepository repo;
  late _MemoryStore store;

  setUp(() {
    fake = FakeTablesDB();
    fake.uniqueIndexes['farmer_profiles'] = [
      ['recovery_code'],
    ];
    repo = FarmerProfileRepository(tablesDb: fake);
    store = _MemoryStore();
  });

  AppwriteRecoveryCodeService service(LocalRecoveryCodeService local) {
    return AppwriteRecoveryCodeService(
      profiles: repo,
      local: local,
      timeout: const Duration(milliseconds: 100),
    );
  }

  test('creates and registers a new 6-char code in Appwrite', () async {
    final local = _local(store);
    final codes = service(local);

    final code = await codes.getOrCreateRecoveryCode('farmer-1');
    expect(code, 'AAAAAA');
    expect(store.values['recovery_code_for_user_farmer-1'], 'AAAAAA');
    expect(store.values['recovery_user_for_code_AAAAAA'], 'farmer-1');
    expect(fake.createCalls, hasLength(1));
    final call = fake.createCalls.single;
    expect(call.tableId, 'farmer_profiles');
    expect(call.permissions, isNull);
    expect(call.data['owner_user_id'], 'farmer-1');
    expect(call.data['recovery_code'], 'AAAAAA');
    expect(call.data['owner_token_hash'], ownerTokenHash('farmer-1', 'AAAAAA'));

    // Second call reuses the same row/code without creating another row.
    final again = await codes.getOrCreateRecoveryCode('farmer-1');
    expect(again, 'AAAAAA');
    expect(fake.createCalls, hasLength(1));
  });

  test(
    'retries a fresh code when another farmer owns the local code',
    () async {
      fake.seedRow('farmer_profiles', 'other-profile', {
        'owner_user_id': 'other-farmer',
        'recovery_code': 'AAAAAA',
        'owner_token_hash': ownerTokenHash('other-farmer', 'AAAAAA'),
      });

      final local = _local(
        store,
        indices: const [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1],
      );
      final codes = service(local);

      final code = await codes.getOrCreateRecoveryCode('farmer-1');
      expect(code, 'BBBBBB');
      expect(store.values['recovery_code_for_user_farmer-1'], 'BBBBBB');
      expect(store.values['recovery_user_for_code_BBBBBB'], 'farmer-1');
      // The stale reverse mapping for the colliding code was removed.
      expect(
        store.values.containsKey('recovery_user_for_code_AAAAAA'),
        isFalse,
      );

      final created = fake
          .rowsOf('farmer_profiles')
          .where((row) => row['owner_user_id'] == 'farmer-1')
          .toList();
      expect(created, hasLength(1));
      expect(created.single['recovery_code'], 'BBBBBB');
    },
  );

  test('retries after an ensureProfile 409 race', () async {
    var attempts = 0;
    fake.onCreateRow = (tableId, rowId, data) {
      if (tableId != 'farmer_profiles') return null;
      attempts++;
      if (attempts == 1) {
        fake.seedRow('farmer_profiles', 'racing-profile', {
          'owner_user_id': 'someone-else',
          'recovery_code': data['recovery_code'] as String,
          'owner_token_hash': 'x' * 64,
        });
        return AppwriteException('Conflict', 409, 'row_unique_index_conflict');
      }
      return null;
    };

    final local = _local(
      store,
      indices: const [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1],
    );
    final codes = service(local);

    final code = await codes.getOrCreateRecoveryCode('farmer-1');
    expect(code, 'BBBBBB');
    expect(attempts, 2);
    expect(store.values['recovery_code_for_user_farmer-1'], 'BBBBBB');
    expect(store.values.containsKey('recovery_user_for_code_AAAAAA'), isFalse);
  });

  test('uses the remote code when the profile already exists', () async {
    fake.seedRow('farmer_profiles', 'remote-profile', {
      'owner_user_id': 'farmer-1',
      'recovery_code': 'CCCCCC',
      'owner_token_hash': ownerTokenHash('farmer-1', 'CCCCCC'),
    });
    final local = _local(store);
    await local.saveCodeForUser('farmer-1', 'AAAAAA');

    final code = await service(local).getOrCreateRecoveryCode('farmer-1');
    expect(code, 'CCCCCC');
    expect(store.values['recovery_code_for_user_farmer-1'], 'CCCCCC');
    expect(store.values['recovery_user_for_code_CCCCCC'], 'farmer-1');
    expect(store.values.containsKey('recovery_user_for_code_AAAAAA'), isFalse);
    expect(fake.createCalls, isEmpty);
  });

  test('restores userId from cloud and caches the mapping locally', () async {
    fake.seedRow('farmer_profiles', 'remote-profile', {
      'owner_user_id': 'farmer-2',
      'recovery_code': 'DDDDDD',
      'owner_token_hash': ownerTokenHash('farmer-2', 'DDDDDD'),
    });

    final codes = service(_local(store));
    expect(await codes.restoreUserIdFromCode(' dddddd '), 'farmer-2');
    expect(store.values['recovery_user_for_code_DDDDDD'], 'farmer-2');
    expect(store.values['recovery_code_for_user_farmer-2'], 'DDDDDD');
  });

  test('offline restore and code display fall back to local cache', () async {
    fake.seedRow('farmer_profiles', 'remote-profile', {
      'owner_user_id': 'farmer-2',
      'recovery_code': 'DDDDDD',
      'owner_token_hash': ownerTokenHash('farmer-2', 'DDDDDD'),
    });
    final local = _local(store);
    final online = service(local);
    expect(await online.restoreUserIdFromCode('DDDDDD'), 'farmer-2');

    // Simulate offline: every list request fails.
    fake.onListRows = (_, _) =>
        AppwriteException('Network unavailable', 503, 'general_unknown');

    final offline = service(local);
    expect(await offline.restoreUserIdFromCode('DDDDDD'), 'farmer-2');
    expect(await offline.getOrCreateRecoveryCode('farmer-2'), 'DDDDDD');

    // A brand-new farmer still gets a usable local code offline.
    final fresh = await offline.getOrCreateRecoveryCode('farmer-new');
    expect(fresh, hasLength(6));
    expect(store.values['recovery_code_for_user_farmer-new'], fresh);
  });

  test('returns null for invalid or unknown codes', () async {
    final codes = service(_local(store));
    expect(await codes.restoreUserIdFromCode('ABC'), isNull);
    expect(await codes.restoreUserIdFromCode('ABCDEF'), isNull);
    expect(fake.listCalls, hasLength(1)); // only the valid 6-char lookup
  });

  test('does not register the pre-bootstrap guest identity', () async {
    final local = _local(store);
    final codes = service(local);

    final code = await codes.getOrCreateRecoveryCode('local-guest');
    expect(code, hasLength(6));
    expect(fake.createCalls, isEmpty);
    expect(fake.listCalls, isEmpty);
  });
}
