import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../location/location_provider.dart';
import '../location/myanmar_locations.dart';

class MedicationProduct {
  const MedicationProduct({
    required this.id,
    required this.diseaseCode,
    required this.nameEn,
    required this.nameMy,
    required this.activeIngredient,
    required this.dosageEn,
    required this.dosageMy,
    required this.priceMmk,
  });

  final String id;
  final String diseaseCode;
  final String nameEn;
  final String nameMy;
  final String activeIngredient;
  final String dosageEn;
  final String dosageMy;
  final int priceMmk;
}

class AgroShop {
  const AgroShop({
    required this.id,
    required this.nameEn,
    required this.nameMy,
    required this.regionId,
    required this.townId,
    required this.addressEn,
    required this.addressMy,
    required this.phone,
    required this.lat,
    required this.lng,
    required this.medications,
  });

  final String id;
  final String nameEn;
  final String nameMy;
  final String regionId;
  final String townId;
  final String addressEn;
  final String addressMy;
  final String phone;
  final double lat;
  final double lng;
  final List<MedicationProduct> medications;
}

class ShopOrderRecord {
  const ShopOrderRecord({
    required this.orderId,
    required this.shopId,
    required this.shopNameEn,
    required this.shopNameMy,
    required this.medicationNameEn,
    required this.medicationNameMy,
    required this.priceMmk,
    required this.createdAtIso,
    this.synced = false,
  });

  final String orderId;
  final String shopId;
  final String shopNameEn;
  final String shopNameMy;
  final String medicationNameEn;
  final String medicationNameMy;
  final int priceMmk;
  final String createdAtIso;
  final bool synced;

  Map<String, dynamic> toJson() => {
    'orderId': orderId,
    'shopId': shopId,
    'shopNameEn': shopNameEn,
    'shopNameMy': shopNameMy,
    'medicationNameEn': medicationNameEn,
    'medicationNameMy': medicationNameMy,
    'priceMmk': priceMmk,
    'createdAtIso': createdAtIso,
    'synced': synced,
  };

  factory ShopOrderRecord.fromJson(Map<String, dynamic> map) {
    return ShopOrderRecord(
      orderId: map['orderId'] as String,
      shopId: map['shopId'] as String,
      shopNameEn: map['shopNameEn'] as String,
      shopNameMy: map['shopNameMy'] as String,
      medicationNameEn: map['medicationNameEn'] as String,
      medicationNameMy: map['medicationNameMy'] as String,
      priceMmk: (map['priceMmk'] as num).toInt(),
      createdAtIso: map['createdAtIso'] as String,
      synced: (map['synced'] as bool?) ?? false,
    );
  }
}

const List<MedicationProduct> kDefaultDiseaseMedications = [
  MedicationProduct(
    id: 'med_tricyclazole_75',
    diseaseCode: 'rice_leaf_blast',
    nameEn: 'Tricyclazole 75% WP (Blast Shield)',
    nameMy: 'ထရိုင်ဆိုက်ကလာဇိုး ၇၅% (ရွက်ခြောက်ကာကွယ်ဆေး)',
    activeIngredient: 'Tricyclazole 75%',
    dosageEn: '15g per 16L sprayer tank, spray early morning.',
    dosageMy:
        'ရေ ၁၆ လီတာပုံး ၁ ပုံးလျှင် ၁၅ ဂရမ်နှုန်းဖြင့် မနက်ပိုင်းဖျန်းပါ။',
    priceMmk: 14500,
  ),
  MedicationProduct(
    id: 'med_isoprothiolane_40',
    diseaseCode: 'rice_leaf_blast',
    nameEn: 'Isoprothiolane 40% EC',
    nameMy: 'အိုင်ဆိုပရိုသိုင်အိုလိန်း ၄၀% အရည်',
    activeIngredient: 'Isoprothiolane 40%',
    dosageEn: '25ml per 16L tank, repeat after 10 days if needed.',
    dosageMy: 'ရေ ၁၆ လီတာပုံး ၁ ပုံးလျှင် ၂၅ မီလီလီတာနှုန်း ဖျန်းပါ။',
    priceMmk: 18000,
  ),
];

