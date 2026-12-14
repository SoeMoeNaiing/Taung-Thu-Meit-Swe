import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_service.dart';

void main() {
  test(
    'generates 6-char code, reuses same code for user, and restores userId',
    () async {
      final store = <String, String>{};
      final service = LocalRecoveryCodeService(
        readString: (key) async => store[key],
        writeString: (key, value) async {
          store[key] = value;
          return true;
        },
      );

      final code1 = await service.getOrCreateRecoveryCode('anon-user-123');
      final code2 = await service.getOrCreateRecoveryCode('anon-user-123');

      expect(code1.length, 6);
      expect(code2, code1);
      expect(RegExp(r'^[A-Z2-9]{6}$').hasMatch(code1), isTrue);

      final restored = await service.restoreUserIdFromCode(code1.toLowerCase());
      expect(restored, 'anon-user-123');
    },
  );
}
