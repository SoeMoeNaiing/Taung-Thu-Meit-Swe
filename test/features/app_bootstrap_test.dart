import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/main.dart';

void main() {
  testWidgets('startup paints a first frame before storage finishes', (
    tester,
  ) async {
    final pending = Completer<SharedPreferences>();
    await tester.pumpWidget(
      AppBootstrap(loadPreferences: () => pending.future),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('storage failure offers a retry instead of a blank screen', (
    tester,
  ) async {
    var calls = 0;
    final retry = Completer<SharedPreferences>();
    await tester.pumpWidget(
      AppBootstrap(
        loadPreferences: () {
          calls++;
          return calls == 1
              ? Future.error(StateError('Storage unavailable'))
              : retry.future;
        },
      ),
    );
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
