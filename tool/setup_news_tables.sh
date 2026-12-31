#!/usr/bin/env bash
# Provision the Appwrite tables used for farm news and announcements.
#
# Verifies the existing admin-managed `announcements` table (without changing
# it) and creates/verifies:
#   news_updates  public read ("any"), admin-role writes, rowSecurity disabled
#                 so release builds can read active updates without an API key.
#
# Safe to run repeatedly. Existing news columns/indexes are verified and only
# missing ones are created. No seed rows are inserted.
#
# Usage: tool/setup_news_tables.sh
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

NEWS_PERMS='["read(\"any\")","read(\"label:superadmin\")","read(\"label:departmentadmin\")","create(\"label:superadmin\")","create(\"label:departmentadmin\")","update(\"label:superadmin\")","update(\"label:departmentadmin\")","delete(\"label:superadmin\")","delete(\"label:departmentadmin\")"]'

wait_column_available() {
  local table="$1" key="$2" kind="$3"
  local current status i=0
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${table}/columns/${key}")
    if has_error "$current"; then
      echo "❌ column '${table}.${key}' disappeared while building:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" == "available" ]]; then
      return 0
    fi
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo "❌ column '${table}.${key}' (${kind}) build ${status}:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "❌ timeout waiting for column '${table}.${key}' (status=${status})" >&2
  exit 1
}

ensure_table() {
  local table="$1" name="$2" perms="$3"
  local current
  current=$(api GET "/tablesdb/${DB}/tables/${table}")
  if has_error "$current"; then
    echo "📦 Creating table '${table}'..."
    local created
    created=$(api POST "/tablesdb/${DB}/tables" "$(jq -n \
      --arg id "$table" --arg name "$name" --argjson perms "$perms" \
      '{tableId:$id, name:$name, permissions:$perms, rowSecurity:false, enabled:true}')")
    if has_error "$created"; then
      echo "❌ create table '${table}' failed:" >&2
      echo "$created" | jq . >&2
      exit 1
    fi
    sleep 1
  else
    echo "🔄 Verifying/updating table '${table}' permissions..."
    local updated
    updated=$(api PUT "/tablesdb/${DB}/tables/${table}" "$(jq -n \
      --arg name "$(echo "$current" | jq -r '.name // .["$id"]')" \
      --argjson perms "$perms" \
      '{name:$name, permissions:$perms, rowSecurity:false, enabled:true}')")
    if has_error "$updated"; then
      echo "❌ update table '${table}' failed:" >&2
      echo "$updated" | jq . >&2
      exit 1
    fi
  fi
}

ensure_column() {
  local table="$1" key="$2" kind="$3" body="$4"
  local current
  current=$(api GET "/tablesdb/${DB}/tables/${table}/columns/${key}")
  if ! has_error "$current"; then
    local current_type status
    current_type=$(echo "$current" | jq -r '.type // "?"')
    if [[ "$current_type" != "$kind" ]]; then
      echo "❌ column '${table}.${key}' exists with type '${current_type}', expected '${kind}'" >&2
      exit 1
    fi
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" != "available" ]]; then
      wait_column_available "$table" "$key" "$kind"
    fi
    echo "  [skip] column '${key}' exists (${kind})"
    return 0
  fi
  echo "  [create] column '${key}' (${kind})"
  local created
  created=$(api POST "/tablesdb/${DB}/tables/${table}/columns/${kind}" "$body")
  if has_error "$created"; then
    echo "❌ create column '${table}.${key}' failed:" >&2
    echo "$created" | jq . >&2
    exit 1
  fi
  wait_column_available "$table" "$key" "$kind"
}

wait_index_available() {
  local table="$1" key="$2"
  local current status i=0
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
    if has_error "$current"; then
      echo "❌ index '${table}.${key}' disappeared while building:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" == "available" ]]; then
      return 0
    fi
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo "❌ index '${table}.${key}' build ${status}:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "❌ timeout waiting for index '${table}.${key}' (status=${status})" >&2
  exit 1
}

ensure_index() {
  local table="$1" key="$2" type="$3" columns="$4"
  local current
  current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
  if ! has_error "$current"; then
    local current_type
    current_type=$(echo "$current" | jq -r '.type // "?"')
    if [[ "$current_type" != "$type" ]]; then
      echo "❌ index '${table}.${key}' exists with type '${current_type}', expected '${type}'" >&2
      exit 1
    fi
    wait_index_available "$table" "$key"
    echo "  [skip] index '${key}' exists (${type})"
    return 0
  fi
  echo "  [create] index '${key}' (${type})"
  local created
  created=$(api POST "/tablesdb/${DB}/tables/${table}/indexes" "$(jq -n \
    --arg key "$key" --arg type "$type" --argjson cols "$columns" \
    '{key:$key, type:$type, columns:$cols}')")
  if has_error "$created"; then
    echo "❌ create index '${table}.${key}' failed:" >&2
    echo "$created" | jq . >&2
    exit 1
  fi
  wait_index_available "$table" "$key"
}

