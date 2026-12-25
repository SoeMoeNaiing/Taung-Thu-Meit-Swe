#!/usr/bin/env bash
# Provision the Appwrite tables used for cross-device farmer recovery & sync.
#
# Creates/updates:
#   farmer_profiles      (existing table: open anon access + phone/locale/place)
#   farmer_observations  (field notes pushed from the local Drift DB)
#   disease_detections   (cloud scan history)
#   ai_detection_logs    (diagnostic scan logs)
#   shop_orders          (shop checkout receipts)
#   produce_listings     (farmers' market listings + owner_user_id)
#
# Release builds ship without APPWRITE_API_KEY, so every table gets anonymous
# read/create/update/delete permissions with rowSecurity disabled. The 6-char
# recovery code remains the secret used to look up a farmer's profile.
#
# Usage: tool/setup_farmer_sync_tables.sh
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

ANY_PERMS='["read(\"any\")","create(\"any\")","update(\"any\")","delete(\"any\")"]'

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
    echo "🔄 Updating table '${table}' permissions..."
    local updated
    updated=$(api PUT "/tablesdb/${DB}/tables/${table}" "$(jq -n \
      --arg name "$(echo "$current" | jq -r '.name')" \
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
    echo "  [skip] column '${key}' exists"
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
  local i=0 status=""
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${table}/columns/${key}")
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" == "available" ]]; then
      return 0
    fi
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo "❌ column '${table}.${key}' build ${status}:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "❌ timeout waiting for '${table}.${key}' (status=${status})" >&2
  exit 1
}

