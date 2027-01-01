import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../ai/disease_detector.dart';
import '../backend/public_api_models.dart';
import '../location/myanmar_locations.dart';
import '../sync/sync_provider.dart';
import 'knowledge_search.dart';

const String kShopTableId = 'shops';
const String kKnowledgeTableId = 'disease_knowledge';
const String kProductsTableId = 'products';

final RegExp _invisibleFormatChars = RegExp(r'[\u200B-\u200D\uFEFF]');
final RegExp _whitespaceRun = RegExp(r'\s+');

/// Cleans labels for matching without changing display copy. Some imported
/// categories contain invisible zero-width characters or repeated spaces.
String _normalizedLabel(String? value) {
  if (value == null) return '';
  return value
      .replaceAll(_invisibleFormatChars, '')
      .replaceAll(_whitespaceRun, ' ')
      .trim();
}

String _s(Map<String, dynamic> d, List<String> keys) {
  for (final k in keys) {
    final v = d[k];
    if (v != null && v.toString().isNotEmpty) return v.toString();
  }
  return '';
}

String? _sOrNull(Map<String, dynamic> d, List<String> keys) {
  final s = _s(d, keys);
  return s.isEmpty ? null : s;
}

double? _dOrNull(Map<String, dynamic> d, List<String> keys) {
  for (final k in keys) {
    final v = d[k];
    if (v is num) return v.toDouble();
    if (v is String) {
      final p = double.tryParse(v);
      if (p != null) return p;
    }
  }
  return null;
}

int? _iOrNull(Map<String, dynamic> d, List<String> keys) {
  for (final k in keys) {
    final v = d[k];
    if (v is num) return v.toInt();
    if (v is String) {
      final p = int.tryParse(v);
      if (p != null) return p;
    }
  }
  return null;
}

List<String> _list(Map<String, dynamic> d, List<String> keys) {
  for (final k in keys) {
    final v = d[k];
    if (v is List) return v.map((e) => e.toString()).toList();
    if (v is String && v.isNotEmpty) {
      final trimmed = v.trim();
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) return decoded.map((e) => e.toString()).toList();
        } catch (_) {}
      }
      return trimmed
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
  }
  return const [];
}

class Product {
  final String id;
  final String name;
  final String? description;
  final String? category;
  final String? categoryId;
  final double? price;
  final int? stock;
  final String? unit;
  final String? shopId;
  final bool available;
  final String? searchText;
  final String? photoUrl;
  final String? imageFileId;
  final String? status;
  final String? approvalStatus;

  Product({
    required this.id,
    required this.name,
    this.description,
    this.category,
    this.categoryId,
    this.price,
    this.stock,
    this.unit,
    this.shopId,
    this.available = true,
    this.searchText,
    this.photoUrl,
    this.imageFileId,
    this.status,
    this.approvalStatus,
  });

  bool get isOrderable =>
      available &&
      (status == null || status == 'active') &&
      (approvalStatus == null || approvalStatus == 'approved') &&
      (stock == null || stock! > 0);

  bool get isOutOfStock => stock != null && stock! <= 0;

  factory Product.fromRow(Map<String, dynamic> d, String id) {
    return Product(
      id: id,
      name: _s(d, ['name']),
      description: _sOrNull(d, ['description']),
      category: _sOrNull(d, ['category']),
      categoryId: _sOrNull(d, ['categoryId']),
      price: _dOrNull(d, ['price']),
      stock: _iOrNull(d, ['stock']),
      unit: _sOrNull(d, ['unit']),
      shopId: _sOrNull(d, ['shopId']),
      available: d['available'] == true,
      searchText: _sOrNull(d, ['searchText', 'search_text']),
      photoUrl: _extractRowMediaUrl(d),
      imageFileId: _firstMediaFileId(d, ['imageIds', 'imageId', 'photoIds']),
      status: _sOrNull(d, ['status']),
      approvalStatus: _sOrNull(d, ['approvalStatus']),
    );
  }

