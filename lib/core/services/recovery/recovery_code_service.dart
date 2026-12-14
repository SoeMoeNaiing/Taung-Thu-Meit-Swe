import 'dart:math';

abstract class RecoveryCodeService {
  Future<String> getOrCreateRecoveryCode(String userId);
  Future<String?> restoreUserIdFromCode(String code);
}

class LocalRecoveryCodeService implements RecoveryCodeService {
  LocalRecoveryCodeService({
    required Future<String?> Function(String key) readString,
    required Future<bool> Function(String key, String value) writeString,
    Random? random,
  }) : _readString = readString,
       _writeString = writeString,
       _random = random ?? Random.secure();

  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const String _userToCodePrefix = 'recovery_code_for_user_';
  static const String _codeToUserPrefix = 'recovery_user_for_code_';

  final Future<String?> Function(String key) _readString;
  final Future<bool> Function(String key, String value) _writeString;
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
    final existing = await _readString(userKey);
    if (existing != null && existing.length == 6) {
      return existing;
    }

    final code = generateCode(length: 6);
    await _writeString(userKey, code);
    await _writeString('$_codeToUserPrefix$code', userId);
    return code;
  }

  @override
  Future<String?> restoreUserIdFromCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.length != 6) {
      return null;
    }
    return _readString('$_codeToUserPrefix$normalized');
  }
}
