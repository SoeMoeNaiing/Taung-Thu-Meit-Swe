#!/usr/bin/env bash
set -euo pipefail

echo "🧹 Cleaning build artifacts (keeps pubspec.lock)..."

# Flutter build outputs
rm -rf build/ .dart_tool/
rm -f .flutter-plugins .flutter-plugins-dependencies

# Android
rm -rf android/build/ android/app/build/ android/.gradle/ android/.kotlin/
rm -rf android/app/.cxx/ 2>/dev/null || true
rm -rf android/captures/ 2>/dev/null || true
rm -rf android/.cxx/ 2>/dev/null || true

# iOS / macOS (no-op if not present)
rm -rf ios/Pods/ ios/build/ ios/.symlinks/ ios/Flutter/ephemeral/ 2>/dev/null || true
rm -rf macos/Pods/ macos/build/ macos/Flutter/ephemeral/ 2>/dev/null || true

# Report what's left
echo ""
echo "✅ Done. Remaining size:"
du -sh . 2>/dev/null
echo ""
echo "📦 Any APKs left?"
find . -name "*.apk" -o -name "*.aab" 2>/dev/null | head -10
echo ""
echo "💡 To rebuild:"
echo "   flutter clean"
echo "   flutter pub get"
echo "   flutter run"