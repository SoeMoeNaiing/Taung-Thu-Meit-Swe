import 'package:flutter/widgets.dart';

/// Inline bilingual copy for screens that do not yet have ARB entries.
extension L10nContextX on BuildContext {
  bool get isMyanmar => Localizations.localeOf(this).languageCode == 'my';

  String tr(String en, String my) => isMyanmar ? my : en;
}
