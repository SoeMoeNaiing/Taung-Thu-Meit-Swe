import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_search.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_record_details.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

const String _savedSnippet =
    'Apply Mancozeb 80% WP fungicide at the first sign of leaf spot.';

KnowledgeSearchHit _savedHit() {
  return const KnowledgeSearchHit(
    document: KnowledgeDocumentInfo(
      id: 'doc_saved',
      title: 'Leaf spot guide',
      category: 'disease',
      cropType: 'Rice',
      language: 'en',
      source: 'Department of Agriculture',
      author: 'Extension team',
      version: 1,
    ),
    chunk: KnowledgeChunk(
      id: 'chunk_saved',
      documentId: 'doc_saved',
      position: 0,
      text: _savedSnippet,
      embedding: [],
    ),
    score: 0.94,
    snippet: _savedSnippet,
    matchedTerms: ['leaf', 'spot'],
  );
}

ScanRecordDetails _savedDetails() {
  final hit = _savedHit();
  return ScanRecordDetails(
    knowledge: KnowledgeSearchResult(
      query: 'Leaf spot',
      hits: [hit],
      version: 4,
      fromCache: true,
    ),
    guidance: buildRagMedicationGuidance([hit]),
    suggestions: [
      SuggestedProduct(
        product: Product(
          id: 'product-1',
          name: 'Fungicide Plus',
          category: 'Fungicide',
          price: 12000,
          stock: 4,
          unit: 'bottle',
          shopId: 'shop-1',
          available: true,
        ),
        shop: Shop(
          id: 'shop-1',
          name: 'Taungoo Agro',
          township: 'Taungoo',
          lat: 18.94,
          lng: 96.43,
          status: 'verified',
        ),
        matched: true,
      ),
    ],
  );
}

