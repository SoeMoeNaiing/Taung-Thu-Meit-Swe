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
  });

  final double lat;
  final double lng;
  final bool isGps;
  final String? regionId;
  final String? townId;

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
    ],
  ),
];

RegionOption regionById(String? id) {
  return kMyanmarRegions.firstWhere(
    (r) => r.id == id,
    orElse: () => kMyanmarRegions.first,
  );
}

TownOption townById(RegionOption region, String? townId) {
  return region.towns.firstWhere(
    (t) => t.id == townId,
    orElse: () => region.towns.first,
  );
}
