#!/usr/bin/env bash
# verify_sync.sh — Verify the Observation -> Appwrite sync path end-to-end.
#
# Usage (from project root):
#   ./tool/verify_sync.sh             # static code checks + READ-ONLY live backend checks
#   ./tool/verify_sync.sh --static    # static code checks only (no network, no API key read)
#   ./tool/verify_sync.sh --push      # + push probe: creates a throwaway user, tries the
#                                     #   exact call the app makes, prints the real error,
#                                     #   then deletes the test user/row (unless --keep)
#   ./tool/verify_sync.sh --push --keep
#
# Requirements: bash, curl, jq.  The API key is read from config/dart_defines.json
# and is never printed (only a masked prefix + length, like inspect_appwrite.sh).
# Read-only mode changes nothing on the server. --push creates 1 test user and
# (if the call succeeds) 1 test row, both deleted afterwards unless --keep.

set -uo pipefail

MODE="live"
PUSH=0
KEEP=0
for a in "$@"; do
  case "$a" in
    --static) MODE="static" ;;
    --push)   PUSH=1 ;;
    --keep)   KEEP=1 ;;
    *) echo "unknown arg: $a (try --static | --push | --keep)"; exit 2 ;;
  esac
done
if [ "$PUSH" -eq 1 ]; then MODE="live"; fi

cd "$(dirname "$0")/.." || exit 1
CFG="config/dart_defines.json"
SYNC_SVC="lib/core/services/sync/appwrite_observation_sync_service.dart"
CONFIG_DART="lib/core/config/appwrite_config.dart"
MANIFEST="android/app/src/main/AndroidManifest.xml"

PASS_N=0; FAIL_N=0; WARN_N=0
ok()   { PASS_N=$((PASS_N+1)); printf "  PASS  %s\n" "$1"; }
bad()  { FAIL_N=$((FAIL_N+1)); printf "  FAIL  %s\n" "$1"; }
warn() { WARN_N=$((WARN_N+1)); printf "  WARN  %s\n" "$1"; }
info() { printf "        %s\n" "$1"; }
sect() { printf "\n=== %s ===\n" "$1"; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ---------------------------------------------------------------- static ----
sect "1) STATIC CODE CHECKS (no network)"

if [ -f "$CFG" ] && command -v jq >/dev/null 2>&1; then
  CFG_PROJECT=$(jq -r '.APPWRITE_PROJECT_ID // empty' "$CFG")
  CFG_DB=$(jq -r '.APPWRITE_DATABASE_ID // "agrilink"' "$CFG")
  CFG_ENDPOINT=$(jq -r '.APPWRITE_ENDPOINT // "https://sgp.cloud.appwrite.io/v1"' "$CFG")
  cfg_keys=$(jq -r 'keys | join(",")' "$CFG")
  info "config/dart_defines.json keys: $cfg_keys  (values hidden)"
  case ",$cfg_keys," in
    *",APPWRITE_OBSERVATIONS_TABLE_ID,"*|*",APPWRITE_OBSERVATIONS_COLLECTION_ID,"*)
      ok "dart-defines sets an observations table/collection id" ;;
    *) bad "dart-defines sets NO observations table/collection id -> code default is used" ;;
  esac
  if git ls-files --error-unmatch "$CFG" >/dev/null 2>&1; then
    bad "$CFG is TRACKED BY GIT despite containing an API key -> rotate key, untrack file"
  else
    ok "$CFG is not tracked by git"
  fi
else
  CFG_PROJECT=""; CFG_DB="agrilink"; CFG_ENDPOINT="https://sgp.cloud.appwrite.io/v1"
  warn "jq missing or $CFG missing — live checks will be limited"
  [ -f "$CONFIG_DART" ] && CFG_DB=$(grep -oE "databaseId.*defaultValue: '[^']+'" "$CONFIG_DART" | grep -oE "'[^']+'" | tr -d "'") ; CFG_DB="${CFG_DB:-agrilink}"
fi

