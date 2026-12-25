import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/sync/sync_hooks.dart';
import 'shared_preferences_provider.dart';

export 'shared_preferences_provider.dart' show sharedPreferencesProvider;

class LocaleController extends StateNotifier<Locale> {
  LocaleController(this._prefs, {this.onChanged})
    : super(_loadInitialLocale(_prefs));

  static const String _prefKey = 'app_locale_code';
  final SharedPreferences _prefs;
  final void Function()? onChanged;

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

  Future<void> setLocale(Locale locale, {bool sync = true}) async {
    if (locale.languageCode != 'my' && locale.languageCode != 'en') {
      return;
    }
    await _prefs.setString(_prefKey, locale.languageCode);
    state = locale;
    if (sync) onChanged?.call();
  }
}

final localeControllerProvider =
    StateNotifierProvider<LocaleController, Locale>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      return LocaleController(prefs, onChanged: () => markProfileChanged(ref));
    });
