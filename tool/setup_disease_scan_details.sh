#!/usr/bin/env bash
# Add the nullable `recordDetails` longtext column to disease_detections.
#
# Stores the full scan snapshot (knowledge citations, medication guidance and
# suggested products) alongside the existing detection columns. This is an
# additive, idempotent migration: existing columns, permissions and real user
# rows are left untouched.
#
# Usage: tool/setup_disease_scan_details.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/config/dart_defines.json"

if [[ ! -f "$CONFIG" ]]; then
  echo "❌ $CONFIG missing" >&2
  exit 1
fi
for bin in curl jq; do
  command -v "$bin" >/dev/null || { echo "❌ $bin missing" >&2; exit 1; }
done

ENDPOINT=$(jq -r '.APPWRITE_ENDPOINT // "https://sgp.cloud.appwrite.io/v1"' "$CONFIG")
PROJECT=$(jq -r '.APPWRITE_PROJECT_ID // empty' "$CONFIG")
API_KEY=$(jq -r '.APPWRITE_API_KEY // empty' "$CONFIG")
DB=$(jq -r '.APPWRITE_DATABASE_ID // "agrilink"' "$CONFIG")
TABLE="disease_detections"
COLUMN="recordDetails"

[[ -n "$PROJECT" && -n "$API_KEY" ]] || {
  echo "❌ APPWRITE_PROJECT_ID / APPWRITE_API_KEY missing in $CONFIG" >&2
  exit 1
}

api() {
  local method="$1" path="$2" body="${3:-}"
  local -a args=(
    -sS -X "$method" "${ENDPOINT}${path}"
    -H "X-Appwrite-Project: ${PROJECT}"
    -H "X-Appwrite-Key: ${API_KEY}"
  )
  if [[ -n "$body" ]]; then
    args+=(-H "Content-Type: application/json" -d "$body")
  fi
  curl "${args[@]}"
}

has_error() { echo "$1" | jq -e '.code and .message' >/dev/null 2>&1; }

wait_column_available() {
  local current status i=0
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${TABLE}/columns/${COLUMN}")
    if has_error "$current"; then
      echo "❌ column '${TABLE}.${COLUMN}' disappeared while building:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" == "available" ]]; then
      return 0
    fi
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo "❌ column '${TABLE}.${COLUMN}' build ${status}:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "❌ timeout waiting for column '${TABLE}.${COLUMN}' (status=${status})" >&2
  exit 1
}

echo "════════════════════════════════════════════════════════════"
echo " Add nullable ${TABLE}.${COLUMN} (longtext) in '${DB}'"
echo "════════════════════════════════════════════════════════════"

TABLE_INFO=$(api GET "/tablesdb/${DB}/tables/${TABLE}")
if has_error "$TABLE_INFO"; then
  echo "❌ required table '${TABLE}' is missing or unreadable in '${DB}':" >&2
  echo "$TABLE_INFO" | jq '{code, message, type}' >&2
  exit 1
fi

ROWS_BEFORE=$(api GET "/tablesdb/${DB}/tables/${TABLE}/rows?limit=1")
if has_error "$ROWS_BEFORE"; then
  echo "❌ unable to read existing '${TABLE}' rows:" >&2
  echo "$ROWS_BEFORE" | jq '{code, message, type}' >&2
  exit 1
fi
ROW_TOTAL_BEFORE=$(echo "$ROWS_BEFORE" | jq -r '.total // 0')
echo "  [ok] table exists: columns=$(echo "$TABLE_INFO" | jq '.columns | length'), rows=${ROW_TOTAL_BEFORE}"

CURRENT=$(api GET "/tablesdb/${DB}/tables/${TABLE}/columns/${COLUMN}")
if ! has_error "$CURRENT"; then
  CURRENT_TYPE=$(echo "$CURRENT" | jq -r '.type // "?"')
  CURRENT_REQUIRED=$(echo "$CURRENT" | jq -r '.required // false')
  CURRENT_ARRAY=$(echo "$CURRENT" | jq -r '.array // false')
  if [[ "$CURRENT_TYPE" != "longtext" || "$CURRENT_REQUIRED" != "false" || "$CURRENT_ARRAY" != "false" ]]; then
    echo "❌ column '${TABLE}.${COLUMN}' exists with type=${CURRENT_TYPE}, required=${CURRENT_REQUIRED}, array=${CURRENT_ARRAY}; expected nullable longtext" >&2
    exit 1
  fi
  wait_column_available
  echo "  [skip] column '${COLUMN}' exists (nullable longtext)"
else
  echo "  [create] column '${COLUMN}' (nullable longtext)"
  CREATED=$(api POST "/tablesdb/${DB}/tables/${TABLE}/columns/longtext" "$(jq -n \
    --arg key "$COLUMN" \
    '{key:$key, required:false, array:false}')")
  if has_error "$CREATED"; then
    echo "❌ create column '${TABLE}.${COLUMN}' failed:" >&2
    echo "$CREATED" | jq . >&2
    exit 1
  fi
  wait_column_available
fi

VERIFIED=$(api GET "/tablesdb/${DB}/tables/${TABLE}/columns/${COLUMN}")
if has_error "$VERIFIED"; then
  echo "❌ unable to verify column '${TABLE}.${COLUMN}':" >&2
  echo "$VERIFIED" | jq . >&2
  exit 1
fi
jq -e '.type == "longtext" and (.required // false) == false and (.array // false) == false and .status == "available"' <<<"$VERIFIED" >/dev/null || {
  echo "❌ column verification failed:" >&2
  echo "$VERIFIED" | jq . >&2
  exit 1
}

ROWS_AFTER=$(api GET "/tablesdb/${DB}/tables/${TABLE}/rows?limit=1")
if has_error "$ROWS_AFTER"; then
  echo "❌ unable to re-read existing '${TABLE}' rows:" >&2
  echo "$ROWS_AFTER" | jq . >&2
  exit 1
fi
ROW_TOTAL_AFTER=$(echo "$ROWS_AFTER" | jq -r '.total // 0')
if [[ "$ROW_TOTAL_AFTER" != "$ROW_TOTAL_BEFORE" ]]; then
  echo "❌ row count changed unexpectedly: before=${ROW_TOTAL_BEFORE}, after=${ROW_TOTAL_AFTER}" >&2
  exit 1
fi

echo "  [ok] ${TABLE}.${COLUMN} is available (longtext, nullable), rows preserved=${ROW_TOTAL_AFTER}"
