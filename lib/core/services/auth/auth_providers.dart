import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../../i18n/locale_controller.dart';
import '../database/database_providers.dart';
import 'session_provider.dart';

final appwriteClientProvider = Provider<Client>((ref) {
  return Client()
    ..setEndpoint(AppwriteConfig.endpoint)
    ..setProject(AppwriteConfig.projectId)
    ..addHeader('X-Appwrite-Key', AppwriteConfig.apiKey);
});

final appwriteDatabasesProvider = Provider<Databases>((ref) {
  return Databases(ref.watch(appwriteClientProvider));
});

final appwriteTablesDbProvider = Provider<TablesDB>((ref) {
  return TablesDB(ref.watch(appwriteClientProvider));
});

// Farmers are local identities, not Appwrite Auth users. Keep the existing
// preference key so upgrading does not orphan previously saved observations.
final farmerIdentityBootstrapProvider = FutureProvider<String>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  var userId = prefs.getString(kUserIdPrefsKey);
  if (userId == null || userId.isEmpty || userId == kFallbackGuestUserId) {
    userId = ID.unique();
    if (!await prefs.setString(kUserIdPrefsKey, userId)) {
      throw StateError('Could not save the local farmer ID.');
    }
  }
  await ref
      .read(observationRepositoryProvider)
      .reassignUser(fromUserId: kFallbackGuestUserId, toUserId: userId);
  await ref.read(currentUserIdProvider.notifier).setUserId(userId);
  return userId;
});
