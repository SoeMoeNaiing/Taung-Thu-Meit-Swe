#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
exec flutter run -d linux \
  "--dart-define=NARA_MODELS_DIR=$project_dir/.dart_tool/nara-models" "$@"
