#!/usr/bin/env bash
# Provision idempotent Appwrite indexes for orders, catalog and market queries.
#
# Safe to run repeatedly: existing indexes are verified and only missing ones
# are created. Run `tool/setup_farmer_sync_tables.sh` first on a fresh project
# so the tables/columns exist.
#
# Usage: tool/setup_backend_indexes.sh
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
    local status
    status=$(echo "$current" | jq -r '.status // "?"')
    if [[ "$status" != "available" ]]; then
      wait_index_available "$table" "$key"
    fi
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

ensure_table_exists() {
  local table="$1"
  local info
  info=$(api GET "/tablesdb/${DB}/tables/${table}")
  if has_error "$info"; then
    echo "❌ table '${table}' missing in database '${DB}': $(echo "$info" | jq -r '.message')" >&2
    echo "   Run tool/setup_farmer_sync_tables.sh first." >&2
    exit 1
  fi
}

echo "════════════════════════════════════════════════════════════"
echo " Provisioning backend indexes in database '${DB}'"
echo "════════════════════════════════════════════════════════════"

# ── shop_orders ─────────────────────────────────────────────────────────
echo ""
echo "▸ shop_orders"
ensure_table_exists "shop_orders"
ensure_index "shop_orders" "by_owner_created" "key" '["owner_user_id","created_at"]'
ensure_index "shop_orders" "by_owner_shop" "key" '["owner_user_id","shop_id"]'
ensure_index "shop_orders" "by_owner_shop_created" "key" '["owner_user_id","shop_id","created_at"]'
ensure_index "shop_orders" "by_order_id" "unique" '["order_id"]'

# ── products ────────────────────────────────────────────────────────────
echo ""
echo "▸ products"
ensure_table_exists "products"
ensure_index "products" "by_shopId" "key" '["shopId"]'
ensure_index "products" "by_categoryId" "key" '["categoryId"]'
ensure_index "products" "by_status" "key" '["status"]'
ensure_index "products" "by_shop_status" "key" '["shopId","status"]'
ensure_index "products" "search" "fulltext" '["searchText"]'

# ── shops ───────────────────────────────────────────────────────────────
echo ""
echo "▸ shops"
ensure_table_exists "shops"
ensure_index "shops" "by_ownerId" "key" '["ownerId"]'
ensure_index "shops" "by_township" "key" '["township"]'
ensure_index "shops" "by_status" "key" '["status"]'
ensure_index "shops" "by_status_township" "key" '["status","township"]'
ensure_index "shops" "search" "fulltext" '["searchText"]'

# ── produce_listings ────────────────────────────────────────────────────
echo ""
echo "▸ produce_listings"
ensure_table_exists "produce_listings"
ensure_index "produce_listings" "by_owner_user_id" "key" '["owner_user_id"]'
ensure_index "produce_listings" "by_town_id" "key" '["town_id"]'

# ── inventory_transactions ──────────────────────────────────────────────
echo ""
echo "▸ inventory_transactions"
ensure_table_exists "inventory_transactions"
ensure_index "inventory_transactions" "by_shopId" "key" '["shopId"]'
ensure_index "inventory_transactions" "by_productId" "key" '["productId"]'
ensure_index "inventory_transactions" "by_orderId" "key" '["orderId"]'

# ── Verify ──────────────────────────────────────────────────────────────
echo ""
echo "════════════════════════════════════════════════════════════"
echo " Verification"
echo "════════════════════════════════════════════════════════════"
FAIL=0
check_index() {
  local table="$1" key="$2" expected_type="$3"
  local info status type
  info=$(api GET "/tablesdb/${DB}/tables/${table}/indexes/${key}")
  if has_error "$info"; then
    echo "  ❌ ${table}.${key}: $(echo "$info" | jq -r '.message')"
    FAIL=1
    return
  fi
  status=$(echo "$info" | jq -r '.status // "?"')
  type=$(echo "$info" | jq -r '.type // "?"')
  if [[ "$status" != "available" || "$type" != "$expected_type" ]]; then
    echo "  ❌ ${table}.${key}: status=${status} type=${type} (expected available ${expected_type})"
    FAIL=1
    return
  fi
  echo "  ✅ ${table}.${key} (${type})"
}

check_index "shop_orders" "by_owner_created" "key"
check_index "shop_orders" "by_owner_shop" "key"
check_index "shop_orders" "by_owner_shop_created" "key"
check_index "shop_orders" "by_order_id" "unique"
check_index "products" "by_shopId" "key"
check_index "products" "by_categoryId" "key"
check_index "products" "by_status" "key"
check_index "products" "by_shop_status" "key"
check_index "products" "search" "fulltext"
check_index "shops" "by_ownerId" "key"
check_index "shops" "by_township" "key"
check_index "shops" "by_status" "key"
check_index "shops" "by_status_township" "key"
check_index "shops" "search" "fulltext"
check_index "produce_listings" "by_owner_user_id" "key"
check_index "produce_listings" "by_town_id" "key"
check_index "inventory_transactions" "by_shopId" "key"
check_index "inventory_transactions" "by_productId" "key"
check_index "inventory_transactions" "by_orderId" "key"

if [[ "$FAIL" -ne 0 ]]; then
  exit 1
fi
echo "✅ All backend indexes are ready."
