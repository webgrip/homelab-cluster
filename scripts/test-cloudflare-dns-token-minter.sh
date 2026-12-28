#!/bin/sh
set -eu
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
manifest="${MINTER_MANIFEST:-$repo_root/kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-dns-token-minter.cronjob.yaml}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
awk '/^ *- -ceu$/ {ready=1; next} ready && /^ *- \|$/ {copy=1; next} /^ {14}resources:$/ {copy=0} copy {sub(/^ {18}/, ""); print}' "$manifest" > "$work/minter.sh"
[ -s "$work/minter.sh" ] || { echo "FAIL: no script found in $manifest" >&2; exit 1; }

cat > "$work/bin/date" <<'FAKE'
#!/bin/sh
case "$*" in
  +%s) echo 1800000000 ;;
  *) echo 2027-04-15T08:00:00Z ;;
esac
FAKE

cat > "$work/bin/kubectl" <<'FAKE'
#!/bin/sh
secret="$FAKE_STATE/secret.json"
case "$*" in
  *" get secret "*) cat "$secret" ;;
  *" patch secret "*)
    while [ "$1" != -p ]; do shift; done
    printf '%s' "$2" | jq --slurpfile old "$secret" '{data: ($old[0].data + (.stringData | map_values(@base64)))}' > "$secret.next"
    mv "$secret.next" "$secret" ;;
esac
FAKE

cat > "$work/bin/curl" <<'FAKE'
#!/bin/sh
method=GET
bearer=""
body=""
url=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -H) case "$2" in "Authorization: Bearer "*) bearer="${2#Authorization: Bearer }" ;; esac; shift 2 ;;
    --data) body="$2"; shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
case "$method $url" in
  "GET "*/tokens/permission_groups)
    jq -n '{success: true, result: (["Zone Read", "DNS Read", "DNS Write", "Dynamic URL Redirects Read", "Dynamic URL Redirects Write", "Cloudflare Tunnel Write", "Access: Apps and Policies Write", "Access: Organizations, Identity Providers, and Groups Write", "Access: Service Tokens Write"] | map({id: ., name: ., scopes: ["com.cloudflare.api.account"]}))}' ;;
  "GET "*/tokens/verify)
    echo '{"success":true,"result":{"status":"active","expires_on":"2027-03-20T00:00:00Z"}}' ;;
  "GET "*/client/v4/zones*)
    [ -f "$FAKE_STATE/zones-unreachable" ] && exit 7
    [ -f "$FAKE_STATE/zones-refused" ] && { echo '{"success":false,"errors":[{"code":10000}],"result":null}'; exit 0; }
    jq -n --arg zone "${bearer##*@}" '{success: true, result: [{id: $zone}]}' ;;
  "POST "*/tokens)
    zone="$(printf '%s' "$body" | jq -r '[.policies[].resources | keys[] | select(startswith("com.cloudflare.api.account.zone.")) | sub("com.cloudflare.api.account.zone."; "")][0]')"
    name="$(printf '%s' "$body" | jq -r .name)"
    echo "$name $zone" >> "$FAKE_STATE/minted"
    jq -n --arg value "secret-$name@$zone" '{success: true, result: {id: "token-id", value: $value}}' ;;
esac
FAKE
chmod +x "$work/bin/"*

holding() {
  rm -rf "$work/state" && mkdir -p "$work/state"
  jq -n --arg ro "secret-ro@$1" --arg rw "secret-rw@$1" --arg acme "secret-acme@$1" --arg edge "secret-edge@$1" \
    --arg groups '["Access: Apps and Policies Write","Access: Organizations, Identity Providers, and Groups Write","Access: Service Tokens Write","Cloudflare Tunnel Write"]' \
    '{data: ({"shop-test-ro": $ro, "shop-test-rw": $rw, "shop-test-acme": $acme, "shop-test-edge": $edge, "shop-test-edge-groups": $groups} | map_values(@base64))}' \
    > "$work/state/secret.json"
}

mint_tokens() {
  : > "$work/state/minted"
  status=0
  PATH="$work/bin:$PATH" FAKE_STATE="$work/state" DNS_ZONES=shop.test=new ACME_DNS_ZONES=shop.test=new EDGE_ZONES=shop.test=new \
    TOKEN_SECRET=tokens LIFETIME_DAYS=90 RENEW_WITHIN_DAYS=30 CLOUDFLARE_MANAGER_TOKEN=manager CLOUDFLARE_ACCOUNT_ID=acc \
    sh -ceu "$(cat "$work/minter.sh")" > "$work/state/out" 2>&1 || status=$?
}

fail() { echo "FAIL: $*" >&2; cat "$work/state/out" "$work/state/minted" >&2; exit 1; }
succeeds() { [ "$status" -eq 0 ] || fail "$1: exit $status"; }
minted() { [ "$(cat "$work/state/minted")" = "$1" ] || fail "$2: minted something else"; }
hides_tokens() { ! grep -q 'secret-' "$work/state/out" || fail "$1: printed a token"; }
all_four="dns-ro-shop-test new
dns-rw-shop-test new
dns-acme-shop-test new
edge-shop-test new"

holding new
mint_tokens
succeeds "tokens of the configured zone"
minted "" "tokens of the configured zone are kept"

holding old
mint_tokens
succeeds "zone made again"
minted "$all_four" "zone made again replaces every token"
hides_tokens "zone made again"
mint_tokens
minted "" "zone made again settles after one run"

holding old
touch "$work/state/zones-unreachable"
mint_tokens
succeeds "Cloudflare unreachable"
minted "" "Cloudflare unreachable keeps the tokens"

holding old
touch "$work/state/zones-refused"
mint_tokens
succeeds "Cloudflare refuses the zone list"
minted "" "Cloudflare refusing the zone list keeps the tokens"

holding old
echo '{"data":{}}' > "$work/state/secret.json"
mint_tokens
succeeds "no tokens yet"
minted "$all_four" "no tokens yet mints each token once"

echo "OK: the DNS token minter replaces tokens that do not see the configured zone"
