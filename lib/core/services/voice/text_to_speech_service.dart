class AudioOutput {
  const AudioOutput({required this.assetOrFilePath, required this.isAsset});

  final String assetOrFilePath;
  final bool isAsset;
}

abstract class TextToSpeech {
  Future<AudioOutput> synthesize(String text, {required String locale});
}

class FakeTextToSpeech implements TextToSpeech {
  @override
  Future<AudioOutput> synthesize(String text, {required String locale}) async {
    return const AudioOutput(
      assetOrFilePath: 'assets/audio/sample_reply.mp3',
      isAsset: true,
    );
  }
}
