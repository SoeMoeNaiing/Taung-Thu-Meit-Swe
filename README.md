# Taung Thu Mate Swe

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Offline voice and disease scanning

Linux and Android arm64 use Nara SAR and Nara Mini v1 Shoon for local speech.
Replies use Gemma 3 4B Instruct Q4_K_M (2.49 GB) plus the matching
`mmproj` vision projector (0.85 GB), a 3.34 GB bundle in total.
Offline disease image analysis reuses the same cached bundle and shared
llama.cpp engine, so no OpenRouter key or network access is required.
See [offline voice setup and verification](DECISIONS/ADR-011-nara-offline-inference.md).
See [model selection and response-quality limitations](DECISIONS/ADR-013-offline-model-selection.md).

## Android release build

`config/dart_defines.json` is gitignored and contains the local Appwrite admin
API key. **Never ship that key in a release APK.** Release builds read the
runtime configuration from the file and then explicitly blank the key so only
the configured endpoint, project and table/bucket IDs are compiled in:

```bash
flutter build apk --release \
  --dart-define-from-file=config/dart_defines.json \
  --dart-define=APPWRITE_API_KEY= \
  --obfuscate \
  --split-debug-info=build/symbols/taung-thu-mate-swe \
  --extra-gen-snapshot-options=--strip
```

Catalog product photos and shop logos are therefore served from the Appwrite
`agricultural-documents` bucket with public `read("any")` file grants (see
`tool/setup_catalog_media_access.py`); the admin key is only needed for local
development and backend provisioning scripts. `tool/build_team_apk.py` applies
the same key-stripping flags and verifies the built APK does not contain the
admin key.

Release signing reads `android/key.properties` and the referenced keystore
(both gitignored; keep backups safe for future updates). The APK display name is
`Taung Thu Mate Swe`.
