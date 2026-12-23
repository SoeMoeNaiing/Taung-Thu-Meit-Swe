/// Voice Assistant backend configuration.
/// Override via --dart-define if needed.
class VoiceAssistantConfig {
  const VoiceAssistantConfig._();

  /// The unified backend endpoint that handles:
  /// - ASR (Narasar) for speech-to-text
  /// - LLM for response generation (configured by the remote endpoint)
  /// - TTS (Nara Mini with 'shoon' voice) for text-to-speech
  static const String unifiedEndpoint = String.fromEnvironment(
    'VOICE_ASSISTANT_ENDPOINT',
    defaultValue: '',
  );

  /// Timeout for the unified API call (covers full pipeline)
  static const Duration apiTimeout = Duration(seconds: 30);
}
