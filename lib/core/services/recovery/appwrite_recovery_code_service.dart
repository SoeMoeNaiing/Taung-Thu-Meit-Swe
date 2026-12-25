import 'package:appwrite/appwrite.dart';

import '../auth/session_provider.dart';
import 'farmer_profile_repository.dart';
import 'recovery_code_service.dart';

/// Recovery code service backed by Appwrite `farmer_profiles`, with a local
/// cache so offline use never blocks opening Settings or saving notes.
class AppwriteRecoveryCodeService implements RecoveryCodeService {
  AppwriteRecoveryCodeService({
    required this.profiles,
    required this.local,
    this.timeout = const Duration(seconds: 4),
  });

  final FarmerProfileRepository profiles;
  final LocalRecoveryCodeService local;
  final Duration timeout;

  @override
  Future<String> getOrCreateRecoveryCode(String userId) async {
    final localCode = await local.getOrCreateRecoveryCode(userId);
    // Never register the pre-bootstrap guest identity as a cloud farmer.
    if (userId == kFallbackGuestUserId) return localCode;
    try {
      final existing = await profiles.findByOwner(userId).timeout(timeout);
      if (existing != null) {
        final remoteCode = (existing.data['recovery_code'] as String?)
            ?.trim()
            .toUpperCase();
        if (remoteCode != null && remoteCode.length == 6) {
          if (remoteCode != localCode) {
            await local.saveCodeForUser(userId, remoteCode);
          }
          return remoteCode;
        }
      }

      var code = localCode;
      for (var attempt = 0; attempt < 5; attempt++) {
        final collision = await profiles.findByCode(code).timeout(timeout);
        final owner = (collision?.data['owner_user_id'] as String?)?.trim();
        if (collision != null && owner != null && owner != userId) {
          code = local.generateCode(length: 6);
          await local.saveCodeForUser(userId, code);
          continue;
        }
        if (collision != null && owner == userId) {
          await local.saveCodeForUser(userId, code);
          return code;
        }
        try {
          await profiles
              .ensureProfile(userId: userId, recoveryCode: code)
              .timeout(timeout);
          return code;
        } on AppwriteException catch (error) {
          if (error.code != 409) rethrow;
          final byOwner = await profiles.findByOwner(userId).timeout(timeout);
          if (byOwner != null) {
            final remote = (byOwner.data['recovery_code'] as String?)
                ?.trim()
                .toUpperCase();
            if (remote != null && remote.length == 6) {
              await local.saveCodeForUser(userId, remote);
              return remote;
            }
            return code;
          }
          code = local.generateCode(length: 6);
          await local.saveCodeForUser(userId, code);
        }
      }
      return code;
    } catch (_) {
      // Offline or backend unavailable: keep working with the local code.
      return localCode;
    }
  }

  @override
  Future<String?> restoreUserIdFromCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.length != 6) return null;
    try {
      final row = await profiles.findByCode(normalized).timeout(timeout);
      final owner = (row?.data['owner_user_id'] as String?)?.trim();
      if (owner != null && owner.isNotEmpty) {
        await local.saveCodeForUser(owner, normalized);
        return owner;
      }
    } catch (_) {
      // Fall back to the local mapping when offline.
    }
    return local.restoreUserIdFromCode(normalized);
  }
}