ensure_index() {
  local table="$1" key="$2" type="$3" columns="$4"
  local current
  current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
  if ! has_error "$current"; then
    echo "  [skip] index '${key}' exists"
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
  local i=0 status=""
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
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

drop_index() {
  local table="$1" key="$2"
  local current
  current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
  if has_error "$current"; then
    echo "  [skip] index '${key}' absent"
    return 0
  fi
  echo "  [drop] index '${key}'"
  local removed
  removed=$(api DELETE "/tablesdb/${DB}/tables/${table}/indexes/${key}")
  if has_error "$removed"; then
    echo "❌ drop index '${table}.${key}' failed:" >&2
    echo "$removed" | jq . >&2
    exit 1
  fi
  local i=0 status=""
  while [[ $i -lt 60 ]]; do
    current=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
    if has_error "$current"; then
      return 0
    fi
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo "❌ index '${table}.${key}' drop ${status}:" >&2
      echo "$current" | jq . >&2
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "❌ timeout waiting for index drop '${table}.${key}'" >&2
  exit 1
}

backfill_observation_local_keys() {
  local table="farmer_observations"
  local res
  res=$(api GET "/tablesdb/${DB}/tables/${table}/rows?limit=100")
  if has_error "$res"; then
    echo "❌ list rows '${table}' failed:" >&2
    echo "$res" | jq . >&2
    exit 1
  fi
  local count=0
  local ids
  ids=$(echo "$res" | jq -r '.rows[] | select((.localKey // "") == "") | .["$id"]')
  for id in $ids; do
    local row lid key
    row=$(echo "$res" | jq -c --arg id "$id" '.rows[] | select(.["$id"] == $id)')
    lid=$(echo "$row" | jq -r '.localId // empty')
    key="legacy-${lid:-$id}"
    local updated
    updated=$(api PATCH "/tablesdb/${DB}/tables/${table}/rows/${id}" \
      "$(jq -n --arg k "$key" '{data:{localKey:$k}}')")
    if has_error "$updated"; then
      echo "❌ backfill localKey on '${id}' failed:" >&2
      echo "$updated" | jq . >&2
      exit 1
    fi
    count=$((count + 1))
  done
  echo "  [backfill] localKey on ${count} existing observation row(s)"
}

col_string() {
  # key size required [array]
  jq -n --arg key "$1" --argjson size "$2" --argjson required "$3" \
    --argjson array "${4:-false}" \
    '{key:$key, size:$size, required:$required, array:$array}'
}
col_int() {
  jq -n --arg key "$1" --argjson required "$2" \
    --argjson min "${3:-null}" --argjson max "${4:-null}" '
    {key:$key, required:$required, array:false}
    + (if $min != null then {min:$min} else {} end)
    + (if $max != null then {max:$max} else {} end)'
}
col_float() {
  col_int "$@"
}
col_bool() {
  jq -n --arg key "$1" --argjson required "$2" \
    '{key:$key, required:$required, array:false}'
}
col_datetime() {
  jq -n --arg key "$1" --argjson required "$2" \
    '{key:$key, required:$required, array:false}'
}
col_enum() {
  jq -n --arg key "$1" --argjson elements "$2" --argjson required "$3" \
    '{key:$key, elements:$elements, required:$required, array:false}'
}

echo "════════════════════════════════════════════════════════════"
echo " Provisioning farmer sync tables in database '${DB}'"
echo "════════════════════════════════════════════════════════════"

# ── farmer_profiles (existing; keep admin reads, add anonymous access) ──
echo ""
echo "▸ farmer_profiles"
PROFILE_PERMS='["read(\"label:superadmin\")","read(\"label:departmentadmin\")","read(\"any\")","create(\"any\")","update(\"any\")","delete(\"any\")"]'
ensure_table "farmer_profiles" "farmer_profiles" "$PROFILE_PERMS"
ensure_column "farmer_profiles" "farmer_phone" "string" "$(col_string farmer_phone 32 false)"
ensure_column "farmer_profiles" "locale_code" "string" "$(col_string locale_code 8 false)"
ensure_column "farmer_profiles" "place_en" "string" "$(col_string place_en 255 false)"
ensure_column "farmer_profiles" "place_my" "string" "$(col_string place_my 255 false)"

# ── farmer_observations ─────────────────────────────────────────────────
echo ""
echo "▸ farmer_observations"
ensure_table "farmer_observations" "Farmer Observations" "$ANY_PERMS"
ensure_column "farmer_observations" "userId" "string" "$(col_string userId 64 true)"
ensure_column "farmer_observations" "localKey" "string" "$(col_string localKey 128 false)"
ensure_column "farmer_observations" "title" "string" "$(col_string title 255 true)"
ensure_column "farmer_observations" "body" "string" "$(col_string body 4000 true)"
ensure_column "farmer_observations" "cropType" "string" "$(col_string cropType 128 true)"
ensure_column "farmer_observations" "createdAt" "datetime" "$(col_datetime createdAt true)"
ensure_column "farmer_observations" "updatedAt" "datetime" "$(col_datetime updatedAt true)"
ensure_column "farmer_observations" "syncedAt" "datetime" "$(col_datetime syncedAt false)"
ensure_column "farmer_observations" "lat" "float" "$(col_float lat false -90 90)"
ensure_column "farmer_observations" "lng" "float" "$(col_float lng false -180 180)"
backfill_observation_local_keys
# Legacy table used an integer localId with a unique (userId, localId) index.
# That collides when two devices restore the same farmer profile, so move
# uniqueness to the device-prefixed string localKey.
drop_index "farmer_observations" "idx_user_local"
drop_index "farmer_observations" "by_user_updated"
ensure_index "farmer_observations" "idx_user_localkey" "unique" '["userId","localKey"]'
ensure_index "farmer_observations" "by_user_updated" "key" '["userId","updatedAt"]'

# ── disease_detections ──────────────────────────────────────────────────
echo ""
echo "▸ disease_detections"
ensure_table "disease_detections" "Disease Detections" "$ANY_PERMS"
ensure_column "disease_detections" "userId" "string" "$(col_string userId 64 true)"
ensure_column "disease_detections" "imageName" "string" "$(col_string imageName 512 true)"
ensure_column "disease_detections" "plant" "string" "$(col_string plant 255 true)"
ensure_column "disease_detections" "isHealthy" "boolean" "$(col_bool isHealthy true)"
ensure_column "disease_detections" "disease" "string" "$(col_string disease 512 true)"
ensure_column "disease_detections" "confidence" "float" "$(col_float confidence true 0 1)"
ensure_column "disease_detections" "symptoms" "string" "$(col_string symptoms 255 false true)"
ensure_column "disease_detections" "treatment" "string" "$(col_string treatment 4000 true)"
ensure_column "disease_detections" "prevention" "string" "$(col_string prevention 4000 true)"
ensure_column "disease_detections" "medications" "string" "$(col_string medications 16000 true)"
ensure_column "disease_detections" "rawResponse" "string" "$(col_string rawResponse 100000 false)"
ensure_column "disease_detections" "model" "string" "$(col_string model 255 true)"
ensure_column "disease_detections" "createdAt" "datetime" "$(col_datetime createdAt true)"
ensure_index "disease_detections" "by_user_created" "key" '["userId","createdAt"]'

# ── ai_detection_logs ───────────────────────────────────────────────────
echo ""
echo "▸ ai_detection_logs"
ensure_table "ai_detection_logs" "AI Detection Logs" "$ANY_PERMS"
ensure_column "ai_detection_logs" "userId" "string" "$(col_string userId 64 true)"
ensure_column "ai_detection_logs" "imageName" "string" "$(col_string imageName 512 true)"
ensure_column "ai_detection_logs" "model" "string" "$(col_string model 255 true)"
ensure_column "ai_detection_logs" "httpStatus" "integer" "$(col_int httpStatus false)"
ensure_column "ai_detection_logs" "finishReason" "string" "$(col_string finishReason 128 false)"
ensure_column "ai_detection_logs" "promptTokens" "integer" "$(col_int promptTokens false)"
ensure_column "ai_detection_logs" "completionTokens" "integer" "$(col_int completionTokens false)"
ensure_column "ai_detection_logs" "reasoningTokens" "integer" "$(col_int reasoningTokens false)"
ensure_column "ai_detection_logs" "durationMs" "integer" "$(col_int durationMs false)"
ensure_column "ai_detection_logs" "parseSuccess" "boolean" "$(col_bool parseSuccess false)"
ensure_column "ai_detection_logs" "errorMessage" "string" "$(col_string errorMessage 4000 false)"
ensure_column "ai_detection_logs" "rawContent" "string" "$(col_string rawContent 65535 false)"
ensure_column "ai_detection_logs" "createdAt" "datetime" "$(col_datetime createdAt true)"
ensure_index "ai_detection_logs" "by_user_created" "key" '["userId","createdAt"]'

# ── shop_orders ─────────────────────────────────────────────────────────
echo ""
echo "▸ shop_orders"
ensure_table "shop_orders" "Shop Orders" "$ANY_PERMS"
ensure_column "shop_orders" "order_id" "string" "$(col_string order_id 128 true)"
ensure_column "shop_orders" "owner_user_id" "string" "$(col_string owner_user_id 128 true)"
ensure_column "shop_orders" "shop_id" "string" "$(col_string shop_id 128 true)"
ensure_column "shop_orders" "item_id" "string" "$(col_string item_id 128 true)"
ensure_column "shop_orders" "quantity" "integer" "$(col_int quantity true 1 null)"
ensure_column "shop_orders" "total_mmk" "integer" "$(col_int total_mmk true 0 null)"
ensure_column "shop_orders" "status" "string" "$(col_string status 32 true)"
ensure_column "shop_orders" "created_at" "datetime" "$(col_datetime created_at true)"
ensure_column "shop_orders" "farmer_phone" "string" "$(col_string farmer_phone 32 false)"
ensure_column "shop_orders" "region_id" "string" "$(col_string region_id 64 false)"
ensure_column "shop_orders" "town_id" "string" "$(col_string town_id 64 false)"
ensure_index "shop_orders" "by_owner_created" "key" '["owner_user_id","created_at"]'
ensure_index "shop_orders" "by_owner_shop" "key" '["owner_user_id","shop_id"]'

# ── produce_listings ────────────────────────────────────────────────────
echo ""
echo "▸ produce_listings"
ensure_table "produce_listings" "Produce Listings" "$ANY_PERMS"
ensure_column "produce_listings" "product" "string" "$(col_string product 80 true)"
ensure_column "produce_listings" "contact" "string" "$(col_string contact 24 true)"
ensure_column "produce_listings" "condition" "enum" "$(col_enum condition '["dry","wet"]' true)"
ensure_column "produce_listings" "price_unit" "enum" "$(col_enum price_unit '["viss","tin"]' true)"
ensure_column "produce_listings" "price_mmk" "integer" "$(col_int price_mmk true 1 1000000000)"
ensure_column "produce_listings" "quantity_viss" "float" "$(col_float quantity_viss true 0.001 15000000)"
ensure_column "produce_listings" "seller_name" "string" "$(col_string seller_name 80 false)"
ensure_column "produce_listings" "photo_id" "string" "$(col_string photo_id 36 false)"
ensure_column "produce_listings" "stock_unit" "enum" "$(col_enum stock_unit '["viss","tin"]' false)"
ensure_column "produce_listings" "latitude" "float" "$(col_float latitude false -90 90)"
ensure_column "produce_listings" "longitude" "float" "$(col_float longitude false -180 180)"
ensure_column "produce_listings" "town_id" "string" "$(col_string town_id 64 false)"
ensure_column "produce_listings" "owner_user_id" "string" "$(col_string owner_user_id 128 false)"
ensure_index "produce_listings" "by_owner_user_id" "key" '["owner_user_id"]'
ensure_index "produce_listings" "by_town_id" "key" '["town_id"]'

# ── Verify ──────────────────────────────────────────────────────────────
echo ""
echo "════════════════════════════════════════════════════════════"
echo " Verification"
echo "════════════════════════════════════════════════════════════"
FAIL=0
for table in farmer_profiles farmer_observations disease_detections ai_detection_logs shop_orders produce_listings; do
  info=$(api GET "/tablesdb/${DB}/tables/${table}")
  if has_error "$info"; then
    echo "❌ ${table}: $(echo "$info" | jq -r '.message')"
    FAIL=1
    continue
  fi
  pending=$(echo "$info" | jq '[.columns[] | select(.status != "available")] | length')
  idx_pending=$(echo "$info" | jq '[.indexes[]? | select(.status != "available")] | length')
  cols=$(echo "$info" | jq '.columns | length')
  idx=$(echo "$info" | jq '.indexes | length')
  rowsec=$(echo "$info" | jq -r '.rowSecurity')
  perms=$(echo "$info" | jq -c '."$permissions"')
  echo "  ${table}: columns=${cols} indexes=${idx} rowSecurity=${rowsec} pendingCols=${pending} pendingIdx=${idx_pending}"
  echo "    permissions=${perms}"
  if [[ "$pending" != "0" || "$idx_pending" != "0" ]]; then
    echo "    ❌ some columns/indexes are not available yet"
    FAIL=1
  fi
done
if [[ "$FAIL" -ne 0 ]]; then
  exit 1
fi
echo "✅ All farmer sync tables are ready."
