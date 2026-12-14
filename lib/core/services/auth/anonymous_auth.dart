import 'package:appwrite/appwrite.dart';
import 'package:logger/logger.dart';

class AnonymousAuth {
  AnonymousAuth({Client? client, Logger? logger})
    : _logger = logger ?? Logger(),
      _client =
          client ?? Client().setEndpoint(_endpoint).setProject(_projectId);

  static const String _endpoint = String.fromEnvironment(
    'APPWRITE_ENDPOINT',
    defaultValue: 'https://sgp.cloud.appwrite.io/v1',
  );

  static const String _projectId = String.fromEnvironment(
    'APPWRITE_PROJECT_ID',
    defaultValue: '6b1fa9d600081c5223b0',
  );

  final Client _client;
  final Logger _logger;

  Future<String?> ensureSession() async {
    final account = Account(_client);
    try {
      final session = await account.getSession(sessionId: 'current');
      return session.userId;
    } catch (_) {
      try {
        final created = await account.createAnonymousSession();
        return created.userId;
      } catch (e, stack) {
        _logger.w(
          'Anonymous session unavailable (offline or error)',
          error: e,
          stackTrace: stack,
        );
        return null;
      }
    }
  }
}
