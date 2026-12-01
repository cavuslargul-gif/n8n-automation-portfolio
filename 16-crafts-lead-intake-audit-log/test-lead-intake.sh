#!/usr/bin/env bash
# =====================================================================
# Runs the documented test cases against the lead-intake webhook.
#
# Required:
#   WEBHOOK_URL   e.g. http://localhost:5678/webhook/lead-intake
#   LEAD_TOKEN    value of the Header-Auth credential
# Optional:
#   AUTH_HEADER   header name of the credential (default: X-Lead-Token)
#   PG_URL        postgres://... read access to lead_audit_event.
#                 Without it, the checks that need the database
#                 (lead_ref equality, stored tenant, no plaintext) are SKIPPED.
#   TENANT_ID     the instance's TENANT_ID, needed for test 5 with PG_URL
#   RUN_DB_DOWN=1 also run test 8: the script pauses and asks you to make
#                 Postgres unreachable for n8n, then to restore it.
#
# Needs: bash, curl, jq (and psql if PG_URL is set).
# All phone numbers and e-mails below are placeholders.
# =====================================================================
set -u

: "${WEBHOOK_URL:?set WEBHOOK_URL}"
: "${LEAD_TOKEN:?set LEAD_TOKEN}"
AUTH_HEADER="${AUTH_HEADER:-X-Lead-Token}"
PG_URL="${PG_URL:-}"
TENANT_ID="${TENANT_ID:-}"

pass=0; fail=0; skip=0
ok()   { echo "  PASS  $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $1"; fail=$((fail+1)); }
skp()  { echo "  SKIP  $1"; skip=$((skip+1)); }

# post <json> [auth-header-value|-none-]  -> sets CODE and BODY
post() {
  local data="$1" token="${2:-$LEAD_TOKEN}" out
  local args=(-s -o /tmp/lead-test-body -w '%{http_code}' -X POST "$WEBHOOK_URL"
              -H 'Content-Type: application/json' --data "$data")
  [ "$token" != "-none-" ] && args+=(-H "$AUTH_HEADER: $token")
  CODE=$(curl "${args[@]}")
  BODY=$(cat /tmp/lead-test-body)
}

has_error() { echo "$BODY" | jq -e --arg e "$1" '.errors | index($e) != null' >/dev/null 2>&1; }
event_id()  { echo "$BODY" | jq -r '.event_id // empty' 2>/dev/null; }
sql()       { psql "$PG_URL" -XAtqc "$1"; }
lead_ref()  { sql "SELECT lead_ref FROM lead_audit_event WHERE event_id = $1"; }
count()     { sql "SELECT count(*) FROM lead_audit_event"; }

lead() {  # lead <phone> <email> [extra json fields]
  jq -nc --arg p "$1" --arg e "$2" --argjson x "${3:-{\}}" \
    '{phone:$p, email:$e, subject:"Heizung tropft", form_source_url:"/kontakt",
      consent_version:"v1.0", opt_in_privacy:true, opt_in_marketing:false} + $x'
}

PHONE_A='+49 170 0000000'
PHONE_A_LOCAL='0170 0000000'
PHONE_B='+49 170 0000001'

echo "Target: $WEBHOOK_URL"
[ -n "$PG_URL" ] && before=$(sql "SELECT coalesce(max(event_id),0) FROM lead_audit_event")

echo "1  complete lead, privacy opt-in"
post "$(lead "$PHONE_A" 'kunde@example.com')"; E1=$(event_id)
[ "$CODE" = 201 ] && [ -n "$E1" ] && ok "201, event_id $E1" || bad "got $CODE $BODY"

echo "2  opt_in_privacy false -> nothing stored"
[ -n "$PG_URL" ] && c0=$(count)
post "$(lead "$PHONE_A" '' '{"opt_in_privacy":false}')"
[ "$CODE" = 400 ] && has_error privacy_consent_required && ok "400 privacy_consent_required" || bad "got $CODE $BODY"
if [ -n "$PG_URL" ]; then [ "$(count)" = "$c0" ] && ok "no row written" || bad "a row was written"; else skp "row count (no PG_URL)"; fi

echo "3  neither phone nor email"
post "$(lead '' '')"
[ "$CODE" = 400 ] && has_error phone_or_email_required && ok "400 phone_or_email_required" || bad "got $CODE $BODY"

echo "4  consent_version missing"
post "$(lead "$PHONE_A" '' '{"consent_version":""}')"
[ "$CODE" = 400 ] && has_error consent_version_required && ok "400 consent_version_required" || bad "got $CODE $BODY"

