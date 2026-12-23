import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';

const _fontAssets = [
  'assets/fonts/NotoSansMyanmar-Regular.ttf',
  'assets/fonts/NotoSansMyanmar-Medium.ttf',
  'assets/fonts/NotoSansMyanmar-SemiBold.ttf',
  'assets/fonts/NotoSansMyanmar-Bold.ttf',
  'assets/fonts/NotoSans-Regular.ttf',
  'assets/fonts/NotoSans-Medium.ttf',
  'assets/fonts/NotoSans-SemiBold.ttf',
  'assets/fonts/NotoSans-Bold.ttf',
];

void main() {
  test('bundles eight static Noto TTF files declared in pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fontSection = pubspec.substring(
      pubspec.indexOf('fonts:'),
      pubspec.indexOf('assets:', pubspec.indexOf('fonts:')),
    );
    expect(fontSection, contains('family: NotoSansMyanmar'));
    expect(fontSection, contains('family: NotoSans\n'));

    for (final weight in [400, 500, 600, 700]) {
      expect(
        RegExp('weight: $weight').allMatches(fontSection).length,
        2,
        reason: 'weight $weight declared for both families',
      );
    }

    for (final asset in _fontAssets) {
      expect(fontSection, contains('asset: $asset'), reason: asset);
      final file = File(asset);
      expect(file.existsSync(), isTrue, reason: asset);
      final bytes = file.readAsBytesSync();
      expect(bytes.length, greaterThan(100000), reason: asset);
      final magic = String.fromCharCodes(bytes.take(4));
      final isTtf =
          (bytes[0] == 0 && bytes[1] == 1 && bytes[2] == 0 && bytes[3] == 0) ||
          magic == 'OTTO' ||
          magic == 'true' ||
          magic == 'ttcf';
      expect(isTtf, isTrue, reason: '$asset must be a real TrueType font');
    }

    expect(pubspec, isNot(contains('asset: assets/fonts/NotoSansMyanmar.ttf')));
    final onDisk = Directory('assets/fonts')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf'))
        .map((f) => f.path.replaceAll('\\', '/'))
        .toSet();
    expect(onDisk, _fontAssets.toSet());
  });

  test('theme uses bundled families and calmer font weights per locale', () {
    final my = AppTheme.light(languageCode: 'my');
    expect(my.textTheme.bodyMedium?.fontFamily, 'NotoSansMyanmar');
    expect(my.textTheme.bodyMedium?.fontFamilyFallback, contains('NotoSans'));
    expect(my.textTheme.bodyMedium?.fontWeight, FontWeight.w400);
    expect(my.textTheme.bodyMedium?.height, 1.5);
    expect(my.textTheme.titleLarge?.fontWeight, FontWeight.w600);
    expect(my.textTheme.titleMedium?.fontWeight, FontWeight.w600);
    expect(my.textTheme.titleSmall?.fontWeight, FontWeight.w500);
    expect(my.textTheme.labelLarge?.fontWeight, FontWeight.w500);

    final en = AppTheme.light(languageCode: 'en');
    expect(en.textTheme.bodyMedium?.fontFamily, 'NotoSans');
    expect(
      en.textTheme.bodyMedium?.fontFamilyFallback,
      contains('NotoSansMyanmar'),
    );
    expect(en.textTheme.bodyMedium?.fontWeight, FontWeight.w400);
    expect(en.textTheme.bodyMedium?.height, 1.4);
    expect(en.textTheme.titleLarge?.fontWeight, FontWeight.w600);

    final styles = [
      my.textTheme.headlineSmall,
      my.textTheme.titleLarge,
      my.textTheme.titleMedium,
      my.textTheme.titleSmall,
      my.textTheme.bodyLarge,
      my.textTheme.bodyMedium,
      my.textTheme.bodySmall,
      my.textTheme.labelLarge,
    ];
    for (final style in styles) {
      expect(style?.fontWeight, isNotNull);
      expect(style!.fontWeight!.value, lessThanOrEqualTo(600));
    }
  });

  testWidgets('bundled font assets load through the Flutter asset bundle', (
    tester,
  ) async {
    for (final asset in _fontAssets) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(100000), reason: asset);
    }
  });
}
