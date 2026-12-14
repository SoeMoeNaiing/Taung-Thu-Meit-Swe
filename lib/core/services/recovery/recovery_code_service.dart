import 'dart:math';

abstract class RecoveryCodeService {
  Future<String> getOrCreateRecoveryCode(String userId);
  Future<String?> restoreUserIdFromCode(String code);
}

class LocalRecoveryCodeService implements RecoveryCodeService {
  LocalRecoveryCodeService({
    required this.readString,
    required this.writeString,
    Random? random,
  }) : _random = random ?? Random.secure();

  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const String _userToCodePrefix = 'recovery_code_for_user_';
  static const String _codeToUserPrefix = 'recovery_user_for_code_';

  final Future<String?> Function(String key) readString;
  final Future<bool> Function(String key, String value) writeString;
  final Random _random;

  String generateCode({int length = 6}) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  @override
  Future<String> getOrCreateRecoveryCode(String userId) async {
    final userKey = '$_userToCodePrefix$userId';
    final existing = await readString(userKey);
    if (existing != null && existing.length == 6) {
      return existing;
    }

    final code = generateCode(length: 6);
    await writeString(userKey, code);
    await writeString('$_codeToUserPrefix$code', userId);
    return code;
  }

  @override
  Future<String?> restoreUserIdFromCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.length != 6) {
      return null;
    }
    return readString('$_codeToUserPrefix$normalized');
  }
}
