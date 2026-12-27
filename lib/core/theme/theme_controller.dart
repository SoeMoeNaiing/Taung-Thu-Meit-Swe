import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/shared_preferences_provider.dart';

/// Persists the user's light/dark preference. The default follows the system
/// brightness so both themes are exercised without forcing a choice.
class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController(this._prefs) : super(_loadInitialMode(_prefs));

  static const String prefKey = 'app_theme_mode_v1';
  final SharedPreferences _prefs;

  static ThemeMode _loadInitialMode(SharedPreferences prefs) {
    return switch (prefs.getString(prefKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    await _prefs.setString(prefKey, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
    state = mode;
  }

  Future<void> toggleDark(bool enabled) =>
      setMode(enabled ? ThemeMode.dark : ThemeMode.light);
}

final themeModeControllerProvider =
    StateNotifierProvider<ThemeModeController, ThemeMode>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      return ThemeModeController(prefs);
    });
