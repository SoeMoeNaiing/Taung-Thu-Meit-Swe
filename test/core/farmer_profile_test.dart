import 'package:appwrite/models.dart' as models;
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/farmer_profile.dart';

models.Row _row(Map<String, dynamic> data) =>
    models.Row.fromMap({r'$id': 'profile-row', 'data': data});

void main() {
  group('FarmerProfileData', () {
    test('ownerTokenHash is deterministic 64-char hex', () {
      final first = ownerTokenHash('farmer-1', 'ABC234');
      final second = ownerTokenHash('farmer-1', 'ABC234');
      expect(first, second);
      expect(first, hasLength(64));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(first), isTrue);
      expect(ownerTokenHash('farmer-2', 'ABC234'), isNot(first));
      expect(ownerTokenHash('farmer-1', 'ABC235'), isNot(first));
    });

    test('maps GPS profile to Appwrite payload and back', () {
      final profile = FarmerProfileData(
        userId: 'farmer-1',
        recoveryCode: 'abc234',
        phone: '+959123456789',
        localeCode: 'my',
        locationSource: 'gps',
        regionId: 'bago',
        townId: 'taungoo',
        latitude: 18.942134,
        longitude: 96.4378,
        placeEn: 'Taungoo • Bago',
        placeMy: 'တောင်ငူ • ပဲခူး',
      );

      final payload = profile.toAppwriteData();
      expect(payload['owner_user_id'], 'farmer-1');
      expect(payload['recovery_code'], 'ABC234');
      expect(payload['owner_token_hash'], ownerTokenHash('farmer-1', 'ABC234'));
      expect(DateTime.tryParse(payload['updated_at'] as String), isNotNull);
      expect(payload['farmer_phone'], '+959123456789');
      expect(payload['locale_code'], 'my');
      expect(payload['location_source'], 'gps');
      expect(payload['region_id'], 'bago');
      expect(payload['town_id'], 'taungoo');
      expect(payload['latitude'], 18.942134);
      expect(payload['longitude'], 96.4378);
      expect(payload['place_en'], 'Taungoo • Bago');
      expect(payload['place_my'], 'တောင်ငူ • ပဲခူး');

      final restored = FarmerProfileData.fromRow(_row(payload));
      expect(restored.userId, 'farmer-1');
      expect(restored.recoveryCode, 'ABC234');
      expect(restored.phone, '+959123456789');
      expect(restored.localeCode, 'my');
      expect(restored.isGpsLocation, isTrue);
      expect(restored.isManualLocation, isFalse);
      expect(restored.hasLocation, isTrue);
      expect(restored.latitude, 18.942134);
      expect(restored.longitude, 96.4378);
      expect(restored.placeEn, 'Taungoo • Bago');
      expect(restored.placeMy, 'တောင်ငူ • ပဲခူး');
    });

    test('maps manual location without GPS coordinates', () {
      const profile = FarmerProfileData(
        userId: 'farmer-2',
        recoveryCode: 'XYZ789',
        localeCode: 'en',
        locationSource: 'manual',
        regionId: 'mandalay',
        townId: 'pyigyidagun',
      );

      final payload = profile.toAppwriteData();
      expect(payload['location_source'], 'manual');
      expect(payload['region_id'], 'mandalay');
      expect(payload['town_id'], 'pyigyidagun');
      expect(payload.containsKey('latitude'), isFalse);
      expect(payload.containsKey('longitude'), isFalse);
      expect(payload['place_en'], '');
      expect(payload['place_my'], '');

      final restored = FarmerProfileData.fromRow(_row(payload));
      expect(restored.isManualLocation, isTrue);
      expect(restored.isGpsLocation, isFalse);
      expect(restored.hasLocation, isTrue);
      expect(restored.regionId, 'mandalay');
      expect(restored.townId, 'pyigyidagun');
    });

    test('clears stale location fields when no location is set', () {
      const profile = FarmerProfileData(
        userId: 'farmer-3',
        recoveryCode: 'QWE456',
        locationSource: '',
        regionId: 'bago',
        townId: 'taungoo',
        latitude: 18.9,
        longitude: 96.4,
      );

      final payload = profile.toAppwriteData();
      expect(payload['location_source'], '');
      expect(payload['region_id'], '');
      expect(payload['town_id'], '');
      expect(payload['place_en'], '');
      expect(payload['place_my'], '');
      expect(payload.containsKey('latitude'), isFalse);
      expect(payload.containsKey('longitude'), isFalse);
      expect(FarmerProfileData.fromRow(_row(payload)).hasLocation, isFalse);
    });

    test('supports legacy rows with coordinates or region/town only', () {
      final legacyGps = FarmerProfileData.fromRow(
        _row({
          'owner_user_id': 'legacy-gps',
          'recovery_code': 'LEG234',
          'latitude': 18.9,
          'longitude': 96.4,
        }),
      );
      expect(legacyGps.isGpsLocation, isTrue);
      expect(legacyGps.hasLocation, isTrue);

      final legacyManual = FarmerProfileData.fromRow(
        _row({
          'owner_user_id': 'legacy-manual',
          'recovery_code': 'LEG235',
          'region_id': 'bago',
          'town_id': 'taungoo',
        }),
      );
      expect(legacyManual.isManualLocation, isTrue);
      expect(legacyManual.isGpsLocation, isFalse);
      expect(legacyManual.hasLocation, isTrue);

      final invalidGps = FarmerProfileData.fromRow(
        _row({
          'owner_user_id': 'bad-gps',
          'recovery_code': 'BAD234',
          'location_source': 'gps',
          'latitude': 200.0,
          'longitude': 96.4,
        }),
      );
      expect(invalidGps.hasLocation, isFalse);
    });

    test('clamps long fields and copies phone without dropping data', () {
      final profile = FarmerProfileData(
        userId: 'farmer-4',
        recoveryCode: 'ABC234',
        phone: '9' * 50,
        localeCode: 'myanmar-long',
        locationSource: 'gps',
        regionId: 'r' * 80,
        townId: 't' * 80,
        latitude: 18.9,
        longitude: 96.4,
        placeEn: 'e' * 300,
        placeMy: 'm' * 300,
      );

      final payload = profile.toAppwriteData();
      expect((payload['farmer_phone'] as String).length, 32);
      expect((payload['locale_code'] as String).length, 8);
      expect((payload['region_id'] as String).length, 64);
      expect((payload['town_id'] as String).length, 64);
      expect((payload['place_en'] as String).length, 255);
      expect((payload['place_my'] as String).length, 255);

      final copied = profile.copyWith(phone: '+959111222333');
      expect(copied.phone, '+959111222333');
      expect(copied.userId, profile.userId);
      expect(copied.recoveryCode, profile.recoveryCode);
      expect(copied.regionId, profile.regionId);
      expect(copied.latitude, profile.latitude);
    });
  });
}
