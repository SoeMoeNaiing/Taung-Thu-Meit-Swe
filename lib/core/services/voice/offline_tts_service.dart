import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'nara_runtime.dart';
import 'offline_model_manager.dart';

/// Nara Mini Shoon encoder/decoder with the matching phonemizer and style vectors.
class OfflineTtsService {
  OfflineTtsService._();
  static final instance = OfflineTtsService._();
  static const sampleRate = 24000;

  Future<void> initialize() async {
    final directory = await OfflineModelManager.instance.getModelDirectory(
      'nara-mini-v1',
    );
    await NaraRuntime.instance.request({
      'operation': 'initialize_tts',
      'directory': directory,
    });
  }

  Future<String> synthesize({
    required String text,
    required String locale,
  }) async {
    final temp = await getTemporaryDirectory();
    final output = p.join(
      temp.path,
      'nara_${DateTime.now().microsecondsSinceEpoch}.wav',
    );
    final response = await NaraRuntime.instance.request({
      'operation': 'synthesize',
      'text': text,
      'locale': locale,
      'output': output,
    });
    return response['path'] as String;
  }

  void dispose() {}
}
