# Native Nara offline voice on Linux and Android

The microphone pipeline uses Nara SAR (`YeeNyunn/nara-sar`) for recognition,
Gemma 3 4B Instruct Q4_K_M for replies, and Nara Mini v1 Shoon
(`YeeNyunn/nara-mini-v1`) for synthesis.

The original integration requested nonexistent root-level `model.onnx` and
`shoon.onnx` files. It also used a fictitious recording path, dummy ASR input,
a fixed transcription, and silent TTS output. Replacing download URLs alone
could not fix voice conversations.

The release manifest in `assets/voice/models.json` pins the Nara revisions and
lists all required files, sizes, and SHA-256 checksums for large artifacts.
Bundles have independent cache directories. Downloads are streamed to `.part`
files and installed only after integrity checks. Incomplete/corrupt files and
HTTP failures remain retryable.

Nara SAR receives normalized mono 16 kHz audio, with the release's bounded
chunking, CTC beam 16/top-k 10 decoding, bilingual character language model,
and Burmese syllable constraints. Nara Mini uses Shoon's matched encoder,
INT8 decoder, style vectors, vocabulary, Burmese number/name normalization,
pronunciation exceptions and mined rules. English uses bundled eSpeak NG
phonemization with the model's diphthong/affricate symbols. The Dart Burmese
frontend is checked against 1,301 reference cases. The ported beam decoder
also has reference comparisons in `tool/verify_nara_port.dart`.

ONNX work runs in a persistent Dart isolate through `onnxruntime_v2`, which
bundles a newer runtime than the old ONNX 1.15 dependency. `llamadart` provides
the CPU GGUF runtime on Linux and Android. Python is used only by the optional
model download helper; it is not an application runtime dependency. No speech
or prompts are sent to a hosted AI service.

The mic uses `record` to capture actual PCM16 WAV files. Android requests
RECORD_AUDIO permission. Android playback uses `just_audio`; Linux uses
PulseAudio's `paplay`. Errors are displayed rather than converted into sample
answers or silent audio.

## Development

On Linux, run:

```sh
bash tool/setup_voice_linux.sh
bash tool/run_voice_linux.sh
```

Setup requires Python 3 and curl, and downloads approximately 3.13 GB of model
files into `.dart_tool/nara-models`. Flutter build hooks download the native
libraries once. Linux recording/playback requires PipeWire/PulseAudio tools
(including `paplay`) and the dependencies of the `record_linux` plugin.

For Android arm64:

```sh
flutter build apk --debug --target-platform android-arm64
```

On first mic use, permit microphone access and keep internet available for the
one-time model download. Once the bundles are cached in private app documents,
recognition, response generation, and speech synthesis work offline. Desktop
builds prefer `.dart_tool/nara-models` when available; packaged installs use
an application-specific models directory in the documents directory. An
explicit `NARA_MODELS_DIR` Dart define overrides this location.

Regression tests:

```sh
flutter test test/core/nara_frontend_test.dart test/core/offline_model_manager_test.dart
```

For actual model testing on a device with cached bundles:

```sh
flutter run -d linux -t tool/voice_smoke.dart
flutter run -d <android-device-id> -t tool/voice_smoke.dart
```

This synthesizes Burmese and English speech, transcribes the generated WAVs,
and runs a short local LLM reply. It reports timings and writes
`nara_smoke.json` in the application's temporary directory. Recognition is
probabilistic, so the smoke test checks functioning inference rather than
claiming perfect transcripts. Relaunch `lib/main.dart` after the smoke test.

Nara license and notices are bundled in `assets/voice/LICENSE` and `NOTICE`,
and retained beside downloaded weights. Dart adaptations identify their
source and modifications. Dependency licenses remain applicable.

## Verified on 2026-12-15

The initial voice smoke checks below used the former MIG 1B response model.
For the Gemma 3 4B replacement and its limits, see
[model selection](ADR-013-offline-model-selection.md).

Linux x64 and a physical Redmi Turbo 4 Pro (Android arm64) both passed the
real-model smoke test: Shoon generated non-silent Burmese/English WAV files,
Nara SAR decoded them, and the GGUF model generated a local reply. On the
phone, the Burmese sample used 689 ms for synthesis and 1,666 ms for ASR; the
English sample used 554 ms and 1,211 ms. These are short functional samples,
not accuracy or performance benchmarks. The Burmese sample decoded as
`မင်္ဂလာပါ စပါးပင် ရေသွင်းပါ.`. English recognition contained word errors.

Startup now paints a loading frame before preferences resolve. Farmer identity
and database initialization run through the existing asynchronous app provider
instead of blocking `runApp`. Storage failures show Retry. Two widget tests
cover a stalled initialization and failure/retry. The normal Android home
screen was visually verified on the physical phone after installing the fix.
