import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../ai/disease_detector.dart';
import '../auth/session_provider.dart';
import 'disease_detections_repository.dart';

class ScanRecord {
  const ScanRecord(this.result, [this.photo]);
  final DiseaseDetection result;
  final File? photo;
}

class ScanHistory {
  const ScanHistory({this.root});
  final Directory? root;

  Future<Directory> _folder(String userId) async {
    final base = root ?? await getApplicationDocumentsDirectory();
    return Directory(
      p.join(
        base.path,
        'farm_scans',
        sha256.convert(utf8.encode(userId)).toString(),
      ),
    );
  }

  Future<void> save(String userId, DiseaseDetection result, File source) async {
    final dir = await _folder(userId);
    await dir.create(recursive: true);
    final id = result.createdAt.microsecondsSinceEpoch;
    final stem = p.join(dir.path, '$id');
    // Picker files can be evicted. Commit the metadata only after copying the photo.
    await source.copy('$stem.photo');
    final data =
        result.toAppwriteRow(userId: userId, imageName: p.basename(source.path))
          ..remove('rawResponse')
          ..['symptoms'] = result.symptoms;
    final temp = await File('$stem.tmp')
        .writeAsString(jsonEncode(data), flush: true);
    await temp.rename('$stem.json');
  }

  Future<List<ScanRecord>> read(String userId) async {
    final dir = await _folder(userId);
    final scans = <ScanRecord>[];
    if (!await dir.exists()) return scans;
    await for (final item in dir.list(followLinks: false)) {
      if (item is! File || !item.path.endsWith('.json')) continue;
      try {
        final data =
            jsonDecode(await item.readAsString()) as Map<String, dynamic>;
        if (data['userId'] != userId) continue;
        final result = DiseaseDetection.fromAppwrite(data, '');
        final photo = File(p.setExtension(item.path, '.photo'));
        scans.add(ScanRecord(result, await photo.exists() ? photo : null));
      } on FormatException {
        continue;
      } on FileSystemException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return scans;
  }
}

List<ScanRecord> combineScans(
  List<ScanRecord> local,
  List<DiseaseDetection> cloud,
) {
  // Appwrite may truncate the device timestamp to milliseconds.
  final saved = local
      .map((s) => s.result.createdAt.millisecondsSinceEpoch)
      .toSet();
  return [
    ...local,
    for (final result in cloud)
      if (saved.add(result.createdAt.millisecondsSinceEpoch))
        ScanRecord(result),
  ]..sort((a, b) => b.result.createdAt.compareTo(a.result.createdAt));
}

final scanHistoryProvider = Provider((ref) => const ScanHistory());
final localScansProvider = FutureProvider.autoDispose(
  (ref) =>
      ref.watch(scanHistoryProvider).read(ref.watch(currentUserIdProvider)),
);
final cloudScansProvider = FutureProvider.autoDispose<List<DiseaseDetection>>((
  ref,
) {
  final completer = Completer<List<DiseaseDetection>>();
  final timer = Timer(const Duration(seconds: 12), () {
    if (!completer.isCompleted) {
      completer.completeError(TimeoutException('Cloud scan history timed out'));
    }
  });
  ref.onDispose(timer.cancel);
  ref
      .watch(diseaseDetectionsRepositoryProvider)
      .listForUser(ref.watch(currentUserIdProvider))
      .then(
        (rows) {
          timer.cancel();
          if (!completer.isCompleted) completer.complete(rows);
        },
        onError: (Object error, StackTrace stack) {
          timer.cancel();
          if (!completer.isCompleted) completer.completeError(error, stack);
        },
      );
  return completer.future;
});
