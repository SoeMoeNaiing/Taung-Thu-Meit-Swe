/// Local lexical retrieval and RAG helpers for published knowledge documents.
///
/// Mirrors the server-side `knowledge_search.mjs` scoring so the medication
/// advice and citations keep working offline from the cached knowledge bundle.
library;

import 'package:characters/characters.dart';

import '../backend/public_api_models.dart';

final RegExp _invisibleChars = RegExp(r'[\u200B-\u200D\u2060\uFEFF\u00AD]');
final RegExp _nonKnowledgeChars = RegExp(
  r'[^a-z0-9\u1000-\u1049\u104C-\u109F\uAA60-\uAA7F\uA9E0-\uA9FF]+',
);
final RegExp _pageMarkers = RegExp(
  r'--\s*\d+\s+of\s+\d+\s*--',
  caseSensitive: false,
);
final RegExp _myanmarDigits = RegExp(r'[\u1040-\u1049]');

const Set<String> _stopwords = {
  'the',
  'and',
  'with',
  'for',
  'of',
  'in',
  'on',
  'to',
  'a',
  'an',
  'is',
  'are',
  'how',
  'what',
  'when',
  'from',
  'this',
  'that',
  'or',
  'by',
  'at',
  'as',
  'be',
  'it',
  'its',
  'into',
  'than',
  'then',
  'also',
  'can',
  'do',
  'does',
  'not',
};

const Map<String, List<String>> _cropAliases = {
  'rice': ['စပါး', 'paddy'],
  'paddy': ['စပါး', 'rice'],
  'စပါး': ['rice', 'paddy'],
  'sesame': ['နှမ်း'],
  'နှမ်း': ['sesame'],
  'peanut': ['မြေပဲ', 'groundnut'],
  'groundnut': ['မြေပဲ', 'peanut'],
  'မြေပဲ': ['peanut', 'groundnut'],
  'mungbean': ['မတ်ပဲ', 'ပဲတီစိမ်း', 'mung'],
  'mung': ['မတ်ပဲ', 'ပဲတီစိမ်း', 'mungbean'],
  'မတ်ပဲ': ['mungbean', 'mung', 'ပဲတီစိမ်း'],
  'ပဲတီစိမ်း': ['mungbean', 'mung', 'မတ်ပဲ'],
  'all': ['အားလုံး', 'everywhere'],
  'အားလုံး': ['all', 'everywhere'],
};

class _QueryAlias {
  const _QueryAlias(this.pattern, this.aliases);
  final RegExp pattern;
  final List<String> aliases;
}

final List<_QueryAlias> _queryAliases = [
  _QueryAlias(RegExp(r'rice blast'), const ['စပါးဂုတ်ကျိုး']),
  _QueryAlias(RegExp(r'\bblast\b'), const ['ဂုတ်ကျိုး']),
  _QueryAlias(RegExp(r'powdery mildew'), const ['ဖားဥမှို']),
  _QueryAlias(RegExp(r'downy mildew|\bmildew\b'), const ['မှို']),
  _QueryAlias(RegExp(r'stem rot|charcoal rot|stemrot'), const ['ရိုးမဲ']),
  _QueryAlias(RegExp(r'\brust\b'), const ['သံချေး']),
  _QueryAlias(RegExp(r'pod borer|podborer'), const [
    'သီးလုံးဖောက်ပိုး',
    'ဖောက်ပိုး',
  ]),
  _QueryAlias(RegExp(r'\baphids?\b'), const ['ပျပိုး']),
  _QueryAlias(RegExp(r'\bthrips?i?\b'), const ['လှေး']),
  _QueryAlias(RegExp(r'el ni[nñ]o|elnino'), const ['အယ်လ်နီညို']),
];

/// Normalises Myanmar/Latin text for resilient lexical retrieval.
String normalizeKnowledgeText(String? value) {
  if (value == null || value.isEmpty) return '';
  final normalized = value
      .replaceAll(_invisibleChars, '')
      .replaceAllMapped(
        _myanmarDigits,
        (match) => '${match.group(0)!.codeUnitAt(0) - 0x1040}',
      )
      .replaceAll('ñ', 'n')
      .toLowerCase();
  return normalized.replaceAll(_nonKnowledgeChars, ' ').trim();
}