echo "5  foreign tenant_id in body is ignored"
post "$(lead "$PHONE_B" '' '{"tenant_id":"fremder-betrieb"}')"; E5=$(event_id)
[ "$CODE" = 201 ] && ok "201 (body tenant_id has no effect on acceptance)" || bad "got $CODE $BODY"
if [ -n "$PG_URL" ] && [ -n "$E5" ]; then
  t=$(sql "SELECT tenant_id FROM lead_audit_event WHERE event_id = $E5")
  if [ -n "$TENANT_ID" ]; then [ "$t" = "$TENANT_ID" ] && ok "stored under instance tenant '$t'" || bad "stored under '$t'"
  else [ "$t" != "fremder-betrieb" ] && ok "not stored under body tenant (stored: '$t')" || bad "stored under body tenant"; fi
else skp "stored tenant (no PG_URL)"; fi

echo "6  same number again -> same lead_ref"
post "$(lead "$PHONE_A" '')"; E6=$(event_id)
[ "$CODE" = 201 ] || bad "got $CODE $BODY"
if [ -n "$PG_URL" ] && [ -n "$E1" ] && [ -n "$E6" ]; then
  [ "$(lead_ref "$E1")" = "$(lead_ref "$E6")" ] && ok "lead_ref $E1 = $E6" || bad "lead_ref differs"
else skp "lead_ref compare (no PG_URL)"; fi

echo "7  other number -> other lead_ref"
if [ -n "$PG_URL" ] && [ -n "$E1" ] && [ -n "$E5" ]; then
  [ "$(lead_ref "$E1")" != "$(lead_ref "$E5")" ] && ok "lead_ref $E1 != $E5" || bad "lead_ref equal"
else skp "lead_ref compare (no PG_URL)"; fi

echo "8  Postgres unreachable -> 500"
if [ "${RUN_DB_DOWN:-0}" = 1 ]; then
  read -r -p "  Make Postgres unreachable for n8n, then press Enter " _
  post "$(lead "$PHONE_A" '')"
  [ "$CODE" = 500 ] && ok "500 $BODY" || bad "got $CODE $BODY"
  read -r -p "  Restore Postgres, then press Enter " _
else skp "set RUN_DB_DOWN=1 to run"; fi

echo "9  no auth header -> rejected, nothing stored"
[ -n "$PG_URL" ] && c0=$(count)
post "$(lead "$PHONE_A" '')" -none-
[ "$CODE" = 401 ] || [ "$CODE" = 403 ] && ok "$CODE" || bad "got $CODE $BODY"
if [ -n "$PG_URL" ]; then [ "$(count)" = "$c0" ] && ok "no row written" || bad "a row was written"; fi

echo "10 wrong token -> rejected"
post "$(lead "$PHONE_A" '')" 'wrong-token'
[ "$CODE" = 401 ] || [ "$CODE" = 403 ] && ok "$CODE" || bad "got $CODE $BODY"

echo "11 '0170 ...' and '+49 170 ...' -> same lead_ref (E.164)"
post "$(lead "$PHONE_A_LOCAL" '')"; E11=$(event_id)
[ "$CODE" = 201 ] || bad "got $CODE $BODY"
if [ -n "$PG_URL" ] && [ -n "$E1" ] && [ -n "$E11" ]; then
  [ "$(lead_ref "$E1")" = "$(lead_ref "$E11")" ] && ok "lead_ref $E1 = $E11" || bad "lead_ref differs"
else skp "lead_ref compare (no PG_URL)"; fi

echo "12 phone that is not a number -> 400"
post "$(lead 'bitte zurückrufen' 'kunde@example.com')"
[ "$CODE" = 400 ] && has_error phone_invalid && ok "400 phone_invalid" || bad "got $CODE $BODY"

if [ -n "$PG_URL" ]; then
  echo "Privacy checks on rows written by this run"
  n=$(sql "SELECT count(*) FROM lead_audit_event WHERE event_id > $before
           AND (payload::text LIKE '%1700000000%' OR payload::text LIKE '%example.com%'
                OR lead_ref LIKE '%1700000000%')")
  [ "$n" = 0 ] && ok "no plaintext phone/e-mail in payload or lead_ref" || bad "$n row(s) with plaintext"
  n=$(sql "SELECT count(*) FROM lead_audit_event WHERE event_id > $before AND lead_ref !~ '^[0-9a-f]{64}$'")
  [ "$n" = 0 ] && ok "every lead_ref is a 64-char hex HMAC" || bad "$n malformed lead_ref"
fi

echo
echo "PASS $pass  FAIL $fail  SKIP $skip"
[ "$fail" = 0 ]
