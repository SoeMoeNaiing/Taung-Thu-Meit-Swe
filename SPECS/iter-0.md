# Iteration 0 Spec — Skeleton & Seams

## Goal
Establish the project skeleton, pinned dependencies, ARB localization with Noto Sans Myanmar, feature flags, anonymous Appwrite session boot, fake service implementations + contract tests, and clean `flutter analyze`.

## Gate Checklist
- [ ] App runs on a real low-end Android device
- [ ] `my` / `en` locale toggle switches visible strings with no hardcoded literals
- [ ] Fake `WeatherService` (and fake AI/voice interfaces) compile and pass contract tests
- [ ] SVG renders cleanly via `flutter_svg` / `vector_graphics`
- [ ] Location permission prompt handles grant and denial without crashing
- [ ] `AnonymousAuth.ensureSession()` runs on boot (returns `userId` or `null` when offline)
- [ ] `flutter analyze` and `dart format --output=none --set-exit-if-changed .` pass with zero errors
