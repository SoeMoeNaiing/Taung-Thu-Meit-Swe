import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';

void main() {
  for (final code in ['en', 'my']) {
    test('button theme uses easy rounded shapes and large targets ($code)', () {
      final theme = AppTheme.light(languageCode: code);
      final filled = theme.filledButtonTheme.style!;
      final outlined = theme.outlinedButtonTheme.style!;
      final text = theme.textButtonTheme.style!;
      final segmented = theme.segmentedButtonTheme.style!;

      expect(filled.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(52));
      expect(
        outlined.minimumSize!.resolve({})!.height,
        greaterThanOrEqualTo(48),
      );
      expect(text.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(44));
      expect(
        segmented.minimumSize!.resolve({})!.height,
        greaterThanOrEqualTo(44),
      );

      for (final style in [filled, outlined, text, segmented]) {
        final shape = style.shape?.resolve({});
        expect(shape, isA<RoundedRectangleBorder>());
        final radius =
            (shape! as RoundedRectangleBorder).borderRadius as BorderRadius;
        expect(radius.topLeft.x, inInclusiveRange(12, 16));
      }
    });
  }
}