CODE_PROJECT=$(grep -A2 "static const String projectId" "$CONFIG_DART" 2>/dev/null | grep -oE "defaultValue: '[^']+'" | grep -oE "'[^']+'" | tr -d "'")
CODE_TABLE=$(grep -A2 "observationsCollectionId" "$CONFIG_DART" 2>/dev/null | grep -oE "defaultValue: '[^']+'" | grep -oE "'[^']+'" | tr -d "'")
CODE_TABLE="${CODE_TABLE:-observations}"
info "code default projectId        : ${CODE_PROJECT:-<none>}"
info "config dart-defines projectId : ${CFG_PROJECT:-<none>}"
info "code default observations id  : $CODE_TABLE"
if [ -n "$CFG_PROJECT" ] && [ "$CODE_PROJECT" != "$CFG_PROJECT" ]; then
  bad "PROJECT ID MISMATCH: without --dart-define-from-file the app talks to project '$CODE_PROJECT'"
else
  ok "project id in code default matches config"
fi

if grep -q "createDocument" "$SYNC_SVC" 2>/dev/null; then
  APP_API="legacy"; info "app uses Databases.createDocument (legacy /databases/{db}/collections/{id}/documents)"
elif grep -q "createRow" "$SYNC_SVC" 2>/dev/null; then
  APP_API="tablesdb"; info "app uses TablesDB.createRow (/tablesdb/{db}/tables/{id}/rows)"
else
  APP_API="unknown"; warn "could not tell which API the sync service uses"
fi

PAYLOAD_KEYS=$(grep -oE "'(userId|localId|title|body|cropType|lat|lng|createdAt|updatedAt|syncedAt)'" "$SYNC_SVC" 2>/dev/null | sort -u | tr -d "'" | tr '\n' ' ')
info "payload keys sent by app: $PAYLOAD_KEYS"
for req_key in localId syncedAt; do
  if ! grep -q "'$req_key'" "$SYNC_SVC" 2>/dev/null; then
    warn "app never sends '$req_key' (setup_farmer_observations.sh marks localId REQUIRED -> 400 on every row)"
  fi
done

if grep -q 'android.permission.INTERNET' "$MANIFEST" 2>/dev/null; then
  ok "INTERNET permission present in main AndroidManifest (release builds can network)"
else
  bad "NO INTERNET permission in $MANIFEST -> release APK cannot reach Appwrite (debug manifest has it, release does not)"
fi

n_offline=$(grep -rn "FeatureFlags.offlineSync" lib/ --include="*.dart" 2>/dev/null | grep -v "flags/feature_flags.dart" | wc -l | tr -d ' ')
info "FeatureFlags.offlineSync is read in $n_offline place(s) outside its definition (0 = dead flag)"
if grep -q "currentRecoveryCodeProvider" lib/features/home/home_screen.dart 2>/dev/null \
   && grep -q "LocalRecoveryCodeService" lib/core/services/recovery/recovery_code_provider.dart 2>/dev/null; then
  warn "UI displays the LOCAL recovery code (LocalRecoveryCodeService) but the Appwrite account was created with AppwriteAuthService's own code — displayed code likely cannot sign in elsewhere"
fi
if grep -q "if (result.isNewAccount)" lib/core/services/auth/auth_providers.dart 2>/dev/null; then
  warn "guest->real reassignUser runs ONLY for brand-new accounts; restored/returning users orphan guest rows"
fi

if [ "$MODE" = "static" ]; then
  sect "SUMMARY (static only)"
  printf "PASS=%s FAIL=%s WARN=%s\n" "$PASS_N" "$FAIL_N" "$WARN_N"
  [ "$FAIL_N" -eq 0 ] || exit 1
  exit 0
fi

# ------------------------------------------------------------------ live ----
command -v curl >/dev/null || { echo "curl missing"; exit 1; }
command -v jq   >/dev/null || { echo "jq missing"; exit 1; }
[ -f "$CFG" ] || { echo "$CFG missing"; exit 1; }

