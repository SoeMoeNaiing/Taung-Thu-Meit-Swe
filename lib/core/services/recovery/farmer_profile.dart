import 'dart:convert';

import 'package:appwrite/models.dart' as models;
import 'package:crypto/crypto.dart';

/// Legacy portal column; kept deterministic and non-secret (64 hex chars).
String ownerTokenHash(String userId, String recoveryCode) =>
    sha256.convert(utf8.encode('$userId:$recoveryCode')).toString();

String? _text(Object? value) {
  if (value == null) return null;
  final trimmed = value.toString().trim();
  return trimmed.isEmpty ? null : trimmed;
}

double? _number(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString().trim() ?? '');
}

String? _clamp(String? value, int maxLength) {
  final trimmed = _text(value);
  if (trimmed == null) return null;
  return trimmed.length <= maxLength
      ? trimmed
      : trimmed.substring(0, maxLength);
}

/// Everything stored in the `farmer_profiles` table for one farmer.
class FarmerProfileData {
  const FarmerProfileData({
    required this.userId,
    required this.recoveryCode,
    this.phone,
    this.localeCode,
    this.locationSource,
    this.regionId,
    this.townId,
    this.latitude,
    this.longitude,
    this.placeEn,
    this.placeMy,
    this.updatedAt,
  });

  final String userId;
  final String recoveryCode;
  final String? phone;
  final String? localeCode;

  /// `'gps'`, `'manual'`, `''` (not set), or `null` for legacy rows.
  final String? locationSource;
  final String? regionId;
  final String? townId;
  final double? latitude;
  final double? longitude;
  final String? placeEn;
  final String? placeMy;
  final DateTime? updatedAt;

  factory FarmerProfileData.fromRow(models.Row row) {
    final data = row.data;
    final sourceRaw = data['location_source'];
    return FarmerProfileData(
      userId: _text(data['owner_user_id']) ?? '',
      recoveryCode: (_text(data['recovery_code']) ?? '').toUpperCase(),
      phone: _text(data['farmer_phone']),
      localeCode: _text(data['locale_code']),
      locationSource: sourceRaw is String ? sourceRaw.trim() : null,
      regionId: _text(data['region_id']),
      townId: _text(data['town_id']),
      latitude: _number(data['latitude']),
      longitude: _number(data['longitude']),
      placeEn: _text(data['place_en']),
      placeMy: _text(data['place_my']),
      updatedAt: DateTime.tryParse(_text(data['updated_at']) ?? ''),
    );
  }

  bool get _hasValidCoordinates {
    final lat = latitude;
    final lng = longitude;
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180;
  }

  String? get _source {
    final source = locationSource?.trim();
    return source == null || source.isEmpty ? source : source.toLowerCase();
  }

  bool get isGpsLocation {
    final source = _source;
    if (source == 'gps') return _hasValidCoordinates;
    // Legacy rows may only have coordinates and no source value.
    if (source == null && _hasValidCoordinates) return true;
    return false;
  }

  bool get isManualLocation {
    if (isGpsLocation) return false;
    final source = _source;
    if (source == 'manual' || source == null) {
      return regionId != null || townId != null;
    }
    return false;
  }

  bool get hasLocation => isGpsLocation || isManualLocation;

  FarmerProfileData copyWith({String? phone}) {
    return FarmerProfileData(
      userId: userId,
      recoveryCode: recoveryCode,
      phone: phone ?? this.phone,
      localeCode: localeCode,
      locationSource: locationSource,
      regionId: regionId,
      townId: townId,
      latitude: latitude,
      longitude: longitude,
      placeEn: placeEn,
      placeMy: placeMy,
      updatedAt: updatedAt,
    );
  }

  /// Payload for `farmer_profiles` create/update rows.
  Map<String, dynamic> toAppwriteData() {
    final gps = isGpsLocation;
    final manual = isManualLocation;
    final data = <String, dynamic>{
      'owner_user_id': userId,
      'recovery_code': recoveryCode.trim().toUpperCase(),
      'owner_token_hash': ownerTokenHash(
        userId,
        recoveryCode.trim().toUpperCase(),
      ),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'farmer_phone': _clamp(phone, 32) ?? '',
      'locale_code': _clamp(localeCode, 8) ?? '',
      'location_source': gps ? 'gps' : (manual ? 'manual' : ''),
      'region_id': gps || manual ? (_clamp(regionId, 64) ?? '') : '',
      'town_id': gps || manual ? (_clamp(townId, 64) ?? '') : '',
      'place_en': gps ? (_clamp(placeEn, 255) ?? '') : '',
      'place_my': gps ? (_clamp(placeMy, 255) ?? '') : '',
    };
    if (gps) {
      data['latitude'] = latitude;
      data['longitude'] = longitude;
    }
    return data;
  }
}
