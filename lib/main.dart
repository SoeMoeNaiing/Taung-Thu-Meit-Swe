import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/i18n/locale_controller.dart';
import 'core/services/auth/anonymous_auth.dart';
import 'core/services/auth/session_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final sessionUserId = await AnonymousAuth().ensureSession();

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: _BootSessionWrapper(sessionUserId: sessionUserId),
    ),
  );
}

class _BootSessionWrapper extends ConsumerStatefulWidget {
  const _BootSessionWrapper({required this.sessionUserId});

  final String? sessionUserId;

  @override
  ConsumerState<_BootSessionWrapper> createState() =>
      _BootSessionWrapperState();
}

class _BootSessionWrapperState extends ConsumerState<_BootSessionWrapper> {
  @override
  void initState() {
    super.initState();
    final userId = widget.sessionUserId;
    if (userId != null) {
      Future.microtask(
        () => ref.read(currentUserIdProvider.notifier).setUserId(userId),
      );
    }
  }

  @override
  Widget build(BuildContext context) => const TaungThuMeitSweApp();
}
