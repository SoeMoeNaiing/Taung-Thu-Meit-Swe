import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleController extends StateNotifier<Locale> {
  LocaleController(this._prefs) : super(_loadInitialLocale(_prefs));

  static const String _prefKey = 'app_locale_code';
  final SharedPreferences _prefs;

  static Locale _loadInitialLocale(SharedPreferences prefs) {
    final saved = prefs.getString(_prefKey);
    if (saved == 'en' || saved == 'my') {
      return Locale(saved!);
    }
    return const Locale('my');
  }

  Future<void> toggleLocale() async {
    final nextCode = state.languageCode == 'my' ? 'en' : 'my';
    await setLocale(Locale(nextCode));
  }

  Future<void> setLocale(Locale locale) async {
    if (locale.languageCode != 'my' && locale.languageCode != 'en') {
      return;
    }
    await _prefs.setString(_prefKey, locale.languageCode);
    state = locale;
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'SharedPreferences must be overridden in ProviderScope',
  );
});

final localeControllerProvider =
    StateNotifierProvider<LocaleController, Locale>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      return LocaleController(prefs);
    });
