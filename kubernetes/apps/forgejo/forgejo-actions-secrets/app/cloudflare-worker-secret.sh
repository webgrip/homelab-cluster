#!/bin/sh
set -eu

worker_does_not_exist=10007
log="[$WORKER_NAME $SECRET_NAME]"
answer="$(mktemp)"

if [ -z "${CLOUDFLARE_API_TOKEN:-}" ] || [ -z "${CLOUDFLARE_ACCOUNT_ID:-}" ] || [ -z "${SECRET_VALUE:-}" ]; then
  echo "$log waiting: the Cloudflare deploy token or the value is not in the cluster yet"
  exit 0
fi

cloudflare() {
  method="$1"
  path="$2"
  shift 2
  : > "$answer"
  curl -sS --max-time 30 -o "$answer" -X "$method" \
    -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" "$@" \
    "$CLOUDFLARE_API/accounts/$CLOUDFLARE_ACCOUNT_ID/workers/scripts/$WORKER_NAME/secrets$path" &&
    jq -e '.success == true' "$answer" >/dev/null 2>&1
}

answered_with() {
  jq -e --argjson code "$1" 'any(.errors[]?; .code == $code)' "$answer" >/dev/null 2>&1
}

refused() {
  codes="$(jq -r '[.errors[]?.code | tostring] | join(",")' "$answer" 2>/dev/null || true)"
  echo "$log ERROR: Cloudflare did not $1 (error codes: ${codes:-none})" >&2
  exit 1
}

store() {
  cloudflare PUT "" -H 'Content-Type: application/json' --data-binary @- || refused "store $1"
}

if ! cloudflare GET ""; then
  if answered_with "$worker_does_not_exist"; then
    echo "$log waiting: the Worker is not deployed yet"
    exit 0
  fi
  refused "list the secrets"
fi

stored="$(jq -r '.result[].name' "$answer")"
fingerprint="${SECRET_NAME}_SHA_$(printf '%s' "$SECRET_VALUE" | sha256sum | cut -c1-12)"

is_stored() {
  printf '%s\n' "$stored" | grep -qxF "$1"
}

if is_stored "$SECRET_NAME" && is_stored "$fingerprint"; then
  echo "$log current: nothing written"
  exit 0
fi

jq -n '{name: env.SECRET_NAME, text: env.SECRET_VALUE, type: "secret_text"}' | store "$SECRET_NAME"
jq -n --arg name "$fingerprint" '{name: $name, text: "stored", type: "secret_text"}' | store "$fingerprint"

for outdated in $(printf '%s\n' "$stored" | grep "^${SECRET_NAME}_SHA_" | grep -vxF "$fingerprint"); do
  cloudflare DELETE "/$outdated" || refused "delete $outdated"
done

echo "$log stored on the Worker"
