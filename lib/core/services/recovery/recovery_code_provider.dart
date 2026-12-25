import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_provider.dart';
import '../../i18n/locale_controller.dart';
import 'appwrite_recovery_code_service.dart';
import 'farmer_profile_repository.dart';
import 'recovery_code_service.dart';

final localRecoveryCodeServiceProvider = Provider<LocalRecoveryCodeService>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LocalRecoveryCodeService(
    readString: (key) async => prefs.getString(key),
    writeString: (key, value) => prefs.setString(key, value),
    removeString: (key) => prefs.remove(key),
  );
});

final recoveryCodeServiceProvider = Provider<RecoveryCodeService>((ref) {
  return AppwriteRecoveryCodeService(
    profiles: ref.watch(farmerProfileRepositoryProvider),
    local: ref.watch(localRecoveryCodeServiceProvider),
  );
});

final currentRecoveryCodeProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  final service = ref.watch(recoveryCodeServiceProvider);
  return service.getOrCreateRecoveryCode(userId);
});
