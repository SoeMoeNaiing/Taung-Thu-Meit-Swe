/// Models returned by the public `agrilink-api` Function routes.
///
/// Kept independent of Appwrite SDK row types so they can be cached offline,
/// parsed from JSON and unit-tested without a live backend.
library;

import 'dart:convert';

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double? _asDoubleOrNull(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

String? _asStringOrNull(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

String _asString(dynamic value) => value?.toString() ?? '';

DateTime? _asDateTimeOrNull(dynamic value) {
  final text = _asStringOrNull(value);
  if (text == null) return null;
  return DateTime.tryParse(text);
}

List<String> _asStringList(dynamic value) {
  if (value == null) return const [];
  if (value is List) {
    return value
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList(growable: false);
        }
      } catch (_) {}
    }
    return trimmed
        .split(RegExp(r'[,;\n]'))
        .map((e) => e.trim().replaceAll(RegExp(r'''^["'\s]+|["'\s]+$'''), ''))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }
  return const [];
}

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.category,
    this.townships = const [],
    this.publishAt,
    this.expiresAt,
    this.authorId,
  });

  final String id;
  final String title;
  final String body;
  final String? category;

  /// Empty means the announcement applies to every township.
  final List<String> townships;
  final DateTime? publishAt;
  final DateTime? expiresAt;
  final String? authorId;

  bool isActiveAt(DateTime now) {
    final utc = now.toUtc();
    final publish = publishAt?.toUtc();
    final expires = expiresAt?.toUtc();
    if (publish != null && publish.isAfter(utc)) return false;
    if (expires != null && !expires.isAfter(utc)) return false;
    return true;
  }

  /// Whether this announcement is relevant for the given farm place names
  /// and ids (town id, names, region names). Unscoped announcements match.
  bool matchesLocation(Iterable<String> candidates) {
    if (townships.isEmpty) return true;
    final wanted = townships.map(_normalize).where((e) => e.isNotEmpty).toSet();
    if (wanted.isEmpty ||
        wanted.contains('all') ||
        wanted.contains('everywhere')) {
      return true;
    }
    for (final candidate in candidates) {
      final normalized = _normalize(candidate);
      if (normalized.isEmpty) continue;
      if (wanted.contains(normalized)) return true;
      for (final scope in wanted) {
        if (scope.length < 2) continue;
        if (normalized.contains(scope) || scope.contains(normalized)) {
          return true;
        }
      }
    }
    return false;
  }

  factory Announcement.fromRow(Map<String, dynamic> row) {
    return Announcement(
      id: _asString(row[r'$id'] ?? row['id']),
      title: _asString(row['title']),
      body: _asString(row['body']),
      category: _asStringOrNull(row['category']),
      townships: _asStringList(row['townships']),
      publishAt: _asDateTimeOrNull(row['publishAt']),
      expiresAt: _asDateTimeOrNull(row['expiresAt']),
      authorId: _asStringOrNull(row['authorId']),
    );
  }

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: _asString(json['id'] ?? json[r'$id']),
      title: _asString(json['title']),
      body: _asString(json['body']),
      category: _asStringOrNull(json['category']),
      townships: _asStringList(json['townships']),
      publishAt: _asDateTimeOrNull(json['publishAt']),
      expiresAt: _asDateTimeOrNull(json['expiresAt']),
      authorId: _asStringOrNull(json['authorId']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'category': category,
    'townships': townships,
    'publishAt': publishAt?.toUtc().toIso8601String(),
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
    'authorId': authorId,
  };
}

class KnowledgeManifest {
  const KnowledgeManifest({
    required this.version,
    this.diseaseVersion,
    required this.embeddingModel,
    required this.dimensions,
    this.onnxModel,
    this.vectorBackend,
    this.queryPrefix = 'query: ',
    this.passagePrefix = 'passage: ',
  });