const List<AgroShop> kRegionalAgroShops = [
  AgroShop(
    id: 'shop_taungoo_shwe_pyi',
    nameEn: 'Shwe Pyi Agro Input Center',
    nameMy: 'ရွှေပြည် စိုက်ပျိုးရေးဆေးဆိုင်',
    regionId: 'bago',
    townId: 'taungoo',
    addressEn: 'Bayinnaung Road, Taungoo',
    addressMy: 'ဘုရင့်နောင်လမ်း၊ တောင်ငူမြို့',
    phone: '09-428110234',
    lat: 18.9430,
    lng: 96.4337,
    medications: kDefaultDiseaseMedications,
  ),
  AgroShop(
    id: 'shop_bago_yoma_green',
    nameEn: 'Bago Yoma Green Farm Supply',
    nameMy: 'ပဲခူးရိုးမ အစိမ်းရောင် စိုက်ပျိုးရေးဆိုင်',
    regionId: 'bago',
    townId: 'bago',
    addressEn: 'Yangon-Mandalay Main Road, Bago',
    addressMy: 'ရန်ကုန်-မန္တလေးလမ်းမကြီး၊ ပဲခူးမြို့',
    phone: '09-250441890',
    lat: 17.3352,
    lng: 96.4814,
    medications: kDefaultDiseaseMedications,
  ),
  AgroShop(
    id: 'shop_ayeyarwady_pathein',
    nameEn: 'Delta Paddy Care Agro Shop',
    nameMy: 'မြစ်ဝကျွန်းပေါ် စပါးသမား စိုက်ပျိုးရေးဆိုင်',
    regionId: 'ayeyarwady',
    townId: 'pathein',
    addressEn: 'Strand Road, Pathein',
    addressMy: 'ကမ်းနားလမ်း၊ ပုသိမ်မြို့',
    phone: '09-798332110',
    lat: 16.7792,
    lng: 94.7321,
    medications: kDefaultDiseaseMedications,
  ),
  AgroShop(
    id: 'shop_mandalay_mya_sein',
    nameEn: 'Mya Sein Yaung Agro Depot',
    nameMy: 'မြစိမ်းရောင် စိုက်ပျိုးရေးဆေးဆိုင်',
    regionId: 'mandalay',
    townId: 'mandalay',
    addressEn: '78th Street, Mandalay',
    addressMy: '၇၈ လမ်း၊ မန္တလေးမြို့',
    phone: '09-402551789',
    lat: 21.9588,
    lng: 96.0891,
    medications: kDefaultDiseaseMedications,
  ),
  AgroShop(
    id: 'shop_yangon_hlaing',
    nameEn: 'Ayeyar Hlaing Agro Trading',
    nameMy: 'ဧရာလှိုင် စိုက်ပျိုးရေးဆေးဆိုင်',
    regionId: 'yangon',
    townId: 'yangon',
    addressEn: 'Bayintnaung Market Zone, Yangon',
    addressMy: 'ဘုရင့်နောင်ပွဲရုံတန်း၊ ရန်ကုန်မြို့',
    phone: '09-51488920',
    lat: 16.8409,
    lng: 96.1735,
    medications: kDefaultDiseaseMedications,
  ),
  AgroShop(
    id: 'shop_shan_taunggyi',
    nameEn: 'Highland Harvest Agro Supply',
    nameMy: 'တောင်ပေါ်ရတနာ စိုက်ပျိုးရေးဆိုင်',
    regionId: 'shan',
    townId: 'taunggyi',
    addressEn: 'Bogyoke Aung San Road, Taunggyi',
    addressMy: 'ဗိုလ်ချုပ်အောင်ဆန်းလမ်း၊ တောင်ကြီးမြို့',
    phone: '09-428319044',
    lat: 20.7892,
    lng: 97.0378,
    medications: kDefaultDiseaseMedications,
  ),
];

double _distanceSq(double lat1, double lng1, double lat2, double lng2) {
  final dLat = lat1 - lat2;
  final dLng = lng1 - lng2;
  return math.sqrt(dLat * dLat + dLng * dLng);
}

List<AgroShop> shopsForLocation(FarmLocation location) {
  if (!location.isGps) {
    final townMatches = kRegionalAgroShops
        .where(
          (s) => s.regionId == location.regionId && s.townId == location.townId,
        )
        .toList();
    if (townMatches.isNotEmpty) return townMatches;

    final regionMatches = kRegionalAgroShops
        .where((s) => s.regionId == location.regionId)
        .toList();
    if (regionMatches.isNotEmpty) return regionMatches;
  }

  final sorted = [...kRegionalAgroShops];
  sorted.sort(
    (a, b) => _distanceSq(
      location.lat,
      location.lng,
      a.lat,
      a.lng,
    ).compareTo(_distanceSq(location.lat, location.lng, b.lat, b.lng)),
  );
  return sorted;
}

final regionalShopsProvider = Provider<List<AgroShop>>((ref) {
  final locState = ref.watch(farmLocationControllerProvider);
  return shopsForLocation(locState.location);
});

class ShopOrdersController extends Notifier<List<ShopOrderRecord>> {
  static const _prefsKey = 'agro_shop_orders_v1';

  @override
  List<ShopOrderRecord> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    final list = (jsonDecode(raw) as List<dynamic>)
        .map((e) => ShopOrderRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    state = list;
  }

  Future<void> placeOrder({
    required AgroShop shop,
    required MedicationProduct medication,
  }) async {
    final record = ShopOrderRecord(
      orderId: 'ORD-${DateTime.now().millisecondsSinceEpoch}',
      shopId: shop.id,
      shopNameEn: shop.nameEn,
      shopNameMy: shop.nameMy,
      medicationNameEn: medication.nameEn,
      medicationNameMy: medication.nameMy,
      priceMmk: medication.priceMmk,
      createdAtIso: DateTime.now().toIso8601String(),
    );
    final updated = [record, ...state];
    state = updated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
  }
}

final shopOrdersControllerProvider =
    NotifierProvider<ShopOrdersController, List<ShopOrderRecord>>(
      ShopOrdersController.new,
    );
