import 'dart:async';
import 'dart:io';

import 'package:appwrite/appwrite.dart';
import 'package:http/http.dart' as http;

/// Returns true when [error] looks like a connectivity/timeout problem that
/// should keep data locally and retry later. HTTP 4xx responses (except
/// timeout/rate-limit codes) are real server rejections and are not queued.
bool isOfflineNetworkError(Object error) {
  if (error is AppwriteException) {
    final code = error.code;
    if (code == null || code == 0 || code == 408 || code == 429) return true;
    return code >= 500;
  }
  return error is SocketException ||
      error is TimeoutException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TlsException ||
      error is http.ClientException ||
      error is OSError;
}