  final int version;
  final String? diseaseVersion;
  final String embeddingModel;
  final int dimensions;
  final String? onnxModel;
  final String? vectorBackend;
  final String queryPrefix;
  final String passagePrefix;

  factory KnowledgeManifest.fromJson(Map<String, dynamic> json) {
    return KnowledgeManifest(
      version: _asInt(json['version']),
      diseaseVersion: _asStringOrNull(json['diseaseVersion']),
      embeddingModel: _asString(json['embeddingModel']),
      dimensions: _asInt(json['dimensions'], fallback: 384),
      onnxModel: _asStringOrNull(json['onnxModel']),
      vectorBackend: _asStringOrNull(json['vectorBackend']),
      queryPrefix: _asStringOrNull(json['queryPrefix']) ?? 'query: ',
      passagePrefix: _asStringOrNull(json['passagePrefix']) ?? 'passage: ',
    );
  }
}

class KnowledgeChange {
  const KnowledgeChange({
    required this.id,
    required this.documentId,
    required this.documentVersion,
    required this.action,
    required this.version,
    this.runId,
    this.publishedAt,
  });

  final String id;
  final String documentId;
  final int documentVersion;
  final String action;

  /// Monotonic publication sync version (called `syncVersion` in some
  /// deployments and `$sequence` in earlier ones).
  final int version;
  final String? runId;
  final DateTime? publishedAt;

  factory KnowledgeChange.fromRow(Map<String, dynamic> row) {
    final rawVersion =
        row['version'] ?? row['syncVersion'] ?? row[r'$sequence'] ?? 0;
    return KnowledgeChange(
      id: _asString(row[r'$id'] ?? row['id']),
      documentId: _asString(row['documentId']),
      documentVersion: _asInt(row['documentVersion'], fallback: 1),
      action: _asString(row['action']),
      version: _asInt(rawVersion),
      runId: _asStringOrNull(row['runId']),
      publishedAt: _asDateTimeOrNull(row['publishedAt']),
    );
  }
}

class KnowledgeChangesPage {
  const KnowledgeChangesPage({
    required this.rows,
    required this.next,
    required this.hasMore,
  });

  final List<KnowledgeChange> rows;
  final int next;
  final bool hasMore;

  factory KnowledgeChangesPage.fromJson(
    Map<String, dynamic> json, {
    int fallbackAfter = 0,
  }) {
    final rawRows = json['rows'];
    final rows = rawRows is List
        ? rawRows
              .whereType<Map>()
              .map((e) => KnowledgeChange.fromRow(Map<String, dynamic>.from(e)))
              .toList(growable: false)
        : const <KnowledgeChange>[];
    final next = _asInt(
      json['next'],
      fallback: rows.isEmpty ? fallbackAfter : rows.last.version,
    );
    return KnowledgeChangesPage(
      rows: rows,
      next: next,
      hasMore: json['hasMore'] == true,
    );
  }
}

class KnowledgeDocumentInfo {
  const KnowledgeDocumentInfo({
    required this.id,
    required this.title,
    required this.category,
    this.cropType,
    this.language,
    this.source,
    this.author,
    this.description,
    this.version = 1,
    this.contentHash,
    this.processingRunId,
  });

  final String id;
  final String title;
  final String category;
  final String? cropType;
  final String? language;
  final String? source;
  final String? author;
  final String? description;
  final int version;
  final String? contentHash;
  final String? processingRunId;

  factory KnowledgeDocumentInfo.fromJson(Map<String, dynamic> json) {
    return KnowledgeDocumentInfo(
      id: _asString(json[r'$id'] ?? json['id']),
      title: _asString(json['title']),
      category: _asString(json['category']),
      cropType: _asStringOrNull(json['cropType']),
      language: _asStringOrNull(json['language']),
      source: _asStringOrNull(json['source']),
      author: _asStringOrNull(json['author']),
      description: _asStringOrNull(json['description']),
      version: _asInt(json['version'], fallback: 1),
      contentHash: _asStringOrNull(json['contentHash']),
      processingRunId: _asStringOrNull(json['processingRunId']),
    );
  }