String compactKnowledgeText(String? value) =>
    normalizeKnowledgeText(value).replaceAll(RegExp(r'\s+'), '');

Set<String> _ngrams(String text, int size) {
  final set = <String>{};
  if (text.isEmpty) return set;
  if (text.length < size) {
    set.add(text);
    return set;
  }
  for (var i = 0; i <= text.length - size; i++) {
    set.add(text.substring(i, i + size));
  }
  return set;
}

double _containment(Set<String> source, Set<String> target) {
  if (source.isEmpty) return 0;
  var hits = 0;
  for (final gram in source) {
    if (target.contains(gram)) hits++;
  }
  return hits / source.length;
}

double _similarity(String queryCompact, String targetCompact) {
  if (queryCompact.isEmpty || targetCompact.isEmpty) return 0;
  if (targetCompact.contains(queryCompact)) return 1;
  if (queryCompact.contains(targetCompact) &&
      targetCompact.length >= 6 &&
      targetCompact.length / queryCompact.length >= 0.5) {
    return 0.72 + 0.28 * (targetCompact.length / queryCompact.length);
  }
  final bigrams = _containment(
    _ngrams(queryCompact, 2),
    _ngrams(targetCompact, 2),
  );
  final trigrams = _containment(
    _ngrams(queryCompact, 3),
    _ngrams(targetCompact, 3),
  );
  return 0.35 * bigrams + 0.65 * trigrams;
}

List<String> _cropTerms(String value) {
  final normalized = normalizeKnowledgeText(value);
  if (normalized.isEmpty) return const [];
  final terms = <String>{compactKnowledgeText(normalized)};
  for (final alias in _cropAliases[normalized] ?? const <String>[]) {
    final compact = compactKnowledgeText(alias);
    if (compact.isNotEmpty) terms.add(compact);
  }
  for (final part in normalized.split(RegExp(r'\s+'))) {
    final compact = compactKnowledgeText(part);
    if (compact.length >= 2) {
      terms.add(compact);
      for (final alias in _cropAliases[part] ?? const <String>[]) {
        final aliasCompact = compactKnowledgeText(alias);
        if (aliasCompact.isNotEmpty) terms.add(aliasCompact);
      }
    }
  }
  return terms.toList(growable: false);
}

bool _cropMatches(KnowledgeDocumentInfo document, String crop) {
  final wanted = _cropTerms(crop);
  if (wanted.isEmpty) return true;
  final actual = compactKnowledgeText(document.cropType);
  if (actual.isEmpty) return false;
  final broad = compactKnowledgeText('အားလုံး');
  if (actual == 'all' || actual == 'everywhere' || actual == broad) {
    return false;
  }
  final actualParts = normalizeKnowledgeText(document.cropType)
      .split(RegExp(r'\s+'))
      .map(compactKnowledgeText)
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
  for (final term in wanted) {
    if (actual.contains(term) || term.contains(actual)) return true;
    for (final part in actualParts) {
      if (part.contains(term) || term.contains(part)) return true;
    }
  }
  return false;
}

bool _isBroadCrop(KnowledgeDocumentInfo document) {
  final actual = compactKnowledgeText(document.cropType);
  return actual.isEmpty ||
      actual == 'all' ||
      actual == 'everywhere' ||
      actual == compactKnowledgeText('အားလုံး');
}

