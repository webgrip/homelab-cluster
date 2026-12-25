#!/bin/sh
set -eu
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
script="${BRIDGE_SCRIPT:-$repo_root/kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-worker-secret.sh}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

cat > "$work/bin/curl" <<'FAKE'
#!/bin/sh
method=GET
output=/dev/stdout
url=""
body=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -o) output="$2"; shift 2 ;;
    --data-binary) body="$(cat)"; shift 2 ;;
    -H|--max-time) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
state="$FAKE_STATE"
path="${url#https://cloudflare.test/accounts/acc/workers/scripts/shop/secrets}"
echo "$method $path" >> "$state/calls"
[ -f "$state/unreachable" ] && exit 7
if [ -f "$state/refuse-$method" ]; then
  printf '{"success":false,"errors":[{"code":%s}],"result":null}' "$(cat "$state/refuse-$method")" > "$output"
  exit 0
fi
case "$method $path" in
  "GET ")
    jq '{success: true, errors: [], result: (keys | map({name: ., type: "secret_text"}))}' "$state/secrets.json" > "$output" ;;
  "PUT ")
    printf '%s' "$body" | jq --slurpfile secrets "$state/secrets.json" '$secrets[0] + {(.name): .text}' > "$state/next.json"
    mv "$state/next.json" "$state/secrets.json"
    echo '{"success":true,"errors":[],"result":{}}' > "$output" ;;
  "DELETE /"*)
    jq --arg name "${path#/}" 'del(.[$name])' "$state/secrets.json" > "$state/next.json"
    mv "$state/next.json" "$state/secrets.json"
    echo '{"success":true,"errors":[],"result":null}' > "$output" ;;
  *)
    echo '{"success":false,"errors":[{"code":7000}],"result":null}' > "$output" ;;
esac
FAKE
chmod +x "$work/bin/curl"

on_worker() {
  rm -rf "$work/state" && mkdir -p "$work/state"
  printf '%s' "$1" > "$work/state/secrets.json"
}

bridge() {
  : > "$work/state/calls"
  status=0
  PATH="$work/bin:$PATH" FAKE_STATE="$work/state" CLOUDFLARE_API=https://cloudflare.test CLOUDFLARE_ACCOUNT_ID=acc \
    CLOUDFLARE_API_TOKEN="${2-deploy-token}" WORKER_NAME=shop SECRET_NAME=KEY SECRET_VALUE="$1" \
    sh "$script" > "$work/state/out" 2>&1 || status=$?
}

fail() { echo "FAIL: $*" >&2; cat "$work/state/out" "$work/state/calls" >&2; exit 1; }
exits() { [ "$status" -eq "$1" ] || fail "$2: exit $status, wanted $1"; }
says() { grep -qF "$1" "$work/state/out" || fail "$2: did not say '$1'"; }
writes() { grep -cE '^(PUT|DELETE) ' "$work/state/calls" || true; }
wrote() { [ "$(writes)" -eq "$1" ] || fail "$2: $(writes) writes, wanted $1"; }
holds() { jq -e "$1" "$work/state/secrets.json" >/dev/null || fail "$2: $(jq -c keys "$work/state/secrets.json")"; }
hides() { ! grep -qF "$1" "$work/state/out" || fail "$2: printed the value"; }

on_worker '{"OTHER":"kept"}'
bridge sk-first
exits 0 "first run"
wrote 2 "first run"
holds '.KEY == "sk-first" and .OTHER == "kept" and (keys | length) == 3' "first run stores the value and its fingerprint"
hides sk-first "first run"

bridge sk-first
exits 0 "unchanged value"
says "current: nothing written" "unchanged value"
wrote 0 "unchanged value leaves the Worker alone"

bridge sk-second
exits 0 "rotated value"
holds '.KEY == "sk-second" and .OTHER == "kept" and (keys | length) == 3' "rotated value replaces the value and the old fingerprint"
bridge sk-second
wrote 0 "rotated value settles"

jq 'del(.KEY)' "$work/state/secrets.json" > "$work/state/next.json" && mv "$work/state/next.json" "$work/state/secrets.json"
bridge sk-second
holds '.KEY == "sk-second"' "a value deleted by hand comes back"

on_worker '{}'
bridge ""
exits 0 "value not in the cluster yet"
says waiting "value not in the cluster yet"
wrote 0 "value not in the cluster yet"

bridge sk-first ""
exits 0 "deploy token not in the cluster yet"
wrote 0 "deploy token not in the cluster yet"

on_worker '{}'
echo 10007 > "$work/state/refuse-GET"
bridge sk-first
exits 0 "Worker not deployed yet"
says "the Worker is not deployed yet" "Worker not deployed yet"
wrote 0 "Worker not deployed yet"

echo 10000 > "$work/state/refuse-GET"
bridge sk-first
exits 1 "deploy token refused"
says "error codes: 10000" "deploy token refused"

on_worker '{}'
echo 10021 > "$work/state/refuse-PUT"
bridge sk-first
exits 1 "write refused"
says "did not store KEY (error codes: 10021)" "write refused"
hides sk-first "write refused"

on_worker '{}'
touch "$work/state/unreachable"
bridge sk-first
exits 1 "Cloudflare unreachable"

echo "cloudflare-worker-secret: every case passed"
