import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../auth/auth_providers.dart';

/// Authenticated Storage client (uses the configured Appwrite project client).
final appwriteStorageProvider = Provider<Storage>((ref) {
  return Storage(ref.watch(appwriteClientProvider));
});

/// Cached bytes for protected Appwrite Storage files (product/shop photos).
///
/// The project's bucket is protected, so anonymous `/view` URLs return 404.
/// Loading through the SDK client keeps images working for the app.
final appwriteFileBytesProvider = FutureProvider.family<Uint8List, String>((
  ref,
  fileId,
) async {
  if (fileId.isEmpty) {
    throw StateError('Empty Appwrite file id.');
  }
  return ref
      .watch(appwriteStorageProvider)
      .getFileView(
        bucketId: AppwriteConfig.shopsBucketId,
        fileId: fileId,
      )
      .timeout(const Duration(seconds: 20));
});