col_string() {
  # key size required [array]
  jq -n --arg key "$1" --argjson size "$2" --argjson required "$3" \
    --argjson array "${4:-false}" \
    '{key:$key, size:$size, required:$required, array:$array}'
}
col_mediumtext() {
  jq -n --arg key "$1" --argjson required "$2" \
    '{key:$key, required:$required, array:false}'
}
col_datetime() {
  jq -n --arg key "$1" --argjson required "$2" \
    '{key:$key, required:$required, array:false}'
}

echo "════════════════════════════════════════════════════════════"
echo " Provisioning news tables in database '${DB}'"
echo "════════════════════════════════════════════════════════════"

# ── announcements (existing, admin-managed, verify only) ───────────────
echo ""
echo "▸ announcements (verify only)"
ANNOUNCEMENTS=$(api GET "/tablesdb/${DB}/tables/announcements")
if has_error "$ANNOUNCEMENTS"; then
  echo "❌ required table 'announcements' is missing or unreadable in '${DB}':" >&2
  echo "$ANNOUNCEMENTS" | jq '{code, message, type}' >&2
  exit 1
fi
echo "  [ok] table exists: columns=$(echo "$ANNOUNCEMENTS" | jq '.columns | length'), indexes=$(echo "$ANNOUNCEMENTS" | jq '.indexes | length'), permissions=$(echo "$ANNOUNCEMENTS" | jq -c '."$permissions"')"

# ── news_updates (create/verify; public read, admin writes) ────────────
echo ""
echo "▸ news_updates"
ensure_table "news_updates" "News Updates" "$NEWS_PERMS"
ensure_column "news_updates" "title" "string" "$(col_string title 255 true)"
ensure_column "news_updates" "body" "mediumtext" "$(col_mediumtext body true)"
ensure_column "news_updates" "category" "string" "$(col_string category 120 false)"
ensure_column "news_updates" "townships" "string" "$(col_string townships 120 false true)"
ensure_column "news_updates" "sourceName" "string" "$(col_string sourceName 255 false)"
ensure_column "news_updates" "sourceUrl" "string" "$(col_string sourceUrl 2048 false)"
ensure_column "news_updates" "publishAt" "datetime" "$(col_datetime publishAt false)"
ensure_column "news_updates" "expiresAt" "datetime" "$(col_datetime expiresAt false)"
ensure_column "news_updates" "authorId" "string" "$(col_string authorId 36 false)"
ensure_index "news_updates" "by_publish_at" "key" '["publishAt"]'

# Verify anonymous/public read (release builds do not ship an API key).
echo ""
echo "▸ public read verification (no API key)"
PUBLIC_HTTP=""
PUBLIC_BODY=""
for attempt in 1 2 3 4 5; do
  PUBLIC_HTTP=$(curl -sS -o /tmp/news_updates_public_read.json -w '%{http_code}' \
    -X GET "${ENDPOINT}/tablesdb/${DB}/tables/news_updates/rows?limit=1" \
    -H "X-Appwrite-Project: ${PROJECT}")
  if [[ "$PUBLIC_HTTP" == "200" ]]; then
    break
  fi
  sleep 1
done
if [[ "$PUBLIC_HTTP" != "200" ]]; then
  echo "❌ anonymous read of '${DB}.news_updates' failed (HTTP ${PUBLIC_HTTP}):" >&2
  jq '{code, message, type}' /tmp/news_updates_public_read.json >&2 2>/dev/null || cat /tmp/news_updates_public_read.json >&2
  rm -f /tmp/news_updates_public_read.json
  exit 1
fi
PUBLIC_BODY=$(cat /tmp/news_updates_public_read.json)
rm -f /tmp/news_updates_public_read.json
echo "  [ok] anonymous read HTTP 200, rows=$(echo "$PUBLIC_BODY" | jq '.rows | length // 0')"

SUMMARY=$(api GET "/tablesdb/${DB}/tables/news_updates")
if has_error "$SUMMARY"; then
  echo "❌ failed to read final table summary:" >&2
  echo "$SUMMARY" | jq . >&2
  exit 1
fi

echo ""
echo "✅ Table '${DB}.news_updates' is ready:"
echo "$SUMMARY" | jq '{
  id: .["$id"],
  name,
  enabled,
  rowSecurity,
  permissions: .["$permissions"],
  columns: [.columns[] | {key, type, required, array, status}],
  indexes: [.indexes[] | {key, type, columns, status}]
}'