void main() {
  final result = DiseaseDetection.fromModelJson(
    {
      'plant': 'Rice',
      'isHealthy': false,
      'disease': 'Leaf spot',
      'confidence': 0.81,
      'symptoms': ['Spots'],
      'treatment': 'Recorded advice',
      'prevention': 'Prevention text',
    },
    model: 'test',
    rawResponse: '',
  );
  test(
    'Photo and results survive picker cleanup and are isolated by farmer',
    () async {
      final dir = await Directory.systemTemp.createTemp('scan_history_');
      addTearDown(() => dir.delete(recursive: true));
      final photo = await File('${dir.path}/picked.jpg')
          .writeAsBytes([10, 11, 12]);
      await ScanHistory(root: dir).save('a', result, photo);
      await photo.delete();
      final history = ScanHistory(root: dir);
      expect(await history.read('b'), isEmpty);
      final scans = combineScans(await history.read('a'), [ScanRecord(result)]);
      expect(scans, hasLength(1));
      expect(scans.single.result.symptoms, ['Spots']);
      expect(scans.single.result.treatment, result.treatment);
      expect(await scans.single.photo!.readAsBytes(), [10, 11, 12]);
      await scans.single.photo!.delete();
      expect((await history.read('a')).single.photo, isNull);
    },
  );

  test('full scan details and raw response round-trip, update and stay legacy-safe', () async {
    final dir = await Directory.systemTemp.createTemp('scan_details_');
    addTearDown(() => dir.delete(recursive: true));
    final photo = await File('${dir.path}/picked.jpg').writeAsBytes([9, 8, 7]);
    const rawResponse = '{"plant":"Rice","disease":"Leaf spot"}';
    final savedResult = DiseaseDetection.fromModelJson(
      {
        'plant': 'Rice',
        'isHealthy': false,
        'disease': 'Leaf spot',
        'confidence': 0.81,
        'symptoms': ['Spots'],
        'treatment': 'Recorded advice',
        'prevention': 'Prevention text',
      },
      model: 'test',
      rawResponse: rawResponse,
    );
    final history = ScanHistory(root: dir);
    final details = _savedDetails();
    await history.save('farmer-details', savedResult, photo, details);

    var record = (await history.read('farmer-details')).single;
    expect(record.result.rawResponse, rawResponse);
    expect(record.details, isNotNull);
    expect(record.details!.knowledge?.query, 'Leaf spot');
    expect(record.details!.knowledge?.fromCache, isTrue);
    expect(
      record.details!.knowledge?.hits.single.document.title,
      'Leaf spot guide',
    );
    expect(record.details!.guidance.single.ingredient, 'mancozeb');
    final savedSuggestion = record.details!.suggestions!.single;
    expect(savedSuggestion.product.name, 'Fungicide Plus');
    expect(savedSuggestion.product.price, 12000);
    expect(savedSuggestion.product.stock, 4);
    expect(savedSuggestion.shop?.name, 'Taungoo Agro');
    expect(savedSuggestion.matched, isTrue);

    final updatedDetails = ScanRecordDetails(
      knowledge: details.knowledge,
      guidance: details.guidance,
      suggestions: [
        SuggestedProduct(
          product: Product(
            id: 'product-2',
            name: 'Garden Lime',
            price: 5000,
            stock: 2,
            unit: 'kg',
            shopId: 'shop-1',
            available: true,
          ),
          shop: details.suggestions!.single.shop,
          matched: false,
        ),
      ],
    );
    expect(
      await history.updateDetails(
        'farmer-details',
        savedResult.createdAt,
        updatedDetails,
      ),
      isTrue,
    );
    expect(
      await history.updateDetails(
        'other-farmer',
        savedResult.createdAt,
        details,
      ),
      isFalse,
    );
    record = (await history.read('farmer-details')).single;
    expect(record.result.rawResponse, rawResponse);
    expect(record.details?.suggestions?.single.product.name, 'Garden Lime');
    expect(record.details?.suggestions?.single.matched, isFalse);
    expect(await record.photo!.readAsBytes(), [9, 8, 7]);

    // Simulate a scan file saved before full details existed.
    final jsonFile = dir
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((file) => file.path.endsWith('.json'));
    final legacy =
        jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
    legacy.remove('recordDetails');
    legacy.remove('rawResponse');
    await jsonFile.writeAsString(jsonEncode(legacy));
    record = (await history.read('farmer-details')).single;
    expect(record.details, isNull);
    expect(record.result.rawResponse, '');
    expect(record.result.disease, 'Leaf spot');
    expect(record.result.treatment, 'Recorded advice');
    expect(await record.photo!.readAsBytes(), [9, 8, 7]);

    // A legacy local scan can borrow full details from its cloud row while
    // keeping the local photo and metadata.
    final combined = combineScans(
      [record],
      [ScanRecord(record.result, null, null, details)],
    );
    expect(combined, hasLength(1));
    expect(combined.single.photo, isNotNull);
    expect(combined.single.metadata, same(record.metadata));
    expect(combined.single.details?.knowledge?.query, 'Leaf spot');
    expect(
      combined.single.details?.suggestions?.single.product.name,
      'Fungicide Plus',
    );
  });
  testWidgets('pending scans show an offline pill and pending summary', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localScansProvider.overrideWith(
            (_) async => [
              ScanRecord(
                result,
                null,
                const ScanSyncMetadata(localKey: 'scan-1'),
              ),
            ],
          ),
          cloudScansProvider.overrideWith((_) async => const []),
          userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ObservationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    expect(find.textContaining('1 pending'), findsOneWidget);
    expect(find.text('Rice · Leaf spot'), findsOneWidget);

    final scroll = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );
    expect(scroll.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
    final sliverList = tester.widget<SliverList>(find.byType(SliverList).first);
    expect(
      (sliverList.delegate as SliverChildBuilderDelegate)
          .addAutomaticKeepAlives,
      isFalse,
    );
    final cardFinder = find
        .ancestor(
          of: find.text('Rice · Leaf spot'),
          matching: find.byType(FarmCard),
        )
        .first;
    final card = tester.widget<FarmCard>(cardFinder);
    expect(card.blur, 0);
    expect(card.glow, isFalse);
  });

  testWidgets('Scan history remains usable when cloud history is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localScansProvider.overrideWith((_) async => [ScanRecord(result)]),
          cloudScansProvider.overrideWith(
            (_) async => throw const SocketException('offline'),
          ),
          userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ObservationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rice · Leaf spot'), findsOneWidget);
    await tester.tap(find.text('Rice · Leaf spot'));
    await tester.pumpAndSettle();
    expect(find.text('Recorded advice'), findsOneWidget);
    expect(find.text('Prevention text'), findsOneWidget);

    // Legacy detection-only records stay readable without empty sections.
    expect(find.byType(KnowledgeEvidenceCard), findsNothing);
    expect(find.byType(SuggestionsSection), findsNothing);
  });

  testWidgets('Records detail shows full saved scan result at 360px', (
    tester,
  ) async {
    final details = _savedDetails();
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final locale in ['en', 'my']) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localScansProvider.overrideWith(
              (_) async => [ScanRecord(result, null, null, details)],
            ),
            cloudScansProvider.overrideWith((_) async => const []),
            userObservationsStreamProvider.overrideWith(
              (_) => Stream.value(const []),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(languageCode: locale),
            locale: Locale(locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const ObservationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Rice · Leaf spot'), findsOneWidget);

      await tester.tap(find.text('Rice · Leaf spot'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(locale == 'my' ? 'စစ်ဆေးမှုရလဒ်' : 'Scan result'),
        findsOneWidget,
      );
      expect(find.byType(DiseaseResultCard), findsOneWidget);
      expect(find.text('Recorded advice'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('knowledge_hit_doc_saved')),
        240,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(KnowledgeEvidenceCard), findsOneWidget);
      expect(find.text('Leaf spot guide'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Fungicide Plus'), 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SuggestionsSection), findsOneWidget);
      expect(find.text('Fungicide Plus'), findsOneWidget);
      expect(find.text('Taungoo Agro'), findsOneWidget);
      expect(find.text(locale == 'my' ? 'ဝယ်မည်' : 'Buy'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets('cloud-only scan detail shows saved full result', (tester) async {
    final details = _savedDetails();
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localScansProvider.overrideWith((_) async => const <ScanRecord>[]),
          cloudScansProvider.overrideWith(
            (_) async => [ScanRecord(result, null, null, details)],
          ),
          userObservationsStreamProvider.overrideWith(
            (_) => Stream.value(const []),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(languageCode: 'en'),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const ObservationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Rice · Leaf spot'), findsOneWidget);

    await tester.tap(find.text('Rice · Leaf spot'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DiseaseResultCard), findsOneWidget);
    expect(find.text('Recorded advice'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('knowledge_hit_doc_saved')),
      240,
    );
    await tester.pumpAndSettle();
    expect(find.byType(KnowledgeEvidenceCard), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Fungicide Plus'), 240);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SuggestionsSection), findsOneWidget);
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.text('Buy'), findsNothing);
  });
}
