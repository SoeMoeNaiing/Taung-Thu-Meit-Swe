#!/usr/bin/env bash
set -euo pipefail

ENDPOINT="${APPWRITE_ENDPOINT:-https://sgp.cloud.appwrite.io/v1}"
PROJECT_ID="${APPWRITE_PROJECT_ID:-6b1fa5950009d0da20b3}"
DATABASE_ID="${APPWRITE_DATABASE_ID:-agrilink}"
TABLE_ID="voice_consultations"

echo "1) Inspecting local pubspec.yaml & lib/ structure..."
if [ -f "pubspec.yaml" ]; then
  echo "--- pubspec.yaml dependencies ---"
  grep -E "^[[:space:]]+[a-zA-Z0-9_-]+:" pubspec.yaml || true
fi
if [ -d "lib" ]; then
  echo "--- lib/ files ---"
  find lib -maxdepth 4 -type f | sort
fi

echo ""
echo "2) Provisioning Appwrite table '$TABLE_ID' in '$DATABASE_ID'..."
appwrite client --endpoint "$ENDPOINT" --project-id "$PROJECT_ID"

if appwrite tables-db get-table --database-id "$DATABASE_ID" --table-id "$TABLE_ID" >/dev/null 2>&1; then
  echo "  [skip] table '$TABLE_ID' exists"
else
  echo "  [create] table '$TABLE_ID'"
  appwrite tables-db create-table \
    --database-id "$DATABASE_ID" \
    --table-id "$TABLE_ID" \
    --name "Voice Consultations" \
    --permissions 'create("any")' \
    --row-security true
fi

ensure_col() {
  local key="$1"
  shift
  if appwrite tables-db get-column --database-id "$DATABASE_ID" --table-id "$TABLE_ID" --key "$key" >/dev/null 2>&1; then
    echo "  [skip] column '$key' exists"
  else
    echo "  [create] column '$key'"
    appwrite tables-db "$@" --database-id "$DATABASE_ID" --table-id "$TABLE_ID" --key "$key"
  fi
}

ensure_col "deviceId"   create-string-column   --size 64   --required true
ensure_col "localId"    create-integer-column  --required false
ensure_col "language"   create-string-column   --size 16   --required true
ensure_col "cropType"   create-string-column   --size 64   --required false
ensure_col "question"   create-string-column   --size 1000 --required true
ensure_col "answer"     create-string-column   --size 3000 --required true
ensure_col "createdAt"  create-datetime-column --required true
ensure_col "syncedAt"   create-datetime-column --required false

echo "Waiting briefly for column provisioning..."
sleep 3

if appwrite tables-db get-index --database-id "$DATABASE_ID" --table-id "$TABLE_ID" --key "idx_device_local" >/dev/null 2>&1; then
  echo "  [skip] index 'idx_device_local' exists"
else
  echo "  [create] index 'idx_device_local'"
  appwrite tables-db create-index \
    --database-id "$DATABASE_ID" \
    --table-id "$TABLE_ID" \
    --key "idx_device_local" \
    --type "unique" \
    --columns "deviceId" \
    --columns "localId"
fi

echo ""
echo "3) Verifying columns on '$TABLE_ID':"
appwrite tables-db list-columns --database-id "$DATABASE_ID" --table-id "$TABLE_ID"