EP=$(jq -r '.APPWRITE_ENDPOINT // "https://sgp.cloud.appwrite.io/v1"' "$CFG")
PJ=$(jq -r '.APPWRITE_PROJECT_ID // empty' "$CFG")
KEY=$(jq -r '.APPWRITE_API_KEY // empty' "$CFG")
DB=$(jq -r '.APPWRITE_DATABASE_ID // "agrilink"' "$CFG")
[ -n "$PJ" ] && [ -n "$KEY" ] || { echo "APPWRITE_PROJECT_ID / APPWRITE_API_KEY missing in $CFG"; exit 1; }

sect "2) LIVE BACKEND CHECKS (read-only GETs, API key never printed)"
info "endpoint=$EP project=$PJ database=$DB apiKey=${KEY:0:8}... (len=${#KEY})"
AUTH=(-H "X-Appwrite-Project: $PJ" -H "X-Appwrite-Key: $KEY")

http() { # http METHOD PATH OUTFILE  -> echoes http code
  curl -s -o "$3" -w "%{http_code}" -X "$1" "${EP}$2" "${AUTH[@]}"
}
err_of() { jq -r '.message // empty' "$1" 2>/dev/null; }

code=$(http GET "/databases/$DB" "$WORK/db.json")
if [ "$code" = "200" ]; then
  ok "database '$DB' exists (type=$(jq -r '.type // "?"' "$WORK/db.json"))"
else
  bad "GET /databases/$DB -> HTTP $code $(err_of "$WORK/db.json")"
fi

code=$(http GET "/tablesdb/$DB/tables?limit=100" "$WORK/tables.json")
TABLES_FOUND=""
if [ "$code" = "200" ]; then
  TABLES_FOUND=$(jq -r '[.tables[]["$id"] | select(test("farmer|observ";"i"))] | join(", ")' "$WORK/tables.json")
  ok "GET /tablesdb/$DB/tables -> HTTP 200, total=$(jq -r '.total' "$WORK/tables.json"); farmer/observations-like tables: ${TABLES_FOUND:-<none>}"
else
  warn "GET /tablesdb/$DB/tables -> HTTP $code $(err_of "$WORK/tables.json") (key may lack tables.read scope)"
fi

# Candidate target ids: code default + the two candidate names from the setup scripts.
CANDIDATES=$(printf "%s\n" "$CODE_TABLE" "farmer_observations" "observations" | awk '!seen[$0]++')
TABLE_ID_FOUND=""; COLL_ID_FOUND=""
TABLE_JSON=""; COLL_JSON=""
for T in $CANDIDATES; do
  c=$(http GET "/tablesdb/$DB/tables/$T" "$WORK/t_$T.json")
  if [ "$c" = "200" ]; then
    TABLE_ID_FOUND="$T"; TABLE_JSON="$WORK/t_$T.json"
    ok "TablesDB table '$T' EXISTS (rowSecurity=$(jq -r '.rowSecurity' "$TABLE_JSON"), permissions=$(jq -c '."$permissions"' "$TABLE_JSON"))"
    info "columns:"; jq -r '.columns[] | "    - \(.key) type=\(.type) required=\(.required) \(if .size then "size=\(.size)" else "" end) status=\(.status)"' "$TABLE_JSON"
    info "indexes:"; jq -r '.indexes[]? | "    - \(.key) type=\(.type) status=\(.status) cols=\(.columns|join(","))"' "$TABLE_JSON"
    if jq -e '.columns[] | select(.status != "available")' "$TABLE_JSON" >/dev/null 2>&1; then
      bad "table '$T' has columns not yet 'available' (still processing or failed) -> inserts will fail"
    fi
    rc=$(http GET "/tablesdb/$DB/tables/$T/rows?limit=1" "$WORK/r_$T.json")
    [ "$rc" = "200" ] && info "rows in '$T': $(jq -r '.total' "$WORK/r_$T.json")" || info "row count check -> HTTP $rc $(err_of "$WORK/r_$T.json")"
  else
    info "TablesDB table '$T' -> HTTP $c $(err_of "$WORK/t_$T.json")"
  fi
  c=$(http GET "/databases/$DB/collections/$T" "$WORK/c_$T.json")
  if [ "$c" = "200" ]; then
    COLL_ID_FOUND="$T"; COLL_JSON="$WORK/c_$T.json"
    ok "Legacy collection '$T' EXISTS (permissions=$(jq -c '."$permissions"' "$COLL_JSON"))"
    info "attributes:"; jq -r '.attributes[] | "    - \(.key) type=\(.type) required=\(.required) \(if .size then "size=\(.size)" else "" end) status=\(.status)"' "$COLL_JSON"
  else
    info "Legacy collection '$T' -> HTTP $c $(err_of "$WORK/c_$T.json")"
  fi
