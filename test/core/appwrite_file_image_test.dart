import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/storage/appwrite_storage_service.dart';
import 'package:taung_thu_meit_swe/core/widgets/appwrite_file_image.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  testWidgets('AppwriteFileImage decodes to the requested cache bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appwriteFileBytesProvider('thumb-file')
              .overrideWith((ref) async => _transparentPng),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AppwriteFileImage(
              fileId: 'thumb-file',
              cacheWidth: 172,
              cacheHeight: 172,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    final resized = image.image as ResizeImage;
    expect(resized.width, 172);
    expect(resized.height, 172);
    expect(resized.imageProvider, isA<MemoryImage>());
  });
}
