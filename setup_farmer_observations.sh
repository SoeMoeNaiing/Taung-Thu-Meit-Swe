#!/usr/bin/env bash
set -euo pipefail

ENDPOINT="${APPWRITE_ENDPOINT:-https://sgp.cloud.appwrite.io/v1}"
PROJECT_ID="${APPWRITE_PROJECT_ID:-6b1fa5950009d0da20b3}"
DATABASE_ID="${APPWRITE_DATABASE_ID:-agrilink}"
TABLE_ID="${APPWRITE_OBSERVATIONS_TABLE_ID:-farmer_observations}"
TABLE_NAME="${APPWRITE_OBSERVATIONS_TABLE_NAME:-Farmer Observations}"

appwrite client \
  --endpoint "$ENDPOINT" \
  --project-id "$PROJECT_ID"

if appwrite tables-db get-table --database-id "$DATABASE_ID" --table-id "$TABLE_ID" >/dev/null 2>&1; then
  echo "Table '$TABLE_ID' already exists; ensuring columns and indexes..."
else
  echo "Creating table '$TABLE_ID'..."
  appwrite tables-db create-table \
    --database-id "$DATABASE_ID" \
    --table-id "$TABLE_ID" \
    --name "$TABLE_NAME" \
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

ensure_col "userId"    create-string-column   --size 64   --required true
ensure_col "localId"   create-string-column   --size 128  --required true
ensure_col "title"     create-string-column   --size 255  --required true
ensure_col "body"      create-string-column   --size 4000 --required true
ensure_col "cropType"  create-string-column   --size 128  --required true
ensure_col "createdAt" create-datetime-column --required true
ensure_col "updatedAt" create-datetime-column --required true
ensure_col "syncedAt"  create-datetime-column --required false
ensure_col "lat"       create-float-column    --required false --min -90  --max 90
ensure_col "lng"       create-float-column    --required false --min -180 --max 180

echo "Waiting briefly for Appwrite column provisioning..."
sleep 3

if appwrite tables-db get-index --database-id "$DATABASE_ID" --table-id "$TABLE_ID" --key "idx_user_local" >/dev/null 2>&1; then
  echo "  [skip] index 'idx_user_local' exists"
else
  echo "  [create] index 'idx_user_local'"
  appwrite tables-db create-index \
    --database-id "$DATABASE_ID" \
    --table-id "$TABLE_ID" \
    --key "idx_user_local" \
    --type "unique" \
    --columns "userId" \
    --columns "localId"
fi

echo "Current columns on '$TABLE_ID':"
appwrite tables-db list-columns --database-id "$DATABASE_ID" --table-id "$TABLE_ID"