done

# Cross-check: does the API the app calls match a target that actually exists?
if [ "$APP_API" = "legacy" ]; then
  if [ -z "$COLL_ID_FOUND" ] && [ -n "$TABLE_ID_FOUND" ]; then
    bad "APP/API MISMATCH: app calls legacy createDocument(collection='$CODE_TABLE') but only TablesDB table '$TABLE_ID_FOUND' exists -> 404"
  elif [ -z "$COLL_ID_FOUND" ]; then
    bad "TARGET MISSING: no legacy collection '$CODE_TABLE' and no TablesDB candidate table found -> every push 404s"
  else ok "app legacy target collection '$COLL_ID_FOUND' exists"; fi
elif [ "$APP_API" = "tablesdb" ]; then
  if [ -z "$TABLE_ID_FOUND" ]; then bad "TARGET MISSING: app calls TablesDB but no candidate table exists -> every push 404s"
  else ok "app TablesDB target table '$TABLE_ID_FOUND' exists"; fi
fi

# Cross-check: required columns vs payload the app actually sends.
check_schema() { # $1=jsonfile $2=jqpath(columns|attributes) $3=label
  local req missing="" k
  req=$(jq -r ".${2}[] | select(.required==true) | .key" "$1" 2>/dev/null)
  for k in $req; do
    grep -q "'$k'" "$SYNC_SVC" 2>/dev/null || missing="$missing $k"
  done
  if [ -n "$missing" ]; then
    bad "$3 has REQUIRED column(s) the app never sends:$missing -> 400 Invalid document structure"
  else
    ok "$3 required columns are all sent by the app"
  fi
}
[ -n "$TABLE_JSON" ] && check_schema "$TABLE_JSON" "columns" "table '$TABLE_ID_FOUND'"
[ -n "$COLL_JSON" ]  && check_schema "$COLL_JSON" "attributes" "collection '$COLL_ID_FOUND'"

