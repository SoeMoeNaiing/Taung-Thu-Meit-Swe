class VoiceAssistantTurn {
  const VoiceAssistantTurn({
    required this.question,
    required this.answer,
    required this.language,
    this.audioPath,
    this.isAsset = false,
  });

  final String question;
  final String answer;
  final String language;
  final String? audioPath;
  final bool isAsset;

  VoiceAssistantTurn copyWith({
    String? question,
    String? answer,
    String? language,
    String? audioPath,
    bool? isAsset,
  }) {
    return VoiceAssistantTurn(
      question: question ?? this.question,
      answer: answer ?? this.answer,
      language: language ?? this.language,
      audioPath: audioPath ?? this.audioPath,
      isAsset: isAsset ?? this.isAsset,
    );
  }
}