  factory Product.fromSnapshotJson(Map<String, dynamic> d) {
    return Product(
      id: _s(d, ['id', r'$id']),
      name: _s(d, ['name']),
      description: _sOrNull(d, ['description']),
      category: _sOrNull(d, ['category']),
      categoryId: _sOrNull(d, ['categoryId']),
      price: _dOrNull(d, ['price']),
      stock: _iOrNull(d, ['stock']),
      unit: _sOrNull(d, ['unit']),
      shopId: _sOrNull(d, ['shopId']),
      available: d['available'] == true,
      searchText: _sOrNull(d, ['searchText']),
      photoUrl: _sOrNull(d, ['photoUrl']),
      imageFileId: _sOrNull(d, ['imageFileId']),
      status: _sOrNull(d, ['status']),
      approvalStatus: _sOrNull(d, ['approvalStatus']),
    );
  }

  Map<String, dynamic> toSnapshotJson() => {
    'id': id,
    'name': name,
    'description': description,
    'category': category,
    'categoryId': categoryId,
    'price': price,
    'stock': stock,
    'unit': unit,
    'shopId': shopId,
    'available': available,
    'searchText': searchText,
    'photoUrl': photoUrl,
    'imageFileId': imageFileId,
    'status': status,
    'approvalStatus': approvalStatus,
  };
}

class Shop {
  final String id; // shops.$id (also FK target from products.shopId)
  final String name;
  final String? ownerName;
  final String? address;
  final String? phone;
  final double? lat;
  final double? lng;
  final String? city;
  final String? township;
  final String? village;
  final String? photoUrl;
  final String? logoFileId;
  final String? status;

  Shop({
    required this.id,
    required this.name,
    this.ownerName,
    this.address,
    this.phone,
    this.lat,
    this.lng,
    this.city,
    this.township,
    this.village,
    this.photoUrl,
    this.logoFileId,
    this.status,
  });

  factory Shop.fromRow(Map<String, dynamic> d, String rowId) {
    return Shop(
      id: rowId,
      name: _s(d, ['name', 'name_en', 'nameEn']),
      ownerName: _sOrNull(d, ['ownerName', 'owner_name']),
      address: _sOrNull(d, ['address', 'address_en']),
      phone: _sOrNull(d, ['phone']),
      lat: _dOrNull(d, ['latitude', 'lat']),
      lng: _dOrNull(d, ['longitude', 'lng']),
      city: _sOrNull(d, ['city']),
      township: _sOrNull(d, ['township']),
      village: _sOrNull(d, ['village']),
      photoUrl: _extractRowMediaUrl(d),
      logoFileId: _firstMediaFileId(d, ['logoId', 'logoIds', 'imageIds']),
      status: _sOrNull(d, ['status']),
    );
  }

  factory Shop.fromSnapshotJson(Map<String, dynamic> d) {
    return Shop(
      id: _s(d, ['id', r'$id']),
      name: _s(d, ['name']),
      ownerName: _sOrNull(d, ['ownerName']),
      address: _sOrNull(d, ['address']),
      phone: _sOrNull(d, ['phone']),
      lat: _dOrNull(d, ['lat']),
      lng: _dOrNull(d, ['lng']),
      city: _sOrNull(d, ['city']),
      township: _sOrNull(d, ['township']),
      village: _sOrNull(d, ['village']),
      photoUrl: _sOrNull(d, ['photoUrl']),
      logoFileId: _sOrNull(d, ['logoFileId']),
      status: _sOrNull(d, ['status']),
    );
  }

  Map<String, dynamic> toSnapshotJson() => {
    'id': id,
    'name': name,
    'ownerName': ownerName,
    'address': address,
    'phone': phone,
    'lat': lat,
    'lng': lng,
    'city': city,
    'township': township,
    'village': village,
    'photoUrl': photoUrl,
    'logoFileId': logoFileId,
    'status': status,
  };

  String get displayAddress {
    final parts = [
      village,
      township,
      city,
    ].where((p) => p != null && p.isNotEmpty).toList();
    if (parts.isEmpty) return address ?? '';
    return parts.join(', ');
  }
}

dynamic _decodeJsonContainer(dynamic value) {
  if (value is! String) return value;
  final trimmed = value.trim();
  if ((trimmed.startsWith('[') && trimmed.endsWith(']')) ||
      (trimmed.startsWith('{') && trimmed.endsWith('}'))) {
    try {
      return jsonDecode(trimmed);
    } catch (_) {}
  }
  return value;
}

