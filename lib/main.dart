import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/theme/app_theme.dart';
import 'core/i18n/locale_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppBootstrap());
}

/// Paint a first frame before opening local storage. Identity/database migration
/// already runs asynchronously from TaungThuMeitSweApp's bootstrap provider.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({
    super.key,
    this.loadPreferences = SharedPreferences.getInstance,
  });

  final Future<SharedPreferences> Function() loadPreferences;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late Future<SharedPreferences> _preferences;

  @override
  void initState() {
    super.initState();
    _preferences = widget.loadPreferences();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedPreferences>(
    future: _preferences,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(snapshot.data!),
          ],
          child: const TaungThuMeitSweApp(),
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child:
                snapshot.hasError &&
                    snapshot.connectionState == ConnectionState.done
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not open the app. Please try again.'),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => setState(() {
                          _preferences = widget.loadPreferences();
                        }),
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset('assets/farmer.png', width: 152, height: 152),
                      const SizedBox(height: 24),
                      const CircularProgressIndicator(),
                    ],
                  ),
          ),
        ),
      );
    },
  );
}
