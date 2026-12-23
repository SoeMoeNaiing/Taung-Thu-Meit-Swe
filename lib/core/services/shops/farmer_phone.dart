/// SharedPreferences key remembering the last phone number used at checkout.
const String kFarmerPhonePrefsKey = 'farmer_contact_phone_v1';

final RegExp _myanmarDigits = RegExp('[၀-၉]');
final RegExp _phoneSeparators = RegExp(r'[\s\-().]');
final RegExp _validPhone = RegExp(r'^\+?[0-9]{7,15}$');

/// Converts Myanmar digits to ASCII digits.
String toAsciiDigits(String input) => input.replaceAllMapped(
  _myanmarDigits,
  (m) => (m[0]!.codeUnitAt(0) - 0x1040).toString(),
);

/// Returns a dialable phone string (`+` optional, 7–15 digits) or `null` when
/// the input is empty or not a plausible phone number.
String? normalizeFarmerPhone(String input) {
  final converted = toAsciiDigits(input.trim());
  final compact = converted.replaceAll(_phoneSeparators, '');
  if (!_validPhone.hasMatch(compact)) return null;
  return compact;
}

bool isValidFarmerPhone(String input) => normalizeFarmerPhone(input) != null;
