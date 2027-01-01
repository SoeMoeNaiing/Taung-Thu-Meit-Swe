import 'dart:io';

import '../ai/disease_detector.dart';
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
