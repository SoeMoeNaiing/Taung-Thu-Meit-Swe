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
import 'scan_record_details.dart';

class ScanSyncMetadata {
  const ScanSyncMetadata({
    required this.localKey,
    this.remoteId,
    this.synced = false,
    this.imageName = '',
  });

  final String localKey;
  final String? remoteId;
  final bool synced;
  final String imageName;

  bool get isPending => !synced;

  factory ScanSyncMetadata.fromJson(Map<String, dynamic> json) {
    final rawRemote = (json['remoteId'] as String?)?.trim();
    return ScanSyncMetadata(
      localKey: (json['localKey'] as String?) ?? '',
      remoteId: rawRemote == null || rawRemote.isEmpty ? null : rawRemote,
      synced: json['synced'] == true,
      imageName: (json['imageName'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'localKey': localKey,
    if (remoteId != null && remoteId!.isNotEmpty) 'remoteId': remoteId,
    'synced': synced,
    'imageName': imageName,
  };
}

class ScanRecord {
  const ScanRecord(this.result, [this.photo, this.metadata, this.details]);
  final DiseaseDetection result;
  final File? photo;
  final ScanSyncMetadata? metadata;
  final ScanRecordDetails? details;

  bool get isPending => metadata?.isPending ?? false;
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

  Future<ScanSyncMetadata> save(
    String userId,
    DiseaseDetection result,
    File source, [
    ScanRecordDetails? details,
  ]) async {
    final dir = await _folder(userId);
    await dir.create(recursive: true);
    final id = result.createdAt.microsecondsSinceEpoch;
    final localKey = '$id';
    final stem = p.join(dir.path, localKey);
    final imageName = p.basename(source.path);
    // Picker files can be evicted. Commit the metadata only after copying the photo.
    await source.copy('$stem.photo');
    final metadata = ScanSyncMetadata(localKey: localKey, imageName: imageName);
    final data = result.toAppwriteRow(userId: userId, imageName: imageName)
      ..['symptoms'] = result.symptoms
      ..['_sync'] = metadata.toJson();
    if (details != null) {
      data['recordDetails'] = details.toJson();
    }
    final temp = await File('$stem.tmp')
        .writeAsString(jsonEncode(data), flush: true);
    await temp.rename('$stem.json');
    return metadata;
  }

  /// Rewrites the saved full-result payload for an existing local scan, for
  /// example after suggested products are retried or refreshed.
  Future<bool> updateDetails(
    String userId,
    DateTime createdAt,
    ScanRecordDetails? details,
  ) async {
    final dir = await _folder(userId);
    final localKey = '${createdAt.microsecondsSinceEpoch}';
    final file = File(p.join(dir.path, '$localKey.json'));
    if (!await file.exists()) return false;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (data['userId'] != userId) return false;
      if (details == null) {
        data.remove('recordDetails');
      } else {
        data['recordDetails'] = details.toJson();
      }
      final temp = await File(p.join(dir.path, '$localKey.tmp'))
          .writeAsString(jsonEncode(data), flush: true);
      await temp.rename(file.path);
      return true;
    } on FormatException {
      return false;
    } on FileSystemException {
      return false;
    } on TypeError {
      return false;
    }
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
        final rawSync = data['_sync'];
        final metadata = rawSync is Map
            ? ScanSyncMetadata.fromJson(Map<String, dynamic>.from(rawSync))
            : null;
        ScanRecordDetails? details;
        final rawDetails = data['recordDetails'];
        if (rawDetails is Map) {
          try {
            details = ScanRecordDetails.fromJson(
              Map<String, dynamic>.from(rawDetails),
            );
          } catch (_) {
            details = null;
          }
        } else if (rawDetails is String && rawDetails.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(rawDetails);
            if (decoded is Map) {
              details = ScanRecordDetails.fromJson(
                Map<String, dynamic>.from(decoded),
              );
            }
          } catch (_) {
            details = null;
          }
        }
        scans.add(
          ScanRecord(
            result,
            await photo.exists() ? photo : null,
            metadata,
            details,
          ),
        );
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

  Future<List<ScanRecord>> pendingForUser(String userId) async {
    final records = await read(userId);
    return records.where((record) => record.isPending).toList(growable: false);
  }

  Future<int> pendingCount(String userId) async {
    return (await pendingForUser(userId)).length;
  }

  Future<void> markSynced(
    String userId,
    String localKey, {
    String? remoteId,
  }) async {
    final dir = await _folder(userId);
    final file = File(p.join(dir.path, '$localKey.json'));
    if (!await file.exists()) return;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final rawSync = data['_sync'];
      final current = rawSync is Map
          ? ScanSyncMetadata.fromJson(Map<String, dynamic>.from(rawSync))
          : ScanSyncMetadata(localKey: localKey);
      final updated = ScanSyncMetadata(
        localKey: localKey,
        remoteId: remoteId ?? current.remoteId,
        synced: true,
        imageName: current.imageName,
      );
      data['_sync'] = updated.toJson();
      final temp = await File(p.join(dir.path, '$localKey.tmp'))
          .writeAsString(jsonEncode(data), flush: true);
      await temp.rename(file.path);
    } on FormatException {
      return;
    } on FileSystemException {
      return;
    }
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
