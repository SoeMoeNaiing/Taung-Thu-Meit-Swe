import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_search.dart';

PublicKnowledgeDocument _doc({
  required String id,
  required String title,
  required String cropType,
  required List<KnowledgeChunk> chunks,
  String category = 'disease',
  String? description,
  String? source = 'Department of Agriculture',
  String? author,
  String? processingRunId,
  int version = 1,
}) {
  return PublicKnowledgeDocument(
    document: KnowledgeDocumentInfo(
      id: id,
      title: title,
      category: category,
      cropType: cropType,
      language: 'my',
      source: source,
      author: author,
      description: description,
      version: version,
      processingRunId: processingRunId,
    ),
    chunks: chunks,
  );
}

KnowledgeChunk _chunk(
  String id,
  String documentId,
  String text, {
  int position = 0,
  String? runId,
  int documentVersion = 1,
}) {
  return KnowledgeChunk(
    id: id,
    documentId: documentId,
    position: position,
    text: text,
    embedding: const [],
    documentVersion: documentVersion,
    runId: runId,
  );
}

void main() {
  final riceBlast = _doc(
    id: 'doc_rice',
    title: 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
    cropType: 'စပါး',
    processingRunId: 'run-rice',
    chunks: [
      _chunk(
        'rice_1',
        'doc_rice',
        'စပါးဂုတ်ကျိုးရောဂါသည် စပါးခင်းတွင် အဖြစ်များသည်။ ရောဂါကျရောက်ပါက '
            'မန်ကိုဇက် မှိုသတ်ဆေးကို အညွှန်းအတိုင်း ဖျန်းပါ။',
        runId: 'run-rice',
      ),
    ],
  );
  final mungbean = _doc(
    id: 'doc_mung',
    title: 'မတ်ပဲ ပဲတီစိမ်း ဖားဥမှိုရောဂါ',
    cropType: 'မတ်ပဲ ပဲတီစိမ်း',
    chunks: [
      _chunk(
        'mung_1',
        'doc_mung',
        'ဖားဥမှိုရောဂါကို ကာကွယ်ရန် မှိုသတ်ဆေးကို အပင်ပွင့်ချိန်တွင် ဖျန်းပါ။ '
            'ရောဂါလက္ခဏာများ မတွေ့မီ ကာကွယ်ခြင်းသည် ပိုထိရောက်သည်။',
      ),
    ],
  );
  final peanutRust = _doc(
    id: 'doc_peanut',
    title: 'မြေပဲသံချေးရောဂါ',
    cropType: 'မြေပဲ',
    chunks: [
      _chunk(
        'peanut_1',
        'doc_peanut',
        'မြေပဲသံချေးရောဂါသည် အရွက်တွင် သံချေးရောင်အစက်များ ဖြစ်စေသည်။ '
            'Propiconazole မှိုသတ်ဆေးကို အသုံးပြုနိုင်သည်။',
      ),
    ],
  );
  final broadClimate = _doc(
    id: 'doc_climate',
    title: 'စူပါအယ်လ်နီညို ရာသီဥတုတွင် တောင်သူများ ကြိုတင်ပြင်ဆင်သင့်သည့် အချက်များ',
    cropType: 'အားလုံး',
    category: 'သဘာ၀ဘေးအန္တရာယ်',
    chunks: [
      _chunk(
        'climate_1',
        'doc_climate',
        'အယ်လ်နီညိုကာလတွင် ရေရှားပါးနိုင်သဖြင့် မိုးရေကို စုဆောင်းပါ။',
      ),
    ],
  );
  final documents = [riceBlast, mungbean, peanutRust, broadClimate];

  test('normalizeKnowledgeText handles Unicode, digits and punctuation', () {
    expect(
      normalizeKnowledgeText('  စပါး\u200B ၁၂\u200D ရောဂါ!  '),
      'စပါး 12 ရောဂါ',
    );
    expect(
      normalizeKnowledgeText('Rice-Blast (El Niño)'),
      'rice blast el nino',
    );
    expect(compactKnowledgeText('စပါး ဂုတ်ကျိုး'), 'စပါးဂုတ်ကျိုး');
    expect(normalizeKnowledgeText(null), '');
  });

  test('English detector labels match Burmese docs with crop aliases', () {
    final riceHits = searchCachedKnowledge(
      documents: documents,
      query: 'Rice Blast',
      cropType: 'Rice',
    );
    expect(riceHits, isNotEmpty);
    expect(riceHits.first.document.id, 'doc_rice');
    expect(riceHits.first.chunk.id, 'rice_1');
    expect(riceHits.first.score, greaterThan(0.8));
    expect(riceHits.first.snippet, isNotEmpty);

    final mungHits = searchCachedKnowledge(
      documents: documents,
      query: 'powdery mildew',
      cropType: 'mungbean',
    );
    expect(mungHits.map((h) => h.document.id), contains('doc_mung'));
    expect(mungHits.first.document.id, 'doc_mung');

    final peanutHits = searchCachedKnowledge(
      documents: documents,
      query: 'rust',
      cropType: 'groundnut',
    );
    expect(peanutHits.first.document.id, 'doc_peanut');
  });

  test('crop mismatch and unknown noise stay out of results', () {
    final mismatched = searchCachedKnowledge(
      documents: documents,
      query: 'rice blast',
      cropType: 'မြေပဲ',
    );
    expect(mismatched.map((h) => h.document.id), isNot(contains('doc_rice')));

    final noise = searchCachedKnowledge(
      documents: documents,
      query: 'unknown nonsense xyz',
      cropType: 'စပါး',
    );
    expect(noise, isEmpty);
  });

  test('crop-only browse returns relevant docs and filters category', () {
    final peanutDocs = searchCachedKnowledge(
      documents: documents,
      cropType: 'မြေပဲ',
    );
    expect(peanutDocs.map((h) => h.document.id), contains('doc_peanut'));

    final climateOnly = searchCachedKnowledge(
      documents: documents,
      query: 'El Nino',
      category: 'သဘာ၀ဘေးအန္တရာယ်',
    );
    expect(climateOnly.first.document.id, 'doc_climate');

    final diseaseOnly = searchCachedKnowledge(
      documents: documents,
      query: 'El Nino',
      category: 'disease',
    );
    expect(diseaseOnly, isEmpty);
  });

  test('stale processing run chunks are ignored', () {
    final stale = _doc(
      id: 'doc_rice',
      title: 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
      cropType: 'စပါး',
      processingRunId: 'new-run',
      chunks: [
        _chunk(
          'stale_chunk',
          'doc_rice',
          'စပါးဂုတ်ကျိုးရောဂါ မှိုသတ်ဆေး',
          runId: 'old-run',
        ),
      ],
    );
    final hits = searchCachedKnowledge(
      documents: [stale],
      query: 'စပါးဂုတ်ကျိုးရောဂါ',
    );
    expect(hits, isEmpty);
  });

  test('guidance surfaces known ingredients and citations from excerpts', () {
    final hits = searchCachedKnowledge(
      documents: documents,
      query: 'rice blast',
      cropType: 'စပါး',
    );
    final guidance = buildRagMedicationGuidance(hits);

    expect(guidance, isNotEmpty);
    final item = guidance.first;
    expect(item.ingredient, 'မန်ကိုဇက်');
    expect(item.detail, contains('မှိုသတ်ဆေး'));
    expect(item.sourceTitle, contains('စပါးဂုတ်ကျိုးရောဂါ'));
    expect(item.source, 'Department of Agriculture');
    expect(item.documentId, 'doc_rice');
    expect(item.chunkId, 'rice_1');
  });

  test('guidance never invents drug names missing from the hit', () {
    final hit = KnowledgeSearchHit(
      document: riceBlast.document,
      chunk: _chunk(
        'c1',
        'doc_rice',
        'ရောဂါကျရောက်ပါက မှိုသတ်ဆေးကို အညွှန်းအတိုင်း ဖျန်းပါ။',
      ),
      score: 0.9,
      snippet: 'ရောဂါကျရောက်ပါက မှိုသတ်ဆေးကို အညွှန်းအတိုင်း ဖျန်းပါ။',
    );
    final guidance = buildRagMedicationGuidance([hit]);

    expect(guidance, hasLength(1));
    expect(guidance.single.ingredient, isNull);
    expect(guidance.single.detail, contains('မှိုသတ်ဆေး'));
    for (final ingredient in kKnownMedicationIngredients) {
      expect(guidance.single.detail.toLowerCase(), isNot(contains(ingredient)));
    }
  });

  test('guidance skips heading-only lines and respects limit', () {
    final hit = KnowledgeSearchHit(
      document: riceBlast.document,
      chunk: _chunk(
        'c2',
        'doc_rice',
        'ကာကွယ်ကုသနည်း\nမှိုသတ်ဆေးကို ပထမ အကြိမ် ဖျန်းပါ။\nမှိုသတ်ဆေးကို ဒုတိယ အကြိမ် ဖျန်းပါ။\nမှိုသတ်ဆေးကို တတိယ အကြိမ် ဖျန်းပါ။',
      ),
      score: 0.9,
      snippet: 'ကာကွယ်ကုသနည်း',
    );
    final guidance = buildRagMedicationGuidance([hit], limit: 2);
    expect(guidance, hasLength(2));
    expect(guidance.any((g) => g.detail == 'ကာကွယ်ကုသနည်း'), isFalse);
  });

  test('guidance truncates long excerpts and dedupes repeated lines', () {
    final longLine = 'Apply fungicide ${'very carefully ' * 30}at dusk.';
    final hit = KnowledgeSearchHit(
      document: peanutRust.document,
      chunk: _chunk('c3', 'doc_peanut', '$longLine\n$longLine'),
      score: 0.8,
      snippet: longLine,
    );
    final guidance = buildRagMedicationGuidance([hit], limit: 3);
    expect(guidance, isNotEmpty);
    expect(guidance.first.detail.length, lessThanOrEqualTo(220));
    expect(guidance.first.detail, endsWith('…'));
    expect(
      guidance.map((g) => g.detail).toSet().length,
      guidance.length,
      reason: 'duplicate excerpts should be collapsed',
    );
  });
}