  Map<String, dynamic> toJson() => {
    r'$id': id,
    'title': title,
    'category': category,
    'cropType': cropType,
    'language': language,
    'source': source,
    'author': author,
    'description': description,
    'version': version,
    'contentHash': contentHash,
    'processingRunId': processingRunId,
  };
}

class KnowledgeChunk {
  const KnowledgeChunk({
    required this.id,
    required this.documentId,
    required this.position,
    required this.text,
    required this.embedding,
    this.documentVersion = 1,
    this.runId,
    this.language,
    this.cropType,
    this.category,
    this.source,
  });

  final String id;
  final String documentId;
  final int position;
  final String text;
  final List<double> embedding;
  final int documentVersion;
  final String? runId;
  final String? language;
  final String? cropType;
  final String? category;
  final String? source;

  factory KnowledgeChunk.fromRow(Map<String, dynamic> row) {
    final embedding = <double>[];
    final raw = row['embedding'];
    if (raw is List) {
      for (final value in raw) {
        final number = _asDoubleOrNull(value);
        if (number != null) embedding.add(number);
      }
    }
    return KnowledgeChunk(
      id: _asString(row[r'$id'] ?? row['id']),
      documentId: _asString(row['documentId']),
      position: _asInt(row['position']),
      text: _asString(row['text']),
      embedding: embedding,
      documentVersion: _asInt(row['documentVersion'], fallback: 1),
      runId: _asStringOrNull(row['runId']),
      language: _asStringOrNull(row['language']),
      cropType: _asStringOrNull(row['cropType']),
      category: _asStringOrNull(row['category']),
      source: _asStringOrNull(row['source']),
    );
  }

  /// Serialises the chunk for offline caching. Embeddings are omitted by
  /// default because cached lexical retrieval only needs the text payload.
  Map<String, dynamic> toJson({bool includeEmbedding = false}) => {
    r'$id': id,
    'documentId': documentId,
    'position': position,
    'text': text,
    if (includeEmbedding) 'embedding': embedding,
    'documentVersion': documentVersion,
    'runId': runId,
    'language': language,
    'cropType': cropType,
    'category': category,
    'source': source,
  };
}

class PublicKnowledgeDocument {
  const PublicKnowledgeDocument({
    required this.document,
    required this.chunks,
    this.nextCursor,
  });

  final KnowledgeDocumentInfo document;
  final List<KnowledgeChunk> chunks;
  final String? nextCursor;

  factory PublicKnowledgeDocument.fromJson(Map<String, dynamic> json) {
    final rawDocument = json['document'];
    final rawChunks = json['chunks'];
    final document = rawDocument is Map
        ? KnowledgeDocumentInfo.fromJson(Map<String, dynamic>.from(rawDocument))
        : const KnowledgeDocumentInfo(id: '', title: '', category: '');
    final chunks = rawChunks is List
        ? rawChunks
              .whereType<Map>()
              .map((e) => KnowledgeChunk.fromRow(Map<String, dynamic>.from(e)))
              .toList(growable: false)
        : const <KnowledgeChunk>[];
    return PublicKnowledgeDocument(
      document: document,
      chunks: chunks,
      nextCursor: _asStringOrNull(json['next']),
    );
  }

  Map<String, dynamic> toJson() => {
    'document': document.toJson(),
    'chunks': [for (final chunk in chunks) chunk.toJson()],
    'next': nextCursor,
  };
}

/// One ranked evidence excerpt returned by the public knowledge search route.
class KnowledgeSearchHit {
  const KnowledgeSearchHit({
    required this.document,
    required this.chunk,
    required this.score,
    required this.snippet,
    this.matchedTerms = const [],
  });

  final KnowledgeDocumentInfo document;
  final KnowledgeChunk chunk;
  final double score;
  final String snippet;
  final List<String> matchedTerms;

