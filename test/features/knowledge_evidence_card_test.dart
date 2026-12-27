import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_search.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';

KnowledgeSearchHit _hit() {
  const document = KnowledgeDocumentInfo(
    id: 'doc_rice',
    title: 'စပါးဂုတ်ကျိုးရောဂါ (rice blast)',
    category: 'disease',
    cropType: 'စပါး',
    language: 'my',
    source: 'Department of Agriculture',
    author: 'Extension team',
    version: 1,
  );
  const chunk = KnowledgeChunk(
    id: 'chunk_1',
    documentId: 'doc_rice',
    position: 0,
    text:
        'Apply Mancozeb 80% WP fungicide at the first sign of rice blast. '
        'Avoid excess nitrogen.',
    embedding: [],
  );
  return const KnowledgeSearchHit(
    document: document,
    chunk: chunk,
    score: 0.96,
    snippet:
        'Apply Mancozeb 80% WP fungicide at the first sign of rice blast. '
        'Avoid excess nitrogen.',
    matchedTerms: ['blast'],
  );
}

Future<void> _pumpCard(
  WidgetTester tester,
  Widget card, {
  bool dark = false,
  bool settle = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: card,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  testWidgets('renders grounded guidance, citations and offline badge', (
    tester,
  ) async {
    final hit = _hit();
    final guidance = buildRagMedicationGuidance([hit]);
    expect(guidance, isNotEmpty);

    await _pumpCard(
      tester,
      KnowledgeEvidenceCard(
        loading: false,
        result: KnowledgeSearchResult(
          query: 'rice blast',
          hits: [hit],
          version: 14,
          fromCache: true,
        ),
        guidance: guidance,
      ),
    );
    expect(tester.takeException(), isNull);

    expect(find.text('Knowledge base guidance'), findsOneWidget);
    expect(find.text('Offline library'), findsOneWidget);
    expect(find.text('Medication & treatment guidance'), findsOneWidget);
    expect(find.text('mancozeb'), findsOneWidget);
    expect(find.textContaining('Apply Mancozeb'), findsWidgets);
    expect(
      find.textContaining(
        'စပါးဂုတ်ကျိုးရောဂါ (rice blast) · Department of Agriculture',
      ),
      findsOneWidget,
    );
    expect(find.text('Sources from the knowledge library'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('knowledge_hit_doc_rice')),
      findsOneWidget,
    );
    expect(find.textContaining('Department of Agriculture'), findsWidgets);
    expect(
      find.textContaining('Always follow the product label'),
      findsOneWidget,
    );
  });

  testWidgets('renders guidance card cleanly in dark theme', (tester) async {
    final hit = _hit();
    final guidance = buildRagMedicationGuidance([hit]);

    await _pumpCard(
      tester,
      KnowledgeEvidenceCard(
        loading: false,
        result: KnowledgeSearchResult(query: 'rice blast', hits: [hit]),
        guidance: guidance,
      ),
      dark: true,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Medication & treatment guidance'), findsOneWidget);
    expect(find.text('Offline library'), findsNothing);
    expect(
      find.byKey(const ValueKey('knowledge_hit_doc_rice')),
      findsOneWidget,
    );
  });

  testWidgets('shows a searching state while knowledge is loading', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      const KnowledgeEvidenceCard(loading: true, result: null, guidance: []),
      settle: false,
    );

    expect(find.text('Searching published knowledge…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Sources from the knowledge library'), findsNothing);
  });

  testWidgets('shows an empty state when no published guidance matches', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      const KnowledgeEvidenceCard(
        loading: false,
        result: KnowledgeSearchResult(
          query: 'unknown',
          hits: [],
          version: 3,
          fromCache: true,
        ),
        guidance: [],
      ),
    );

    expect(
      find.text('No matching published guidance was found for this result.'),
      findsOneWidget,
    );
    expect(find.text('Medication & treatment guidance'), findsNothing);
    expect(find.text('Sources from the knowledge library'), findsNothing);
  });
}
