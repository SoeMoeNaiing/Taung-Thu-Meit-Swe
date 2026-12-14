import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_provider.dart';
import '../../i18n/locale_controller.dart';
import 'recovery_code_service.dart';

final recoveryCodeServiceProvider = Provider<RecoveryCodeService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LocalRecoveryCodeService(
    readString: (key) async => prefs.getString(key),
    writeString: (key, value) => prefs.setString(key, value),
  );
});

final currentRecoveryCodeProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  final service = ref.watch(recoveryCodeServiceProvider);
  return service.getOrCreateRecoveryCode(userId);
});