String cleanKnowledgeChunkText(String? value) {
  return (value ?? '')
      .replaceAll(_pageMarkers, ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\s*\n\s*'), '\n')
      .trim();
}

/// Returns [value] limited to at most [maxGraphemes] user-perceived characters
/// so Myanmar combining marks and stacked consonants are never split.
String truncateKnowledgeGraphemes(
  String value,
  int maxGraphemes, {
  String ellipsis = '…',
}) {
  if (maxGraphemes <= 0) return '';
  final graphemes = value.characters;
  if (graphemes.length <= maxGraphemes) return value;
  return '${graphemes.take(maxGraphemes)}$ellipsis';
}

final RegExp _spaceBeforeMyanmarMark = RegExp(r'\s[\u102B-\u103E]');
final RegExp _brokenMyanmarMarkRun = RegExp(
  r'[\u102B\u102C]{2,}|[\u102D\u102E]{2,}|[\u103A]{2,}|[\u103A][\u102B\u102C]',
);

/// Conservative detector for the broken Myanmar Unicode seen in older
/// knowledge chunks (for example `စပ ါးခင်ါးမ ာါးတွင်`). Valid Unicode Burmese
/// never places whitespace before a dependent sign or stacks these vowel
/// signs/asat twice.
bool hasCorruptedKnowledgeText(String? value) {
  final text = value ?? '';
  if (text.isEmpty) return false;
  return _spaceBeforeMyanmarMark.hasMatch(text) ||
      _brokenMyanmarMarkRun.hasMatch(text);
}

bool isReadableKnowledgeText(String? value) =>
    !hasCorruptedKnowledgeText(value);

String _makeSnippet(String text, List<String> queryTokens, {int max = 300}) {
  final cleaned = cleanKnowledgeChunkText(text).replaceAll(RegExp(r'\s+'), ' ');
  final graphemes = cleaned.characters;
  if (graphemes.length <= max) return cleaned;
  final lower = cleaned.toLowerCase();
  var start = 0;
  for (final token in queryTokens) {
    final index = lower.indexOf(token.toLowerCase());
    if (index >= 0) {
      final safeIndex = index.clamp(0, cleaned.length);
      final prefixGraphemes = cleaned.substring(0, safeIndex).characters.length;
      start = prefixGraphemes - (max ~/ 3);
      if (start < 0) start = 0;
      break;
    }
  }
  final maxStart = graphemes.length - max;
  if (start > maxStart) start = maxStart < 0 ? 0 : maxStart;
  final slice = graphemes.skip(start).take(max).toString().trim();
  return '${start > 0 ? '…' : ''}$slice${start + max < graphemes.length ? '…' : ''}';
}

List<String> _queryTokensOf(String query) {
  final normalized = normalizeKnowledgeText(query);
  if (normalized.isEmpty) return const [];
  return normalized
      .split(RegExp(r'\s+'))
      .where((token) => token.length >= 2 && !_stopwords.contains(token))
      .toSet()
      .toList(growable: false);
}

List<String> _queryVariants(String query) {
  final normalized = normalizeKnowledgeText(query);
  final variants = <String>{normalized};
  for (final alias in _queryAliases) {
    if (alias.pattern.hasMatch(normalized)) {
      for (final value in alias.aliases) {
        final normalizedAlias = normalizeKnowledgeText(value);
        if (normalizedAlias.isNotEmpty) variants.add(normalizedAlias);
      }
    }
  }
  variants.remove('');
  return variants.toList(growable: false);
}

class _VariantScore {
  const _VariantScore({
    required this.score,
    required this.matchedTerms,
    required this.titleSim,
  });
  final double score;
  final List<String> matchedTerms;
  final double titleSim;
}

_VariantScore _scoreVariant({
  required String queryCompact,
  required List<String> tokens,
  required String titleCompact,
  required String textCompact,
  required String exactTarget,
}) {
  final matchedTerms = <String>[];
  var matchedWeight = 0.0;
  var totalWeight = 0.0;
  for (final token in tokens) {
    final compact = compactKnowledgeText(token);
    if (compact.isEmpty) continue;
    final weight = (compact.length / 3).clamp(1.0, 4.0);
    totalWeight += weight;
    if (exactTarget.contains(compact)) {
      matchedTerms.add(token);
      matchedWeight += weight;
    }
  }
  final tokenCoverage = totalWeight > 0 ? matchedWeight / totalWeight : 0.0;
  final titleSim = _similarity(queryCompact, titleCompact);
  final chunkSim = _similarity(queryCompact, textCompact);
  final exactPhrase =
      queryCompact.length >= 2 &&
      (titleCompact.contains(queryCompact) ||
          textCompact.contains(queryCompact));
  var score = 0.0;
  if (queryCompact.isNotEmpty) {
    score += 0.42 * (titleSim > chunkSim * 0.86 ? titleSim : chunkSim * 0.86);
    score += 0.24 * tokenCoverage;
    if (exactPhrase) score += 0.2;
    if (titleSim >= 0.82) score += 0.14;
    if (titleSim < 0.18 && chunkSim < 0.22 && tokenCoverage < 0.5) {
      score *= 0.45;
    }
    if (matchedTerms.isEmpty && chunkSim < 0.18 && titleSim < 0.58) {
      score = 0;
    }
  } else {
    score = 0.35;
  }
  return _VariantScore(
    score: score,
    matchedTerms: matchedTerms,
    titleSim: titleSim,
  );
}

class _ChunkScore {
  const _ChunkScore({required this.score, required this.matchedTerms});
  final double score;
  final List<String> matchedTerms;
}

_ChunkScore _scoreChunk({
  required String query,
  required KnowledgeDocumentInfo document,
  required KnowledgeChunk chunk,
}) {
  final titleCompact = compactKnowledgeText(
    [
      document.title,
      document.description,
    ].whereType<String>().where((e) => e.trim().isNotEmpty).join(' '),
  );
  final metaCompact = compactKnowledgeText(
    [
      document.category,
      document.cropType,
      document.source,
    ].whereType<String>().where((e) => e.trim().isNotEmpty).join(' '),
  );
  final textCompact = compactKnowledgeText(chunk.text);
  final fullCompact = '$titleCompact$textCompact$metaCompact';

  var bestScore = 0.0;
  var bestMatched = const <String>[];
  final allMatched = <String>{};
  final variants = _queryVariants(query);
  for (final variant in variants) {
    final result = _scoreVariant(
      queryCompact: compactKnowledgeText(variant),
      tokens: _queryTokensOf(variant),
      titleCompact: titleCompact,
      textCompact: textCompact,
      exactTarget: fullCompact,
    );
    allMatched.addAll(result.matchedTerms);
    if (result.score > bestScore) {
      bestScore = result.score;
      bestMatched = result.matchedTerms;
    }
  }
  var score = bestScore;
  if (score == 0 && variants.isEmpty) score = 1;
  final guidanceText = '$titleCompact$textCompact';
  if (score > 0 &&
      RegExp(
        r'ကာကွယ်|ကု\s*သ|နှိမ်နင်း|treatment|control|prevent|apply|spray|fungicide|insecticide',
      ).hasMatch(guidanceText)) {
    score += 0.04;
  }
  return _ChunkScore(
    score: score,
    matchedTerms: allMatched.isNotEmpty
        ? allMatched.toList(growable: false)
        : bestMatched,
  );
}

/// Searches cached published documents with the same lexical scoring used by
/// the live Function. Returns at most [limit] document-level evidence hits.
List<KnowledgeSearchHit> searchCachedKnowledge({
  required Iterable<PublicKnowledgeDocument> documents,
  String query = '',
  String? cropType,
  String? category,
  int limit = 5,
}) {
  final trimmedQuery = normalizeKnowledgeText(query);
  final crop = normalizeKnowledgeText(cropType);
  final wantedCategory = normalizeKnowledgeText(category);
  final boundedLimit = limit.clamp(1, 10);
  final docs = documents
      .where((entry) => entry.document.id.isNotEmpty)
      .where(
        (entry) =>
            wantedCategory.isEmpty ||
            normalizeKnowledgeText(entry.document.category)
                .contains(wantedCategory),
      )
      .toList(growable: false);
  if (docs.isEmpty) return const [];

  final bestByDocument = <String, _RankedChunk>{};
  for (final entry in docs) {
    final document = entry.document;
    for (final chunk in entry.chunks) {
      if (document.processingRunId != null &&
          chunk.runId != null &&
          chunk.runId != document.processingRunId) {
        continue;
      }
      if (chunk.text.trim().isEmpty) continue;
      if (hasCorruptedKnowledgeText(chunk.text)) continue;
      final cropHit = crop.isNotEmpty ? _cropMatches(document, crop) : false;
      if (crop.isNotEmpty && !cropHit && !_isBroadCrop(document)) continue;

      final scored = _scoreChunk(
        query: trimmedQuery,
        document: document,
        chunk: chunk,
      );
      if (scored.score <= 0) continue;
      var finalScore = scored.score;
      if (crop.isNotEmpty && cropHit) finalScore += 0.22;
      if (crop.isNotEmpty && !cropHit && _isBroadCrop(document)) {
        finalScore -= 0.12;
      }
      final clamped = double.parse(
        finalScore.clamp(0.0, 1.0).toStringAsFixed(4),
      );
      if (clamped < 0.4) continue;
      final previous = bestByDocument[document.id];
      if (previous == null || clamped > previous.score) {
        bestByDocument[document.id] = _RankedChunk(
          document: document,
          chunk: chunk,
          score: clamped,
          matchedTerms: scored.matchedTerms,
        );
      }
    }
  }
  if (bestByDocument.isEmpty) return const [];
  final ranked = bestByDocument.values.toList()
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.document.id.compareTo(b.document.id);
    });
  final topScore = ranked.first.score;
  final cutoff = (topScore * 0.62) > 0.18 ? topScore * 0.62 : 0.18;
  final selected = ranked
      .where((entry) => entry.score >= cutoff)
      .take(boundedLimit)
      .toList(growable: false);
  final tokens = <String>{
    for (final variant in _queryVariants(trimmedQuery))
      ..._queryTokensOf(variant),
  }.toList(growable: false);
  return [
    for (final entry in selected)
      KnowledgeSearchHit(
        document: entry.document,
        chunk: entry.chunk,
        score: entry.score,
        snippet: _makeSnippet(entry.chunk.text, tokens),
        matchedTerms: entry.matchedTerms,
      ),
  ];
}

