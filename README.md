# taung_thu_meit_swe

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

## Offline voice

Linux and Android arm64 use Nara SAR and Nara Mini v1 Shoon for local speech.
Replies use Gemma 3 4B Instruct Q4_K_M (2.49 GB of cached weights).
See [offline voice setup and verification](DECISIONS/ADR-011-nara-offline-inference.md).
See [model selection and response-quality limitations](DECISIONS/ADR-013-offline-model-selection.md).
