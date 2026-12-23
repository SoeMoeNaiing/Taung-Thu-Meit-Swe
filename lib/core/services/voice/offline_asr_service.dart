import 'offline_model_manager.dart';
import 'nara_runtime.dart';

/// Nara SAR with the released normalization, CTC beam decoder and bilingual LM.
class OfflineAsrService {
  OfflineAsrService._();
  static final instance = OfflineAsrService._();

  Future<void> initialize() async {
    final directory = await OfflineModelManager.instance.getModelDirectory(
      'nara-sar',
    );
    await NaraRuntime.instance.request({
      'operation': 'initialize_asr',
      'directory': directory,
    });
  }

  Future<String> transcribe(String audioPath) async {
    final response = await NaraRuntime.instance.request({
      'operation': 'transcribe',
      'path': audioPath,
    });
    return response['text'] as String;
  }

  void dispose() {}
}