# ------------------------------------------------------------------ push ----
if [ "$PUSH" -eq 1 ]; then
  sect "3) PUSH PROBE (creates 1 throwaway user; deletes it + test row unless --keep)"
  command -v python3 >/dev/null 2>&1 && TS_Z=$(python3 -c "import datetime;print(datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z'))") || TS_Z=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  UNIQ=$(head -c 10 /dev/urandom | od -An -tx1 | tr -d ' \n')
  EMAIL="verify-sync-$UNIQ@local.taungthu.app"
  PASSWD="Verify-Sync-123!"
  JAR="$WORK/cookies.txt"; : > "$JAR"
  PROJ=(-H "X-Appwrite-Project: $PJ" -H "Content-Type: application/json")

  code=$(curl -s -o "$WORK/acct.json" -w "%{http_code}" -X POST "$EP/account" "${PROJ[@]}" \
    -d "{\"userId\":\"$UNIQ\",\"email\":\"$EMAIL\",\"password\":\"$PASSWD\",\"name\":\"verify-sync probe\"}")
  USERID=$(jq -r '."$id" // empty' "$WORK/acct.json" 2>/dev/null)
  if [ "$code" != "201" ] || [ -z "$USERID" ]; then
    bad "probe user create -> HTTP $code $(err_of "$WORK/acct.json")  (if 401/400: email/password auth may be disabled in this project)"
    info "app auth uses the same email/password flow, so the app would hit the same failure"
  else
    ok "probe user created ($USERID) — email/password auth IS enabled"
    code=$(curl -s -o "$WORK/sess.json" -w "%{http_code}" -X POST "$EP/account/sessions/email" "${PROJ[@]}" -c "$JAR" \
      -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWD\"}")
    if [ "$code" != "201" ]; then
      bad "probe session create -> HTTP $code $(err_of "$WORK/sess.json")"
    else
      ok "probe session created (this is what the app's bootstrap does)"
      NOW_Z="$TS_Z"
      APP_PAYLOAD=$(jq -n --arg uid "$USERID" --arg ts "$NOW_Z" \
        '{userId:$uid, title:"Verify probe (app-exact)", body:"verify-sync probe row - safe to delete", cropType:"rice", createdAt:$ts, updatedAt:$ts}')
      PERMS="[\"read(\\\"user:$USERID\\\")\",\"update(\\\"user:$USERID\\\")\",\"delete(\\\"user:$USERID\\\")\"]"
      ROWID=$(head -c 10 /dev/urandom | od -An -tx1 | tr -d ' \n')
      CREATED_ID=""

      if [ -n "$TABLE_ID_FOUND" ]; then
        info "-- probe A: TablesDB createRow on '$TABLE_ID_FOUND' with APP-EXACT payload (no localId)"
        body=$(jq -n --arg id "$ROWID" --argjson data "$APP_PAYLOAD" --argjson perms "$PERMS" '{rowId:$id, data:$data, permissions:$perms}')
        code=$(curl -s -o "$WORK/pushA.json" -w "%{http_code}" -X POST "$EP/tablesdb/$DB/tables/$TABLE_ID_FOUND/rows" "${PROJ[@]}" -b "$JAR" -d "$body")
        if [ "$code" = "201" ]; then ok "TablesDB createRow HTTP 201 id=$(jq -r '."$id"' "$WORK/pushA.json")"; CREATED_ID=$(jq -r '."$id"' "$WORK/pushA.json"); CREATED_API="tablesdb"
        else bad "TablesDB createRow (app payload) -> HTTP $code :: $(jq -c '{message, type, code}' "$WORK/pushA.json")"; fi

        if [ -z "$CREATED_ID" ]; then
          info "-- probe B: TablesDB createRow with SCHEMA-COMPLETE payload (fills every required column)"
          FULL_PAYLOAD=$(jq --arg uid "$USERID" --arg ts "$NOW_Z" --arg lid "verify-$UNIQ" '
            [.columns[] | select(.required==true) | {key, value:
              (if .key=="userId" then $uid
               elif .key=="localId" then (if .type=="integer" then 999000111 else $lid end)
               elif .key=="title" then "Verify probe (schema-complete)"
               elif .key=="body" then "verify-sync probe row - safe to delete"
               elif .key=="cropType" then "rice"
               elif .type=="datetime" then $ts
               elif .type=="string" then "verify"
               elif (.type=="integer" or .type=="double" or .type=="float") then 1
               elif .type=="boolean" then true
               else "verify" end)}] | from_entries' "$TABLE_JSON")
          body=$(jq -n --arg id "$ROWID" --argjson data "$FULL_PAYLOAD" --argjson perms "$PERMS" '{rowId:$id, data:$data, permissions:$perms}')
          info "    schema-complete payload: $(echo "$FULL_PAYLOAD" | jq -c 'keys')"
          code=$(curl -s -o "$WORK/pushB.json" -w "%{http_code}" -X POST "$EP/tablesdb/$DB/tables/$TABLE_ID_FOUND/rows" "${PROJ[@]}" -b "$JAR" -d "$body")
          if [ "$code" = "201" ]; then ok "TablesDB createRow (complete payload) HTTP 201 id=$(jq -r '."$id"' "$WORK/pushB.json") — table+permissions OK, fix the app payload"; CREATED_ID=$(jq -r '."$id"' "$WORK/pushB.json"); CREATED_API="tablesdb"
          else bad "TablesDB createRow (complete payload) -> HTTP $code :: $(jq -c '{message, type, code}' "$WORK/pushB.json")  (401/403 here = table permissions/rowSecurity; 404 = wrong id)"; fi
        fi
      fi

      if [ -n "$COLL_ID_FOUND" ]; then
        info "-- probe C: Legacy createDocument on '$COLL_ID_FOUND' with APP-EXACT payload"
        DOCID=$(head -c 10 /dev/urandom | od -An -tx1 | tr -d ' \n')
        body=$(jq -n --arg id "$DOCID" --argjson data "$APP_PAYLOAD" --argjson perms "$PERMS" '{documentId:$id, data:$data, permissions:$perms}')
        code=$(curl -s -o "$WORK/pushC.json" -w "%{http_code}" -X POST "$EP/databases/$DB/collections/$COLL_ID_FOUND/documents" "${PROJ[@]}" -b "$JAR" -d "$body")
        if [ "$code" = "201" ]; then ok "Legacy createDocument HTTP 201 id=$(jq -r '."$id"' "$WORK/pushC.json")"; CREATED_ID=$(jq -r '."$id"' "$WORK/pushC.json"); CREATED_API="legacy"
        else bad "Legacy createDocument (app payload) -> HTTP $code :: $(jq -c '{message, type, code}' "$WORK/pushC.json")"; fi
      fi

      if [ -n "${CREATED_ID:-}" ] && [ "$KEEP" -eq 0 ]; then
        if [ "$CREATED_API" = "tablesdb" ]; then
          curl -s -o /dev/null -X DELETE "$EP/tablesdb/$DB/tables/$TABLE_ID_FOUND/rows/$CREATED_ID" "${PROJ[@]}" -b "$JAR"
        else
          curl -s -o /dev/null -X DELETE "$EP/databases/$DB/collections/$COLL_ID_FOUND/documents/$CREATED_ID" "${PROJ[@]}" -b "$JAR"
        fi
        info "cleanup: deleted test row $CREATED_ID"
      elif [ -n "${CREATED_ID:-}" ]; then
        warn "--keep set: test row left in place (id=$CREATED_ID) — delete it in the console"
      fi
      curl -s -o /dev/null -X DELETE "$EP/account/sessions/current" "${PROJ[@]}" -b "$JAR"
    fi
    if [ "$KEEP" -eq 0 ]; then
      code=$(http DELETE "/users/$USERID" "$WORK/deluser.json")
      info "cleanup: deleted probe user -> HTTP $code"
    else
      warn "--keep set: probe user left in place ($EMAIL)"
    fi
  fi
fi

# --------------------------------------------------------------- summary ----
sect "SUMMARY"
printf "PASS=%s FAIL=%s WARN=%s\n" "$PASS_N" "$FAIL_N" "$WARN_N"
cat <<'EOF'

How to read the push-probe errors (if you ran --push):
  404 "Collection/Table not found"        -> code points at a name/API that does not exist (findings #1/#2)
  400 "Invalid document structure / missing attribute" -> payload missing required column e.g. localId (finding #3)
  400 "Invalid datetime"                   -> send .toUtc().toIso8601String() (trailing Z)
  401/403 general_unauthorized / permissions -> table/collection permissions or rowSecurity, or email auth disabled
  409                                      -> duplicate id / unique index (userId+localId) already exists
  400 user_count_exceeded                  -> project hit its max-users limit: raise it in Console (Settings > Auth) or delete inactive test users
  probe B succeeds but A fails             -> backend is fine; fix the app payload (add localId/syncedAt)
EOF
[ "$FAIL_N" -eq 0 ] || exit 1
exit 0