class _RankedChunk {
  const _RankedChunk({
    required this.document,
    required this.chunk,
    required this.score,
    required this.matchedTerms,
  });
  final KnowledgeDocumentInfo document;
  final KnowledgeChunk chunk;
  final double score;
  final List<String> matchedTerms;
}

/// Known active ingredients that may appear in knowledge-base guidance.
const List<String> kKnownMedicationIngredients = [
  'carbendazim',
  'mancozeb',
  'tricyclazole',
  'propiconazole',
  'hexaconazole',
  'tebuconazole',
  'azoxystrobin',
  'metalaxyl',
  'difenoconazole',
  'imidacloprid',
  'cypermethrin',
  'lambda-cyhalothrin',
  'abamectin',
  'chlorantraniliprole',
  'spinosad',
  'emamectin benzoate',
  'diafenthiuron',
  'pymetrozine',
  'buprofezin',
  'fipronil',
  'glyphosate',
  'ကာဘန်ဒါဇင်',
  'မန်ကိုဇက်',
  'ထရိုင်ဆိုက်ကလာဇိုး',
  'ပရိုပီကိုနာဇိုး',
];

/// One grounded medication/treatment guidance excerpt extracted from retrieved
/// knowledge chunks, with a citation back to the published document.
class RagMedicationGuidance {
  const RagMedicationGuidance({
    required this.detail,
    required this.sourceTitle,
    required this.documentId,
    required this.chunkId,
    this.ingredient,
    this.source,
    this.score = 0,
  });