  factory KnowledgeSearchHit.fromJson(Map<String, dynamic> json) {
    final rawDocument = json['document'];
    final rawChunk = json['chunk'];
    final document = rawDocument is Map
        ? KnowledgeDocumentInfo.fromJson(Map<String, dynamic>.from(rawDocument))
        : const KnowledgeDocumentInfo(id: '', title: '', category: '');
    final chunk = rawChunk is Map
        ? KnowledgeChunk.fromRow(Map<String, dynamic>.from(rawChunk))
        : KnowledgeChunk(
            id: _asString(json['chunkId']),
            documentId: document.id,
            position: _asInt(json['position']),
            text: _asString(json['text']),
            embedding: const [],
          );
    final snippet = _asStringOrNull(json['snippet']) ?? chunk.text;
    return KnowledgeSearchHit(
      document: document,
      chunk: chunk,
      score: _asDoubleOrNull(json['score']) ?? 0,
      snippet: snippet,
      matchedTerms: _asStringList(json['matchedTerms']),
    );
  }

  Map<String, dynamic> toJson() => {
    'document': document.toJson(),
    'chunk': chunk.toJson(),
    'score': score,
    'snippet': snippet,
    'matchedTerms': matchedTerms,
  };
}

/// Result of a knowledge search, either from the live API or local cache.
class KnowledgeSearchResult {
  const KnowledgeSearchResult({
    required this.query,
    required this.hits,
    this.version = 0,
    this.fromCache = false,
  });

  final String query;
  final List<KnowledgeSearchHit> hits;
  final int version;
  final bool fromCache;

  bool get isEmpty => hits.isEmpty;

  factory KnowledgeSearchResult.fromJson(
    Map<String, dynamic> json, {
    String fallbackQuery = '',
    bool fromCache = false,
  }) {
    final rawRows = json['rows'];
    final hits = rawRows is List
        ? rawRows
              .whereType<Map>()
              .map(
                (e) =>
                    KnowledgeSearchHit.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(growable: false)
        : const <KnowledgeSearchHit>[];
    return KnowledgeSearchResult(
      query: _asStringOrNull(json['query']) ?? fallbackQuery,
      hits: hits,
      version: _asInt(json['version']),
      fromCache: fromCache,
    );
  }

  KnowledgeSearchResult asCached() => KnowledgeSearchResult(
    query: query,
    hits: hits,
    version: version,
    fromCache: true,
  );
}

class TrackedStatus {
  const TrackedStatus({
    required this.id,
    required this.status,
    this.reference,
    this.submittedAt,
    this.officerComments,
    this.rejectionReason,
    this.total,
    this.updatedAt,
  });

  final String id;
  final String status;
  final String? reference;
  final DateTime? submittedAt;
  final String? officerComments;
  final String? rejectionReason;
  final double? total;
  final DateTime? updatedAt;

  factory TrackedStatus.fromJson(Map<String, dynamic> json) {
    return TrackedStatus(
      id: _asString(json[r'$id'] ?? json['id']),
      status: _asString(json['status']),
      reference: _asStringOrNull(json['reference']),
      submittedAt: _asDateTimeOrNull(json['submittedAt']),
      officerComments: _asStringOrNull(json['officerComments']),
      rejectionReason: _asStringOrNull(json['rejectionReason']),
      total: _asDoubleOrNull(json['total']),
      updatedAt: _asDateTimeOrNull(json[r'$updatedAt']),
    );
  }
}

class SubmittedReport {
  const SubmittedReport({required this.reportId, required this.trackingToken});

  final String reportId;
  final String trackingToken;

  factory SubmittedReport.fromJson(Map<String, dynamic> json) {
    return SubmittedReport(
      reportId: _asString(json['reportId']),
      trackingToken: _asString(json['trackingToken']),
    );
  }
}

class ReportImage {
  const ReportImage({required this.name, required this.base64Content});

  final String name;
  final String base64Content;
}

String _normalize(String value) => value.trim().toLowerCase();
