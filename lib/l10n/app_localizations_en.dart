// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Taung Thu Meit Swe';

  @override
  String get languageToggle => 'Switch language';

  @override
  String get openObservations => 'Field observations';

  @override
  String get observationsTitle => 'Field observations';

  @override
  String get observationTitleHint => 'Observation title';

  @override
  String get observationBodyHint => 'Notes from the field';

  @override
  String get cropTypeHint => 'Crop type (e.g. paddy)';

  @override
  String get saveObservation => 'Save observation';

  @override
  String get noObservationsYet => 'No observations saved yet.';

  @override
  String get validationRequired =>
      'Please fill in title, crop type, and notes.';

  @override
  String get featureDisabled => 'This feature is currently disabled.';

  @override
  String get recoveryCodeLabel => 'Recovery code';

  @override
  String get restoreCodeHint => 'Enter 6-character code';

  @override
  String get restoreCodeButton => 'Restore data';

  @override
  String get restoreCodeNotFound => 'Recovery code not found.';

  @override
  String get restoreCodeSuccess => 'Account restored.';
}