  final String? ingredient;
  final String detail;
  final String sourceTitle;
  final String? source;
  final String documentId;
  final String chunkId;
  final double score;

  factory RagMedicationGuidance.fromJson(Map<String, dynamic> json) {
    final rawIngredient = json['ingredient'];
    final ingredient = rawIngredient?.toString().trim() ?? '';
    final rawSource = json['source'];
    final source = rawSource?.toString().trim() ?? '';
    final rawScore = json['score'];
    return RagMedicationGuidance(
      ingredient: ingredient.isEmpty ? null : ingredient,
      detail: json['detail']?.toString() ?? '',
      sourceTitle: json['sourceTitle']?.toString() ?? '',
      source: source.isEmpty ? null : source,
      documentId: json['documentId']?.toString() ?? '',
      chunkId: json['chunkId']?.toString() ?? '',
      score: rawScore is num
          ? rawScore.toDouble()
          : double.tryParse(rawScore?.toString() ?? '') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'ingredient': ingredient,
    'detail': detail,
    'sourceTitle': sourceTitle,
    'source': source,
    'documentId': documentId,
    'chunkId': chunkId,
    'score': score,
  };
}

final RegExp _treatmentKeyword = RegExp(
  r'ဆေး|မှိုသတ်|ပိုးသတ်|ကာကွယ်|နှိမ်နင်း|ကု\s*သ|spray|apply|fungicide|insecticide|pesticide|treatment|control|dose|dosage|active ingredient',
  caseSensitive: false,
);
final RegExp _headingOnly = RegExp(
  r'^(ကာကွယ်ကုသ\s*နည်း|ကာကွယ်ကု\s*နည်း|ကာကွယ်နှိမ်နင်းခြင်း|ကာကွယ်နည်း|ကုသနည်း|treatment|control|prevention)\s*$',
  caseSensitive: false,
);

/// Extracts medication/treatment guidance sentences from retrieved knowledge
/// hits. Specific active ingredients are surfaced first, followed by grounded
/// treatment/prevention excerpts. Never invents a drug name that is not in the
/// retrieved text.
List<RagMedicationGuidance> buildRagMedicationGuidance(
  List<KnowledgeSearchHit> hits, {
  int limit = 3,
}) {
  if (hits.isEmpty || limit <= 0) return const [];
  final results = <RagMedicationGuidance>[];
  final seen = <String>{};

  bool addGuidance({
    String? ingredient,
    required String detail,
    required KnowledgeSearchHit hit,
  }) {
    final cleaned = cleanKnowledgeChunkText(detail)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length < 8) return false;
    final key = compactKnowledgeText(cleaned).toLowerCase();
    if (key.isEmpty || !seen.add(key)) return false;
    results.add(
      RagMedicationGuidance(
        ingredient: ingredient,
        detail: truncateKnowledgeGraphemes(cleaned, 217),
        sourceTitle: hit.document.title,
        source: hit.document.source,
        documentId: hit.document.id,
        chunkId: hit.chunk.id,
        score: hit.score,
      ),
    );
    return results.length >= limit;
  }

