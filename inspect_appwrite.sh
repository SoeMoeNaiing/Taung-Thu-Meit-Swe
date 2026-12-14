#!/usr/bin/env bash
set -euo pipefail

DEFINES="config/dart_defines.json"
if [ ! -f "$DEFINES" ]; then
  echo "❌ $DEFINES not found. Run from project root."
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "❌ jq not installed. Install: brew install jq  OR  apt install jq"
  exit 1
fi

# Print available keys (helps if names differ from expectation)
echo "Keys in $DEFINES:"
jq -r 'keys[] | "  - \(.)"' "$DEFINES"
echo ""

ENDPOINT=$(jq -r '.APPWRITE_ENDPOINT // "https://sgp.cloud.appwrite.io/v1"' "$DEFINES")
PROJECT=$(jq -r '.APPWRITE_PROJECT_ID // empty' "$DEFINES")
API_KEY=$(jq -r '.APPWRITE_API_KEY // .appwrite_api_key // .apiKey // empty' "$DEFINES")
DATABASE=$(jq -r '.APPWRITE_DATABASE_ID // "agrilink"' "$DEFINES")

if [ -z "$PROJECT" ] || [ -z "$API_KEY" ]; then
  echo "❌ Missing APPWRITE_PROJECT_ID or APPWRITE_API_KEY in $DEFINES"
  echo "   Keys present:"
  jq -r 'keys[]' "$DEFINES"
  exit 1
fi

echo "Endpoint:  $ENDPOINT"
echo "Project:   $PROJECT"
echo "Database:  $DATABASE"
echo "API key:   ${API_KEY:0:12}… (len=${#API_KEY})"
echo ""

AUTH=(-H "X-Appwrite-Project: $PROJECT" -H "X-Appwrite-Key: $API_KEY")

echo "════════════════════════════════════════════════════════════"
echo "  DATABASE: $DATABASE"
echo "════════════════════════════════════════════════════════════"
DB_JSON=$(curl -sS "$ENDPOINT/databases/$DATABASE" "${AUTH[@]}")
echo "$DB_JSON" | jq 'if .message then {error: .message, code: .code} else { name, id: .["$id"] } end'

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  COLLECTIONS"
echo "════════════════════════════════════════════════════════════"
COLL_JSON=$(curl -sS "$ENDPOINT/databases/$DATABASE/collections" "${AUTH[@]}")

if echo "$COLL_JSON" | jq -e '.message' >/dev/null 2>&1; then
  echo "$COLL_JSON" | jq '{error: .message, code: .code}'
  exit 1
fi

echo "$COLL_JSON" | jq -r '.collections[] | "\(.["$id"])\t\(.name)\t\(.attributes | length) attrs"'

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  PER COLLECTION: attributes + sample docs"
echo "════════════════════════════════════════════════════════════"

COLLECTION_IDS=$(echo "$COLL_JSON" | jq -r '.collections[]["$id"]')

for CID in $COLLECTION_IDS; do
  echo ""
  echo "─────────────────────────────────────────────────────────"
  echo "  Collection: $CID"
  echo "─────────────────────────────────────────────────────────"

  # Attributes
  echo "  Attributes:"
  curl -sS "$ENDPOINT/databases/$DATABASE/collections/$CID/attributes" "${AUTH[@]}" \
    | jq -r '
      if .message then "    ERROR: \(.message)"
      else .attributes[] |
        "    - \(.key) \t\(.type)\trequired=\(.required)" +
        (if .size then " size=\(.size)" else "" end) +
        (if .default then " default=\(.default)" else "" end)
      end'

  # 2 sample docs
  echo "  Sample docs (2):"
  curl -sS "$ENDPOINT/databases/$DATABASE/collections/$CID/documents?limit=2" "${AUTH[@]}" \
    | jq -r '
      if .message then "    ERROR: \(.message)"
      else .documents[] |
        { id: .["$id"] } + (del(.["$id"], .["$collectionId"], .["$databaseId"],
                                 .["$createdAt"], .["$updatedAt"], .["$permissions"], .["$sequence"]))
      end'
done