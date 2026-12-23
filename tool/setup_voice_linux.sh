#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
flutter pub get
python3 tool/voice/download_models.py
printf '%s\n' 'Voice models and runtime are ready. Start with: bash tool/run_voice_linux.sh'
