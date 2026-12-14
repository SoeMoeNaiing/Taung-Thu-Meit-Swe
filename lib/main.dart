import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/i18n/locale_controller.dart';
import 'core/services/auth/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );

  // Initialize the persistent farmer identity without a network request.
  try {
    await container.read(farmerIdentityBootstrapProvider.future);
  } catch (_) {
    // Keep local notes available if local identity initialization fails.
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const TaungThuMeitSweApp(),
    ),
  );
}
