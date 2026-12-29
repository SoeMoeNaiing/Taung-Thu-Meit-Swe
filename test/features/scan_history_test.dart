import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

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
      final scans = combineScans(await history.read('a'), [result]);
      expect(scans, hasLength(1));
      expect(scans.single.result.symptoms, ['Spots']);
      expect(scans.single.result.treatment, result.treatment);
      expect(await scans.single.photo!.readAsBytes(), [10, 11, 12]);
      await scans.single.photo!.delete();
      expect((await history.read('a')).single.photo, isNull);
    },
  );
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
  });
}
