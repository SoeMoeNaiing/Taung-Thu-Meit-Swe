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

class RecoveryRestoreController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async => null;

  Future<String?> restoreFromCode(String rawCode) async {
    state = const AsyncLoading<String?>();
    try {
      final service = ref.read(recoveryCodeServiceProvider);
      final restoredUserId = await service.restoreUserIdFromCode(rawCode);
      if (restoredUserId != null && restoredUserId.isNotEmpty) {
        ref.read(currentUserIdProvider.notifier).setUserId(restoredUserId);
      }
      state = AsyncData<String?>(restoredUserId);
      return restoredUserId;
    } catch (e, stack) {
      state = AsyncError<String?>(e, stack);
      return null;
    }
  }
}

final recoveryRestoreControllerProvider =
    AsyncNotifierProvider.autoDispose<RecoveryRestoreController, String?>(
      RecoveryRestoreController.new,
    );
