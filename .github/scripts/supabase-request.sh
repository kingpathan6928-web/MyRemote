#!/usr/bin/env bash
set -euo pipefail
METHOD="$1"
URL="$2"
BODY="${3:-}"
TMP_BODY="$(mktemp)"
trap 'rm -f "$TMP_BODY"' EXIT

HEADERS=(-H "apikey: ${SUPABASE_SERVICE_ROLE_KEY}" -H 'Content-Type: application/json' -H 'Prefer: return=minimal')
# New sb_secret_* keys are opaque keys, not JWTs. Sending them as Bearer tokens
# causes Supabase to reject the request. Legacy service_role keys still need Bearer.
if [[ "$SUPABASE_SERVICE_ROLE_KEY" != sb_secret_* && "$SUPABASE_SERVICE_ROLE_KEY" != sb_publishable_* ]]; then
  HEADERS+=(-H "Authorization: Bearer ${SUPABASE_SERVICE_ROLE_KEY}")
fi

CURL_ARGS=(--silent --show-error --location --request "$METHOD" "$URL" "${HEADERS[@]}" --output "$TMP_BODY" --write-out '%{http_code}')
if [[ -n "$BODY" ]]; then
  CURL_ARGS+=(--data "$BODY")
fi
STATUS="$(curl "${CURL_ARGS[@]}")"
if [[ "$STATUS" -lt 200 || "$STATUS" -ge 300 ]]; then
  SANITIZED="$(python3 - "$TMP_BODY" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8', errors='replace').read(500)
text = re.sub(r'(?i)(authorization|apikey|api[_ -]?key|token|jwt|secret|password)\s*[:=]\s*[^,}\s]+', r'\1: [REDACTED]', text)
text = re.sub(r'(?i)bearer\s+[^\s"]+', 'Bearer [REDACTED]', text)
print(text.replace('\n', ' ')[:500])
PY
)"
  echo "Supabase REST request failed: HTTP ${STATUS}" >&2
  echo "Supabase response (sanitized): ${SANITIZED:-<empty>}" >&2
  exit 22
fi
