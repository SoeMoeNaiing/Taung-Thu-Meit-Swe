import 'dart:math';

abstract class RecoveryCodeService {
  Future<String> getOrCreateRecoveryCode(String userId);
  Future<String?> restoreUserIdFromCode(String code);
}

/// SharedPreferences prefixes used to cache the code ↔ farmer mapping
/// locally for offline fallback.
const String kRecoveryCodeForUserPrefix = 'recovery_code_for_user_';
const String kRecoveryUserForCodePrefix = 'recovery_user_for_code_';

class LocalRecoveryCodeService implements RecoveryCodeService {
  LocalRecoveryCodeService({
    required this.readString,
    required this.writeString,
    this.removeString,
    Random? random,
  }) : _random = random ?? Random.secure();

  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final Future<String?> Function(String key) readString;
  final Future<bool> Function(String key, String value) writeString;
  final Future<bool> Function(String key)? removeString;
  final Random _random;

  String generateCode({int length = 6}) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Stores both directions of the code mapping locally, removing any stale
  /// reverse mapping when the code changes (e.g. after a cloud collision).
  Future<void> saveCodeForUser(String userId, String code) async {
    final normalized = code.trim().toUpperCase();
    final oldCode = await readString('$kRecoveryCodeForUserPrefix$userId');
    await writeString('$kRecoveryCodeForUserPrefix$userId', normalized);
    await writeString('$kRecoveryUserForCodePrefix$normalized', userId);
    if (oldCode != null &&
        oldCode.isNotEmpty &&
        oldCode.toUpperCase() != normalized) {
      final oldKey = '$kRecoveryUserForCodePrefix${oldCode.toUpperCase()}';
      final remover = removeString;
      if (remover != null) {
        await remover(oldKey);
      } else {
        await writeString(oldKey, '');
      }
    }
  }

  @override
  Future<String> getOrCreateRecoveryCode(String userId) async {
    final existing = await readString('$kRecoveryCodeForUserPrefix$userId');
    if (existing != null && existing.length == 6) {
      return existing;
    }

    final code = generateCode(length: 6);
    await saveCodeForUser(userId, code);
    return code;
  }

  @override
  Future<String?> restoreUserIdFromCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.length != 6) {
      return null;
    }
    final userId = await readString('$kRecoveryUserForCodePrefix$normalized');
    return (userId == null || userId.isEmpty) ? null : userId;
  }
}
