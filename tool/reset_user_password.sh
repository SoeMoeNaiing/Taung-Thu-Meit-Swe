#!/usr/bin/env bash
# reset_user_password.sh — Reset the Appwrite password for a recovery-code user
# to the value the app currently derives (AppwriteConfig.passwordForCode),
# so the device can sign in again. Also verifies by signing in, then deletes
# the probe session.
#
# Usage:
#   ./tool/reset_user_password.sh FPC44R
#
# Reads the API key from config/dart_defines.json (never printed).
# If the user does not exist yet, it tries to create it with the API key;
# if the project user limit is exceeded that create will fail with
# user_count_exceeded — then raise the limit in the Appwrite Console
# (Project Settings > Auth) and run this script again.
set -uo pipefail

CODE="${1:-}"
if [ -z "$CODE" ]; then
  echo "Usage: $0 <RECOVERY_CODE>   e.g. $0 FPC44R"
  exit 2
fi
for c in curl jq; do command -v "$c" >/dev/null || { echo "$c missing"; exit 1; }; done

cd "$(dirname "$0")/.." || exit 1
CFG="config/dart_defines.json"
[ -f "$CFG" ] || { echo "$CFG missing"; exit 1; }

EP=$(jq -r '.APPWRITE_ENDPOINT // "https://sgp.cloud.appwrite.io/v1"' "$CFG")
PJ=$(jq -r '.APPWRITE_PROJECT_ID // empty' "$CFG")
KEY=$(jq -r '.APPWRITE_API_KEY // empty' "$CFG")
[ -n "$PJ" ] && [ -n "$KEY" ] || { echo "APPWRITE_PROJECT_ID / APPWRITE_API_KEY missing in $CFG"; exit 1; }

# Must match lib/core/config/appwrite_config.dart:
#   emailForCode(code)     = "<lower(code)>@local.taungthu.app"
#   passwordForCode(code)  = "<lower(code)>-taungthu-secret"
LOWER=$(printf '%s' "$CODE" | tr '[:upper:]' '[:lower:]')
EMAIL="${LOWER}@local.taungthu.app"
PASS="${LOWER}-taungthu-secret"

AUTH=(-H "X-Appwrite-Project: $PJ" -H "X-Appwrite-Key: $KEY" -H "Content-Type: application/json")
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
err_of() { jq -c '{message, type, code}' "$1" 2>/dev/null; }

echo "Email: $EMAIL"

code=$(curl -s -o "$WORK/find.json" -w "%{http_code}" -G "$EP/users" "${AUTH[@]}" \
  --data-urlencode "queries[]=Query.equal(\"email\",\"$EMAIL\")")
echo "Lookup: HTTP $code"
UID_X=$(jq -r '.users[0]."$id" // empty' "$WORK/find.json" 2>/dev/null)
TOTAL=$(jq -r '.total // 0' "$WORK/find.json" 2>/dev/null)

if [ -n "$UID_X" ]; then
  echo "Found user $UID_X (total matches: $TOTAL) — resetting password..."
  code=$(curl -s -o "$WORK/out.json" -w "%{http_code}" -X PATCH "$EP/users/$UID_X/password" "${AUTH[@]}" \
    -d "{\"password\":\"$PASS\"}")
  echo "Reset: HTTP $code"
  [ "$code" = "200" ] && jq -c '{id: ."$id", email, status}' "$WORK/out.json" || err_of "$WORK/out.json"
else
  echo "User not found — creating it with the API key..."
  NEWID=$(head -c 10 /dev/urandom | od -An -tx1 | tr -d ' \n')
  code=$(curl -s -o "$WORK/out.json" -w "%{http_code}" -X POST "$EP/users" "${AUTH[@]}" \
    -d "{\"userId\":\"$NEWID\",\"email\":\"$EMAIL\",\"password\":\"$PASS\",\"name\":\"$CODE recovered\"}")
  echo "Create: HTTP $code"
  UID_X=$(jq -r '."$id" // empty' "$WORK/out.json" 2>/dev/null)
  if [ "$code" != "201" ]; then
    err_of "$WORK/out.json"
    if jq -e '.type == "user_count_exceeded"' "$WORK/out.json" >/dev/null 2>&1; then
      echo ""
      echo "=> Project user limit reached. Raise it in the Appwrite Console:"
      echo "   Project Settings > Auth > Maximum number of users"
      echo "   (or delete inactive test users under Auth > Users), then run this again."
    fi
    exit 1
  fi
  echo "Created user $UID_X"
fi

echo "Verifying sign-in exactly like the app (email + derived password)..."
code=$(curl -s -c "$WORK/jar.txt" -o "$WORK/sess.json" -w "%{http_code}" -X POST "$EP/account/sessions/email" \
  -H "X-Appwrite-Project: $PJ" -H "Content-Type: application/json" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
echo "Sign-in: HTTP $code"
if [ "$code" = "201" ]; then
  jq -c '{sessionUserId: .userId}' "$WORK/sess.json"
  curl -s -o /dev/null -X DELETE "$EP/account/sessions/current" \
    -H "X-Appwrite-Project: $PJ" -b "$WORK/jar.txt"
  echo "Probe session deleted."
  echo ""
  echo "SUCCESS: now FULLY restart the app on the device (stop + flutter run,"
  echo "not hot reload) — bootstrap should sign in as this user and sync can proceed."
else
  err_of "$WORK/sess.json"
  exit 1
fi