String? _fileIdFromValue(dynamic value) {
  final decoded = _decodeJsonContainer(value);
  if (decoded is String) {
    final trimmed = decoded.trim();
    if (trimmed.isEmpty) return null;
    // Tolerate comma-separated lists if a media field was stored as text.
    if (trimmed.contains(',')) {
      for (final part in trimmed.split(',')) {
        final candidate = part.trim();
        if (candidate.isNotEmpty) return candidate;
      }
      return null;
    }
    return trimmed;
  }
  if (decoded is List) {
    for (final item in decoded) {
      final id = _fileIdFromValue(item);
      if (id != null) return id;
    }
    return null;
  }
  if (decoded is Map) {
    for (final key in const [r'$id', 'id', 'fileId', 'file_id']) {
      if (decoded[key] != null) {
        final id = _fileIdFromValue(decoded[key]);
        if (id != null) return id;
      }
    }
  }
  return null;
}

String? _firstMediaFileId(Map<String, dynamic> d, List<String> keys) {
  for (final key in keys) {
    final id = _fileIdFromValue(d[key]);
    if (id != null) return id;
  }
  return null;
}

String? _extractRowMediaUrl(Map<String, dynamic> d) {
  const tokens = [
    'photo',
    'image',
    'img',
    'pic',
    'cover',
    'thumb',
    'banner',
    'logo',
    'avatar',
    'file',
  ];
  for (final entry in d.entries) {
    final k = entry.key.toLowerCase();
    if (k.startsWith(r'$')) continue;
    if (!tokens.any(k.contains)) continue;
    final raw = _coerceMediaString(entry.value);
    final resolved = _resolveShopPhotoUrl(raw);
    if (resolved != null) return resolved;
  }
  return null;
}

String? _coerceMediaString(dynamic v) {
  if (v == null) return null;
  v = _decodeJsonContainer(v);
  if (v is String) return v.trim().isEmpty ? null : v.trim();
  if (v is List && v.isNotEmpty) return _coerceMediaString(v.first);
  if (v is Map) {
    for (final key in [
      'url',
      'href',
      'src',
      'photoUrl',
      'imageUrl',
      '\$id',
      'id',
    ]) {
      if (v[key] != null) {
        final s = _coerceMediaString(v[key]);
        if (s != null) return s;
      }
    }
  }
  return null;
}

String? _resolveShopPhotoUrl(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final val = raw.trim();
  if (val.startsWith('http://') || val.startsWith('https://')) return val;
  if (AppwriteConfig.shopsBucketId.isEmpty) return null;
  return '${AppwriteConfig.endpoint}/storage/buckets/${AppwriteConfig.shopsBucketId}/files/$val/view?project=${AppwriteConfig.projectId}';
}

class KnowledgeDoc {
  final String id;
  final String title;
  final String? englishName;
  final String content;
  final String? treatment;
  final String? prevention;
  final List<String> symptoms;
  final List<String> productRecommendations;
  final List<String> affectedCrops;

  KnowledgeDoc({
    required this.id,
    required this.title,
    this.englishName,
    required this.content,
    this.treatment,
    this.prevention,
    this.symptoms = const [],
    this.productRecommendations = const [],
    this.affectedCrops = const [],
  });

  factory KnowledgeDoc.fromRow(Map<String, dynamic> d, String id) {
    final burmese = _sOrNull(d, ['burmeseName']);
    final name = _sOrNull(d, ['name']);
    return KnowledgeDoc(
      id: id,
      title: burmese ?? name ?? '',
      englishName: burmese != null ? name : null,
      content: _s(d, ['treatment', 'description', 'causes']),
      treatment: _sOrNull(d, ['treatment']),
      prevention: _sOrNull(d, ['prevention']),
      symptoms: _list(d, ['symptoms']),
      productRecommendations: _list(d, ['productRecommendations']),
      affectedCrops: _list(d, ['affectedCrops']),
    );
  }
}

class DiseaseDataService {
  DiseaseDataService(this._tables);
  final TablesDB _tables;