  for (final hit in hits) {
    if (hasCorruptedKnowledgeText(hit.snippet) ||
        hasCorruptedKnowledgeText(hit.chunk.text)) {
      continue;
    }
    final rawText = '${hit.snippet}\n${hit.chunk.text}';
    final lower = rawText.toLowerCase();
    final sentences = rawText
        .split(RegExp(r'[\n။•]+'))
        .map(
          (line) =>
              cleanKnowledgeChunkText(line)
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim(),
        )
        .where((line) => line.length >= 8)
        .toList(growable: false);

    for (final ingredient in kKnownMedicationIngredients) {
      if (!lower.contains(ingredient.toLowerCase())) continue;
      String? detail;
      for (final sentence in sentences) {
        if (sentence.toLowerCase().contains(ingredient.toLowerCase())) {
          detail = sentence;
          break;
        }
      }
      detail ??= hit.snippet;
      if (addGuidance(ingredient: ingredient, detail: detail, hit: hit)) {
        return results;
      }
    }

    for (final sentence in sentences) {
      if (!_treatmentKeyword.hasMatch(sentence)) continue;
      if (_headingOnly.hasMatch(sentence)) continue;
      if (addGuidance(detail: sentence, hit: hit)) return results;
    }

    // If the retrieved text has no explicit prescription wording, surface a
    // concise grounded excerpt so the UI can still cite the evidence.
    if (results.length < limit && hit.snippet.isNotEmpty) {
      if (addGuidance(detail: hit.snippet, hit: hit)) return results;
    }
  }
  return results;
}
