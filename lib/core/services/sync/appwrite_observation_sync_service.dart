import 'package:appwrite/appwrite.dart';
import 'package:appwrite/enums.dart';

import '../database/app_database.dart';
import 'observation_sync_service.dart';

class AppwriteObservationSyncService implements ObservationSyncService {
  AppwriteObservationSyncService({
    required Databases databases,
    this.databaseId = 'agrilink',
    this.collectionId = 'observations',
  }) : _databases = databases;

  final Databases _databases;
  final String databaseId;
  final String collectionId;

  @override
  Future<String> pushObservation(Observation observation) async {
    final payload = <String, dynamic>{
      'title': observation.title,
      'body': observation.body,
      'cropType': observation.cropType,
      if (observation.lat != null) 'lat': observation.lat,
      if (observation.lng != null) 'lng': observation.lng,
      'createdAt': observation.createdAt.toIso8601String(),
      'updatedAt': observation.updatedAt.toIso8601String(),
    };

    final doc = await _databases.createDocument(
      databaseId: databaseId,
      collectionId: collectionId,
      documentId: observation.remoteId ?? ID.unique(),
      data: payload,
      permissions: [
        Permission.read(Role.guests()),
        Permission.update(Role.guests()),
        Permission.delete(Role.guests()),
      ],
    );

    return doc.$id;
  }
}
