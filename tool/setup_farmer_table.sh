#!/usr/bin/env bash
set -euo pipefail

CONFIG=config/dart_defines.json
ACTION="${1:-create}"

if [[ ! -f "$CONFIG" ]]; then echo "❌ $CONFIG missing"; exit 1; fi
if ! command -v curl >/dev/null; then echo "❌ curl missing"; exit 1; fi
if ! command -v jq   >/dev/null; then echo "❌ jq missing";   exit 1; fi

ENDPOINT=$(jq -r '.APPWRITE_ENDPOINT   // "https://sgp.cloud.appwrite.io/v1"' "$CONFIG")
PROJECT=$( jq -r '.APPWRITE_PROJECT_ID // empty' "$CONFIG")
API_KEY=$( jq -r '.APPWRITE_API_KEY    // empty' "$CONFIG")
DB=$(      jq -r '.APPWRITE_DATABASE_ID // "agrilink"' "$CONFIG")
TABLE=farmer_observations

if [[ -z "$PROJECT" ]]; then echo "❌ no project id"; exit 1; fi
if [[ -z "$API_KEY" ]]; then echo "❌ no api key";    exit 1; fi

api() {
  local m="$1" p="$2" b="${3:-}"
  local -a args=(-sS -X "$m" "${ENDPOINT}${p}" \
    -H "X-Appwrite-Project: ${PROJECT}" \
    -H "X-Appwrite-Key: ${API_KEY}")
  if [[ -n "$b" ]]; then
    args+=(-H "Content-Type: application/json" -d "$b")
  fi
  curl "${args[@]}"
}

has_code() { echo "$1" | jq -e '.code' >/dev/null 2>&1; }
exists()   { api GET "/tablesdb/${DB}/tables/${TABLE}" | jq -e '."$id"' >/dev/null 2>&1; }

if [[ "$ACTION" == "--delete" || "$ACTION" == "delete" ]]; then
  if exists; then
    echo "🗑  Deleting $TABLE..."
    api DELETE "/tablesdb/${DB}/tables/${TABLE}" > /dev/null
    echo "  ✅"
  else
    echo "  (doesn't exist)"
  fi
  exit 0
fi

if [[ "$ACTION" == "--reset" || "$ACTION" == "reset" ]]; then
  if exists; then
    echo "🗑  Deleting old $TABLE..."
    api DELETE "/tablesdb/${DB}/tables/${TABLE}" > /dev/null
    echo "  ✅"
    sleep 2
  fi
fi

if exists; then
  echo "ℹ️  Table $TABLE exists. Use --reset to recreate."
  exit 0
fi

echo "📦 Creating $TABLE..."
R=$(api POST "/tablesdb/${DB}/tables" "$(jq -n --arg id "$TABLE" '{
  tableId: $id,
  name: "Farmer Observations",
  permissions: ["create(\"any\")", "read(\"label:superadmin\")", "read(\"label:departmentadmin\")"],
  rowSecurity: true,
  enabled: true
}')")
if has_code "$R"; then
  echo "❌ create failed:"
  echo "$R" | jq .
  exit 1
fi
echo "  ✅"

add_col() {
  local kind="$1" body="$2" key
  key=$(echo "$body" | jq -r '.key')
  printf "  ➕ %-12s (%s) ... " "$key" "$kind"

  local r
  r=$(api POST "/tablesdb/${DB}/tables/${TABLE}/columns/${kind}" "$body")
  if has_code "$r"; then
    echo ""
    echo "    ❌ POST failed"
    echo "    body: $body"
    echo "$r" | jq . | sed 's/^/      /'
    exit 1
  fi

  local i=0 status=""
  while [[ $i -lt 60 ]]; do
    r=$(api GET "/tablesdb/${DB}/tables/${TABLE}/columns/${key}")
    if has_code "$r"; then
      echo ""
      echo "    ❌ GET failed during poll:"
      echo "$r" | jq . | sed 's/^/      /'
      exit 1
    fi
    status=$(echo "$r" | jq -r '.status // "?"')
    if [[ "$status" == "available" ]]; then
      echo "✅"
      return 0
    fi
    if [[ "$status" == "failed" || "$status" == "stuck" ]]; then
      echo ""
      echo "    ❌ build $status:"
      echo "$r" | jq . | sed 's/^/      /'
      exit 1
    fi
    sleep 1
    ((i++)) || true
  done
  echo "⚠️  timeout (status=$status)"
}

echo ""
echo "🔨 Columns:"
add_col "string"   "$(jq -n '{key:"userId",   size:36,   required:true,  array:false}')"
add_col "integer"  "$(jq -n '{key:"localId",              required:false, array:false}')"
add_col "string"   "$(jq -n '{key:"title",    size:200,  required:true,  array:false}')"
add_col "string"   "$(jq -n '{key:"body",     size:2000, required:true,  array:false}')"
add_col "string"   "$(jq -n '{key:"cropType", size:64,   required:true,  array:false}')"
add_col "float"   '{"key":"lat","required":false,"array":false,"min":-90,"max":90}'
add_col "float"   '{"key":"lng","required":false,"array":false,"min":-180,"max":180}'
add_col "datetime" "$(jq -n '{key:"createdAt", required:true,  array:false}')"
add_col "datetime" "$(jq -n '{key:"updatedAt", required:true,  array:false}')"
add_col "datetime" "$(jq -n '{key:"syncedAt",  required:false, array:false}')"

add_idx() {
  local k="$1" t="$2" c="$3"
  printf "  ➕ %-20s (%s on %s) ... " "$k" "$t" "$c"
  local r
  r=$(api POST "/tablesdb/${DB}/tables/${TABLE}/indexes" \
    "$(jq -n --arg k "$k" --arg t "$t" --argjson c "$c" '{key:$k,type:$t,columns:$c}')")
  if has_code "$r"; then
    echo ""
    echo "$r" | jq . | sed 's/^/      /'
    exit 1
  fi
  echo "✅"
}

echo ""
echo "🔨 Indexes:"
add_idx "by_userId"         "key" '["userId"]'
add_idx "by_userId_updated" "key" '["userId","updatedAt"]'

echo ""
echo "🔎 Verify:"
F=$(api GET "/tablesdb/${DB}/tables/${TABLE}")
if has_code "$F"; then
  echo "❌ $F"
  exit 1
fi
echo "  columns     : $(echo "$F" | jq '.columns | length') / 10"
echo "  indexes     : $(echo "$F" | jq '.indexes | length') / 2"
echo "  rowSecurity : $(echo "$F" | jq -r '.rowSecurity')"
echo "  permissions : $(echo "$F" | jq -c '."$permissions"')"
echo "✅ Done"