  Future<KnowledgeDoc?> getOneKnowledgeReference() async {
    try {
      final rows = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: kKnowledgeTableId,
        queries: [Query.limit(1)],
      );
      if (rows.rows.isEmpty) return null;
      final row = rows.rows.first;
      return KnowledgeDoc.fromRow(row.data, row.$id);
    } catch (_) {
      return null;
    }
  }

  /// Find matching products for the disease.
  /// If nothing matches by name/category, returns ALL available products
  /// (so the farmer still sees what's in stock at nearby shops).
  Future<List<Product>> findProducts(
    String disease, {
    KnowledgeDoc? knowledge,
    String? suggestedMedicationText,
  }) async {
    final lower = disease.trim().toLowerCase();

    List<Product> all = [];
    try {
      final res = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: kProductsTableId,
        queries: [Query.limit(200)],
      );
      all = res.rows.map((r) => Product.fromRow(r.data, r.$id)).toList();
    } catch (e) {
      return const [];
    }
    if (all.isEmpty) return const [];

    // 1. explicit recommendations from knowledge doc
    if (knowledge != null && knowledge.productRecommendations.isNotEmpty) {
      final wanted = knowledge.productRecommendations
          .map((e) => e.toLowerCase())
          .toList();
      final byId = all
          .where((p) => wanted.contains(p.id.toLowerCase()))
          .toList();
      if (byId.isNotEmpty) return byId;
      final byName = all.where((p) {
        final n = p.name.toLowerCase();
        return wanted.any((w) => n.contains(w) || w.contains(n));
      }).toList();
      if (byName.isNotEmpty) return byName;
    }

    // 2. direct disease-text match
    if (lower.isNotEmpty) {
      final direct = all.where((p) {
        final hay =
            [p.name, p.description, p.category, p.categoryId, p.searchText]
                .where((e) => e != null && e.toString().isNotEmpty)
                .join(' ')
                .toLowerCase();
        return hay.contains(lower);
      }).toList();
      if (direct.isNotEmpty) return direct;
    }

    // 3. match against AI-suggested medication text
    if (suggestedMedicationText != null && suggestedMedicationText.isNotEmpty) {
      final medLower = suggestedMedicationText.toLowerCase();
      final byMed = all.where((p) {
        final hay = '${p.name} ${p.description ?? ''} ${p.searchText ?? ''}'
            .toLowerCase();
        for (final word in medLower.split(RegExp(r'\s+'))) {
          if (word.length >= 4 && hay.contains(word)) return true;
        }
        return false;
      }).toList();
      if (byMed.isNotEmpty) return byMed;
    }

    // 4. FALLBACK: no match — return everything available so the farmer
    //    can still browse & order. All products belong to shops, grouped later.
    return all;
  }

  /// Resolve shops for the product shopIds. FK is products.shopId → shops.$id.
  Future<Map<String, Shop>> loadShopsByIds(Iterable<String> ids) async {
    final idSet = ids.where((e) => e.isNotEmpty).toSet();
    if (idSet.isEmpty) return {};
    final result = <String, Shop>{};

    // Try direct getRow for each id (simple & reliable for small sets)
    for (final id in idSet) {
      try {
        final row = await _tables.getRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: kShopTableId,
          rowId: id,
        );
        result[id] = Shop.fromRow(row.data, row.$id);
      } catch (_) {}
    }

    // If some still missing, try batch list
    if (result.length < idSet.length) {
      try {
        final res = await _tables.listRows(
          databaseId: AppwriteConfig.databaseId,
          tableId: kShopTableId,
          queries: [Query.limit(200)],
        );
        for (final r in res.rows) {
          if (idSet.contains(r.$id)) {
            result[r.$id] = Shop.fromRow(r.data, r.$id);
          }
        }
      } catch (_) {}
    }

    return result;
  }

  Future<List<(Shop, List<Product>)>> groupByShop(
    List<Product> products,
    FarmLocation location,
  ) async {
    // ALWAYS fetch every shop from the DB — no filtering at all.
    List<Shop> allShops = [];
    try {
      final res = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: kShopTableId,
        queries: [Query.limit(200)],
      );
      allShops = res.rows.map((r) => Shop.fromRow(r.data, r.$id)).toList();
    } catch (e) {
      return const [];
    }
    if (allShops.isEmpty) {
      return const [];
    }

    // Group products by shopId FK (products.shopId → shops.$id)
    final grouped = <String, List<Product>>{};
    for (final p in products) {
      final sid = p.shopId;
      if (sid == null || sid.isEmpty) continue;
      grouped.putIfAbsent(sid, () => []).add(p);
    }
    // Show ALL shops; attach products where FK matches, else empty list
    final entries = <(Shop, List<Product>)>[];
    for (final shop in allShops) {
      entries.add((shop, grouped[shop.id] ?? const <Product>[]));
    }
    return entries;
  }

  Future<List<Shop>> fetchAllShops() async {
    try {
      final res = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: kShopTableId,
        queries: [Query.limit(200)],
      );
      final shops = res.rows.map((r) => Shop.fromRow(r.data, r.$id)).toList();
      return shops;
    } catch (e) {
      return const [];
    }
  }

  Future<List<Product>> fetchAllProducts() async {
    try {
      final res = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: kProductsTableId,
        queries: [Query.limit(200)],
      );
      final prods = res.rows
          .map((r) => Product.fromRow(r.data, r.$id))
          .toList();
      return prods;
    } catch (e) {
      return const [];
    }
  }

  /// Index-backed product query used by the catalog and scan suggestions.
  Future<List<Product>> loadActiveProducts() async {
    final res = await _tables.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: kProductsTableId,
      queries: [
        Query.equal('status', ['active']),
        Query.limit(200),
      ],
    );
    return res.rows
        .map((r) => Product.fromRow(r.data, r.$id))
        .where(
          (p) =>
              (p.status == null || p.status == 'active') &&
              (p.approvalStatus == null || p.approvalStatus == 'approved'),
        )
        .toList();
  }

  /// Index-backed shop query for verified agricultural shops.
  Future<List<Shop>> loadVerifiedShops() async {
    final res = await _tables.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: kShopTableId,
      queries: [
        Query.equal('status', ['verified']),
        Query.limit(200),
      ],
    );
    return res.rows
        .map((r) => Shop.fromRow(r.data, r.$id))
        .where((shop) => shop.status == null || shop.status == 'verified')
        .toList();
  }

  /// Rank real database products for a diagnosis. Products matching the
  /// knowledge base, disease/medication text, or inferred product category
  /// come first. If nothing matches, in-stock products are shown as a
  /// practical fallback so the farmer can still buy something useful.
  Future<List<SuggestedProduct>> suggestProductsForDetection(
    DiseaseDetection detection, {
    KnowledgeDoc? knowledge,
    List<KnowledgeSearchHit> knowledgeHits = const [],
  }) async {
    final products = await loadActiveProducts();
    final available = products.where((p) => p.available).toList();
    if (available.isEmpty) return const [];

    final knowledgeText = knowledgeHits
        .map(
          (hit) => [
            hit.document.title,
            hit.document.description ?? '',
            hit.snippet,
            hit.chunk.text,
          ].join(' '),
        )
        .join(' ')
        .toLowerCase();
    final knowledgeIngredients = <String>{
      for (final ingredient in kKnownMedicationIngredients)
        if (knowledgeText.contains(ingredient.toLowerCase())) ingredient,
    };

    final combined = [
      detection.plant,
      detection.disease,
      detection.treatment,
      detection.prevention,
      for (final m in detection.medications) ...[
        m.name,
        m.activeIngredient,
        m.dosage,
        m.note,
      ],
      knowledgeText,
    ].join(' ').toLowerCase();

    final tokens = <String>{
      for (final raw in [
        detection.disease,
        detection.plant,
        for (final m in detection.medications) ...[m.name, m.activeIngredient],
      ])
        ...raw
            .toLowerCase()
            .split(RegExp(r'[\s,;:()\[\]{}/\\\-–—•]+'))
            .map((e) => e.trim())
            .where((e) => e.length >= 3),
      for (final hit in knowledgeHits) ...hit.matchedTerms,
      ...knowledgeIngredients,
    };
    final hint = _categoryHintFor(combined);

    bool recommendedByKnowledge(Product p) {
      if (knowledge == null) return false;
      final name = p.name.toLowerCase();
      for (final rec in knowledge.productRecommendations) {
        final wanted = rec.trim().toLowerCase();
        if (wanted.isEmpty) continue;
        if (wanted == p.id.toLowerCase() ||
            wanted == name ||
            name.contains(wanted) ||
            wanted.contains(name)) {
          return true;
        }
      }
      return false;
    }

    int score(Product p) {
      var total = 0;
      final hay = [
        p.name,
        p.description ?? '',
        p.category ?? '',
        p.categoryId ?? '',
        p.searchText ?? '',
      ].join(' ').toLowerCase();
      if (recommendedByKnowledge(p)) total += 250;
      for (final ingredient in knowledgeIngredients) {
        if (hay.contains(ingredient)) total += 90;
      }
      if (hint != null && _matchesCategoryHint(p.category, hint)) {
        total += 120;
      }
      for (final token in tokens) {
        if (hay.contains(token)) {
          total += token.length >= 4 ? 60 : 45;
        }
      }
      if (p.isOrderable) total += 20;
      if ((p.shopId ?? '').isNotEmpty) total += 5;
      return total;
    }

    final scored = available.map((p) => (p, score(p))).toList();
    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      if (byScore != 0) return byScore;
      final inStock = (b.$1.isOrderable ? 1 : 0).compareTo(
        a.$1.isOrderable ? 1 : 0,
      );
      if (inStock != 0) return inStock;
      return a.$1.name.compareTo(b.$1.name);
    });

    final strong = scored.where((e) => e.$2 >= 60).toList();
    final matched = strong.isNotEmpty;
    final pool = matched
        ? strong
        : (scored.where((e) => e.$1.isOrderable).toList().isNotEmpty
              ? scored.where((e) => e.$1.isOrderable).toList()
              : scored);

    final selected = pool.take(6).map((e) => e.$1).toList();
    final shops = await loadShopsByIds(
      selected.map((p) => p.shopId ?? '').where((e) => e.isNotEmpty),
    );
    return [
      for (final product in selected)
        SuggestedProduct(
          product: product,
          shop: shops[product.shopId],
          matched: matched,
        ),
    ];
  }

  String? _categoryHintFor(String text) {
    bool hasAny(List<String> terms) => terms.any(text.contains);
    if (hasAny([
      'မှို',
      'ခြောက်',
      'အစက်',
      'အပြောက်',
      'ပွား',
      'သံချေး',
      'ဖား',
      'fung',
      'mildew',
      'blight',
      'blast',
      'rust',
      'spot',
    ])) {
      return 'မှိုသတ်ဆေး';
    }
    if (hasAny([
      'ပိုး',
      'လှေး',
      'ယင်',
      'မွှား',
      'insect',
      'pest',
      'worm',
      'aphid',
      'thrip',
      'mite',
    ])) {
      return 'ပိုးသတ်ဆေး';
    }
    if (hasAny(['ပေါင်း', 'မြက်', 'weed', 'herbicide'])) {
      return 'ပေါင်းသတ်ဆေး';
    }
    if (hasAny([
      'အာဟာရ',
      'ဓာတ်',
      'မြေဩဇာ',
      'ရွက်ဝါ',
      'fertilizer',
      'nutrient',
      'urea',
      'npk',
      'yellow',
    ])) {
      return 'ဓာတ်မြေဩဇာ';
    }
    if (hasAny(['အားဆေး', 'ရွက်ဖျန်း', 'tonic', 'booster'])) {
      return 'ရွက်ဖျန်းအားဆေး';
    }
    return null;
  }

  bool _matchesCategoryHint(String? category, String hint) {
    final normalized = _normalizedLabel(category);
    if (normalized.isEmpty) return false;
    if (normalized == hint) return true;
    return switch (hint) {
      'မှိုသတ်ဆေး' => normalized.contains('မှိုသတ်'),
      'ပိုးသတ်ဆေး' => normalized.contains('ပိုးသတ်'),
      'ပေါင်းသတ်ဆေး' => normalized.contains('ပေါင်းသတ်'),
      'ဓာတ်မြေဩဇာ' => normalized.contains('မြေဩဇာ'),
      'ရွက်ဖျန်းအားဆေး' =>
        normalized.contains('အားဆေး') || normalized.contains('ရွက်ဖျန်း'),
      _ => false,
    };
  }
}

class SuggestedProduct {
  const SuggestedProduct({
    required this.product,
    required this.shop,
    required this.matched,
  });

  final Product product;
  final Shop? shop;
  final bool matched;

  factory SuggestedProduct.fromSnapshotJson(Map<String, dynamic> json) {
    final rawProduct = json['product'];
    final product = rawProduct is Map
        ? Product.fromSnapshotJson(Map<String, dynamic>.from(rawProduct))
        : Product(id: '', name: '');
    final rawShop = json['shop'];
    final shop = rawShop is Map
        ? Shop.fromSnapshotJson(Map<String, dynamic>.from(rawShop))
        : null;
    return SuggestedProduct(
      product: product,
      shop: shop,
      matched: json['matched'] == true,
    );
  }

  Map<String, dynamic> toSnapshotJson() => {
    'product': product.toSnapshotJson(),
    'shop': shop?.toSnapshotJson(),
    'matched': matched,
  };
}

final diseaseDataServiceProvider = Provider<DiseaseDataService>((ref) {
  return DiseaseDataService(ref.watch(appwriteTablesDbProvider));
});
