import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';

import '../helpers/fake_tables_db.dart';

DiseaseDetection _detection({
  String plant = 'Paddy',
  String disease = 'Rice Blast',
}) {
  return DiseaseDetection(
    plant: plant,
    isHealthy: false,
    disease: disease,
    confidence: 0.92,
    symptoms: const ['Brown lesions'],
    treatment: '',
    prevention: '',
    medications: const [],
    model: 'test-model',
    rawResponse: '',
    createdAt: DateTime.utc(2026, 12, 27),
  );
}

KnowledgeSearchHit _hit({
  String title = 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
  String chunkText =
      'Apply Mancozeb 80% WP fungicide at the first sign of rice blast.',
  String? snippet,
  List<String> matchedTerms = const ['blast', 'rice'],
}) {
  final document = KnowledgeDocumentInfo(
    id: 'doc_rice',
    title: title,
    category: 'disease',
    cropType: 'စပါး',
    language: 'my',
    source: 'Department of Agriculture',
    author: 'Extension team',
    version: 1,
  );
  return KnowledgeSearchHit(
    document: document,
    chunk: KnowledgeChunk(
      id: 'chunk_1',
      documentId: document.id,
      position: 0,
      text: chunkText,
      embedding: const [],
    ),
    score: 0.95,
    snippet: snippet ?? chunkText,
    matchedTerms: matchedTerms,
  );
}

FakeTablesDB _seedCatalog() {
  final fake = FakeTablesDB()
    ..seedRow('shops', 'shop-1', {'name': 'Taungoo Agro', 'status': 'verified'})
    ..seedRow('products', 'p-manco', {
      'name': 'Mancozeb 80 WP',
      'category': 'မှိုသတ်ဆေး',
      'price': 5000,
      'stock': 10,
      'unit': 'pack',
      'shopId': 'shop-1',
      'available': true,
      'status': 'active',
    })
    ..seedRow('products', 'p-weed', {
      'name': 'Weed Clear',
      'category': 'ပေါင်းသတ်ဆေး',
      'price': 4000,
      'stock': 10,
      'unit': 'bottle',
      'shopId': 'shop-1',
      'available': true,
      'status': 'active',
    })
    ..seedRow('products', 'p-insect', {
      'name': 'Insect Guard',
      'category': 'ပိုးသတ်ဆေး',
      'price': 4500,
      'stock': 10,
      'unit': 'bottle',
      'shopId': 'shop-1',
      'available': true,
      'status': 'active',
    })
    ..seedRow('products', 'p-fert', {
      'name': 'Urea',
      'category': 'ဓာတ်မြေဩဇာ',
      'price': 3000,
      'stock': 10,
      'unit': 'bag',
      'shopId': 'shop-1',
      'available': true,
      'status': 'active',
    });
  return fake;
}

void main() {
  test(
    'knowledge hits steer category hints and ingredient product boosts',
    () async {
      final service = DiseaseDataService(_seedCatalog());
      final hit = _hit();

      final suggestions = await service.suggestProductsForDetection(
        _detection(),
        knowledgeHits: [hit],
      );

      expect(suggestions, isNotEmpty);
      expect(suggestions.first.product.id, 'p-manco');
      expect(suggestions.first.matched, isTrue);
      expect(suggestions.first.shop?.name, 'Taungoo Agro');
      expect(suggestions.map((s) => s.product.id), ['p-manco']);
    },
  );

  test(
    'Burmese knowledge text drives the category hint without English terms',
    () async {
      final service = DiseaseDataService(_seedCatalog());
      final hit = _hit(
        title: 'စပါးဂုတ်ကျိုးရောဂါ',
        chunkText: 'မှိုသတ်ဆေးကို အညွှန်းအတိုင်း ဖျန်းပါ။',
        matchedTerms: const [],
      );

      final suggestions = await service.suggestProductsForDetection(
        _detection(plant: 'စပါး', disease: 'စပါးဂုတ်ကျိုးရောဂါ'),
        knowledgeHits: [hit],
      );

      expect(suggestions, isNotEmpty);
      expect(suggestions.first.product.id, 'p-manco');
      expect(suggestions.first.matched, isTrue);
    },
  );

  test(
    'legacy KnowledgeDoc product recommendations still rank first',
    () async {
      final service = DiseaseDataService(_seedCatalog());
      final legacy = KnowledgeDoc(
        id: 'legacy',
        title: 'Legacy reference',
        content: '',
        productRecommendations: const ['p-insect'],
      );

      final suggestions = await service.suggestProductsForDetection(
        _detection(plant: 'Other', disease: 'Mystery condition'),
        knowledge: legacy,
      );

      expect(suggestions, isNotEmpty);
      expect(suggestions.first.product.id, 'p-insect');
      expect(suggestions.first.matched, isTrue);
      expect(suggestions.map((s) => s.product.id), ['p-insect']);
    },
  );
}
