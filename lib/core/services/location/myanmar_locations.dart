class TownOption {
  const TownOption({
    required this.id,
    required this.nameEn,
    required this.nameMy,
    required this.lat,
    required this.lng,
  });

  final String id;
  final String nameEn;
  final String nameMy;
  final double lat;
  final double lng;
}

class RegionOption {
  const RegionOption({
    required this.id,
    required this.nameEn,
    required this.nameMy,
    required this.towns,
  });

  final String id;
  final String nameEn;
  final String nameMy;
  final List<TownOption> towns;
}

class FarmLocation {
  const FarmLocation({
    required this.lat,
    required this.lng,
    required this.isGps,
    this.regionId,
    this.townId,
    this.placeEn,
    this.placeMy,
  });

  final double lat;
  final double lng;
  final bool isGps;
  final String? regionId;
  final String? townId;

  /// Extra place names resolved for GPS points that are not in the bundled
  /// gazetteer (for example an online reverse-geocoder result).
  final String? placeEn;
  final String? placeMy;

  static const FarmLocation fallback = FarmLocation(
    lat: 18.94,
    lng: 96.43,
    isGps: false,
    regionId: 'bago',
    townId: 'taungoo',
  );
}

const List<RegionOption> kMyanmarRegions = [
  RegionOption(
    id: 'bago',
    nameEn: 'Bago Region',
    nameMy: 'ပဲခူးတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'taungoo',
        nameEn: 'Taungoo',
        nameMy: 'တောင်ငူ',
        lat: 18.9430,
        lng: 96.4337,
      ),
      TownOption(
        id: 'pyay',
        nameEn: 'Pyay',
        nameMy: 'ပြည်',
        lat: 18.8246,
        lng: 95.2222,
      ),
      TownOption(
        id: 'bago_town',
        nameEn: 'Bago',
        nameMy: 'ပဲခူး',
        lat: 17.3352,
        lng: 96.4814,
      ),
      TownOption(
        id: 'nyaunglebin',
        nameEn: 'Nyaunglebin',
        nameMy: 'ညောင်လေးပင်',
        lat: 17.9540,
        lng: 96.7250,
      ),
    ],
  ),
  RegionOption(
    id: 'mandalay',
    nameEn: 'Mandalay Region',
    nameMy: 'မန္တလေးတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'mandalay_city',
        nameEn: 'Mandalay',
        nameMy: 'မန္တလေး',
        lat: 21.9588,
        lng: 96.0891,
      ),
      TownOption(
        id: 'meiktila',
        nameEn: 'Meiktila',
        nameMy: 'မိတ္ထီလာ',
        lat: 20.8778,
        lng: 95.8584,
      ),
      TownOption(
        id: 'kyaukse',
        nameEn: 'Kyaukse',
        nameMy: 'ကျောက်ဆည်',
        lat: 21.6083,
        lng: 96.1333,
      ),
      TownOption(
        id: 'pyinoolwin',
        nameEn: 'Pyin Oo Lwin',
        nameMy: 'ပြင်ဦးလွင်',
        lat: 21.9739,
        lng: 96.4629,
      ),
      TownOption(
        id: 'myingyan',
        nameEn: 'Myingyan',
        nameMy: 'မြင်းခြံ',
        lat: 21.4608,
        lng: 95.3884,
      ),
    ],
  ),
  RegionOption(
    id: 'sagaing',
    nameEn: 'Sagaing Region',
    nameMy: 'စစ်ကိုင်းတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'monywa',
        nameEn: 'Monywa',
        nameMy: 'မုံရွာ',
        lat: 22.1086,
        lng: 95.1358,
      ),
      TownOption(
        id: 'shwebo',
        nameEn: 'Shwebo',
        nameMy: 'ရွှေဘို',
        lat: 22.5692,
        lng: 95.6961,
      ),
      TownOption(
        id: 'sagaing_city',
        nameEn: 'Sagaing',
        nameMy: 'စစ်ကိုင်း',
        lat: 21.8784,
        lng: 95.9787,
      ),
      TownOption(
        id: 'kalay',
        nameEn: 'Kalay',
        nameMy: 'ကလေး',
        lat: 23.1890,
        lng: 94.0610,
      ),
    ],
  ),
  RegionOption(
    id: 'ayeyarwady',
    nameEn: 'Ayeyarwady Region',
    nameMy: 'ဧရာဝတီတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'pathein',
        nameEn: 'Pathein',
        nameMy: 'ပုသိမ်',
        lat: 16.7792,
        lng: 94.7321,
      ),
      TownOption(
        id: 'hinthada',
        nameEn: 'Hinthada',
        nameMy: 'ဟင်္သာတ',
        lat: 17.6489,
        lng: 95.4581,
      ),
      TownOption(
        id: 'myaungmya',
        nameEn: 'Myaungmya',
        nameMy: 'မြောင်းမြ',
        lat: 16.6000,
        lng: 94.9333,
      ),
      TownOption(
        id: 'maubin',
        nameEn: 'Maubin',
        nameMy: 'မအူပင်',
        lat: 16.7333,
        lng: 95.6500,
      ),
    ],
  ),
  RegionOption(
    id: 'shan',
    nameEn: 'Shan State',
    nameMy: 'ရှမ်းပြည်နယ်',
    towns: [
      TownOption(
        id: 'taunggyi',
        nameEn: 'Taunggyi',
        nameMy: 'တောင်ကြီး',
        lat: 20.7892,
        lng: 97.0378,
      ),
      TownOption(
        id: 'lashio',
        nameEn: 'Lashio',
        nameMy: 'လားရှိုး',
        lat: 22.9359,
        lng: 97.7498,
      ),
      TownOption(
        id: 'muse',
        nameEn: 'Muse',
        nameMy: 'မူဆယ်',
        lat: 23.9860,
        lng: 97.9020,
      ),
      TownOption(
        id: 'tachileik',
        nameEn: 'Tachileik',
        nameMy: 'တာချီလိတ်',
        lat: 20.4460,
        lng: 99.8810,
      ),
      TownOption(
        id: 'kengtung',
        nameEn: 'Kengtung',
        nameMy: 'ကျိုင်းတုံ',
        lat: 21.2910,
        lng: 99.6030,
      ),
    ],
  ),
  RegionOption(
    id: 'yangon',
    nameEn: 'Yangon Region',
    nameMy: 'ရန်ကုန်တိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'yangon',
        nameEn: 'Yangon',
        nameMy: 'ရန်ကုန်',
        lat: 16.8409,
        lng: 96.1735,
      ),
      TownOption(
        id: 'thanlyin',
        nameEn: 'Thanlyin',
        nameMy: 'သန်လျင်',
        lat: 16.7680,
        lng: 96.2450,
      ),
      TownOption(
        id: 'hlegu',
        nameEn: 'Hlegu',
        nameMy: 'လှည်းကူး',
        lat: 17.1000,
        lng: 96.2200,
      ),
    ],
  ),
  RegionOption(
    id: 'naypyidaw',
    nameEn: 'Naypyidaw Union Territory',
    nameMy: 'နေပြည်တော်',
    towns: [
      TownOption(
        id: 'naypyidaw',
        nameEn: 'Naypyidaw',
        nameMy: 'နေပြည်တော်',
        lat: 19.7633,
        lng: 96.0785,
      ),
      TownOption(
        id: 'pyinmana',
        nameEn: 'Pyinmana',
        nameMy: 'ပျဉ်းမနား',
        lat: 19.7380,
        lng: 96.2070,
      ),
      TownOption(
        id: 'tatkon',
        nameEn: 'Tatkon',
        nameMy: 'တပ်ကုန်း',
        lat: 19.9160,
        lng: 96.1500,
      ),
    ],
  ),
  RegionOption(
    id: 'magway',
    nameEn: 'Magway Region',
    nameMy: 'မကွေးတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'magway',
        nameEn: 'Magway',
        nameMy: 'မကွေး',
        lat: 20.1496,
        lng: 94.9322,
      ),
      TownOption(
        id: 'pakokku',
        nameEn: 'Pakokku',
        nameMy: 'ပခုက္ကူ',
        lat: 21.3320,
        lng: 95.0880,
      ),
      TownOption(
        id: 'chauk',
        nameEn: 'Chauk',
        nameMy: 'ချောက်',
        lat: 20.9000,
        lng: 94.8200,
      ),
    ],
  ),
  RegionOption(
    id: 'mon',
    nameEn: 'Mon State',
    nameMy: 'မွန်ပြည်နယ်',
    towns: [
      TownOption(
        id: 'mawlamyine',
        nameEn: 'Mawlamyine',
        nameMy: 'မော်လမြိုင်',
        lat: 16.4905,
        lng: 97.6283,
      ),
      TownOption(
        id: 'mudon',
        nameEn: 'Mudon',
        nameMy: 'မုဒုံ',
        lat: 16.2560,
        lng: 97.7250,
      ),
      TownOption(
        id: 'thaton',
        nameEn: 'Thaton',
        nameMy: 'သထုံ',
        lat: 16.9200,
        lng: 97.3700,
      ),
    ],
  ),
  RegionOption(
    id: 'kachin',
    nameEn: 'Kachin State',
    nameMy: 'ကချင်ပြည်နယ်',
    towns: [
      TownOption(
        id: 'myitkyina',
        nameEn: 'Myitkyina',
        nameMy: 'မြစ်ကြီးနား',
        lat: 25.3833,
        lng: 97.4000,
      ),
      TownOption(
        id: 'bhamo',
        nameEn: 'Bhamo',
        nameMy: 'ဗန်းမော်',
        lat: 24.2667,
        lng: 97.2333,
      ),
    ],
  ),
  RegionOption(
    id: 'rakhine',
    nameEn: 'Rakhine State',
    nameMy: 'ရခိုင်ပြည်နယ်',
    towns: [
      TownOption(
        id: 'sittwe',
        nameEn: 'Sittwe',
        nameMy: 'စစ်တွေ',
        lat: 20.1500,
        lng: 92.9000,
      ),
      TownOption(
        id: 'kyaukphyu',
        nameEn: 'Kyaukphyu',
        nameMy: 'ကျောက်ဖြူ',
        lat: 19.4260,
        lng: 93.5460,
      ),
      TownOption(
        id: 'thandwe',
        nameEn: 'Thandwe',
        nameMy: 'သံတွဲ',
        lat: 18.4667,
        lng: 94.3667,
      ),
    ],
  ),
  RegionOption(
    id: 'tanintharyi',
    nameEn: 'Tanintharyi Region',
    nameMy: 'တနင်္သာရီတိုင်းဒေသကြီး',
    towns: [
      TownOption(
        id: 'dawei',
        nameEn: 'Dawei',
        nameMy: 'ထားဝယ်',
        lat: 14.0820,
        lng: 98.1910,
      ),
      TownOption(
        id: 'myeik',
        nameEn: 'Myeik',
        nameMy: 'မြိတ်',
        lat: 12.4333,
        lng: 98.6000,
      ),
    ],
  ),
  RegionOption(
    id: 'kayin',
    nameEn: 'Kayin State',
    nameMy: 'ကရင်ပြည်နယ်',
    towns: [
      TownOption(
        id: 'hpaan',
        nameEn: 'Hpa-An',
        nameMy: 'ဘားအံ',
        lat: 16.8890,
        lng: 97.6330,
      ),
      TownOption(
        id: 'myawaddy',
        nameEn: 'Myawaddy',
        nameMy: 'မြဝတီ',
        lat: 16.6890,
        lng: 98.5080,
      ),
    ],
  ),
  RegionOption(
    id: 'kayah',
    nameEn: 'Kayah State',
    nameMy: 'ကယားပြည်နယ်',
    towns: [
      TownOption(
        id: 'loikaw',
        nameEn: 'Loikaw',
        nameMy: 'လွိုင်ကော်',
        lat: 19.6740,
        lng: 97.2090,
      ),
    ],
  ),
];

RegionOption? findRegionById(String? id) {
  if (id == null) return null;
  for (final region in kMyanmarRegions) {
    if (region.id == id) return region;
  }
  return null;
}

TownOption? findTownById(String? id) {
  if (id == null) return null;
  for (final region in kMyanmarRegions) {
    for (final town in region.towns) {
      if (town.id == id) return town;
    }
  }
  return null;
}

RegionOption? findRegionForTown(String? townId) {
  if (townId == null) return null;
  for (final region in kMyanmarRegions) {
    if (region.towns.any((t) => t.id == townId)) return region;
  }
  return null;
}

RegionOption regionById(String? id) {
  return findRegionById(id) ?? kMyanmarRegions.first;
}

TownOption townById(RegionOption region, String? townId) {
  return region.towns.firstWhere(
    (t) => t.id == townId,
    orElse: () => region.towns.first,
  );
}

/// Human-friendly place label used on Home, checkout and order tracking.
/// GPS points resolve to nearby town/region names when possible, otherwise
/// they fall back to rounded coordinates.
String farmLocationLabel(FarmLocation loc, {required bool isMyanmar}) {
  final town = findTownById(loc.townId);
  final region = findRegionById(loc.regionId) ?? findRegionForTown(loc.townId);
  final townName = town != null
      ? (isMyanmar ? town.nameMy : town.nameEn)
      : null;
  final regionName = region != null
      ? (isMyanmar ? region.nameMy : region.nameEn)
      : null;
  if (townName == null || townName.isEmpty) {
    final resolved = (isMyanmar ? loc.placeMy : loc.placeEn)?.trim();
    if (resolved != null && resolved.isNotEmpty) {
      return loc.isGps ? '$resolved (GPS)' : resolved;
    }
    return 'GPS (${loc.lat.toStringAsFixed(2)}, ${loc.lng.toStringAsFixed(2)})';
  }
  final place = loc.isGps
      ? (isMyanmar ? '$townName အနီး' : 'Near $townName')
      : townName;
  if (regionName == null || regionName.isEmpty) return place;
  return '$place • $regionName';
}

/// Short place name (town/city) without "Near" or a region suffix, for
/// headings such as "Top shops near Taungoo".
String farmLocationPlaceLabel(FarmLocation loc, {required bool isMyanmar}) {
  final town = findTownById(loc.townId);
  if (town != null) return isMyanmar ? town.nameMy : town.nameEn;
  final resolved = (isMyanmar ? loc.placeMy : loc.placeEn)?.trim() ?? '';
  if (resolved.isNotEmpty) {
    final first = resolved.split('•').first.trim();
    if (first.isNotEmpty) return first;
  }
  return '${loc.lat.toStringAsFixed(2)}, ${loc.lng.toStringAsFixed(2)}';
}
