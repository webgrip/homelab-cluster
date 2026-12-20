# Geldzaken

Geldzaken is the owner's personal budget dashboard (repository `webgrip/geldzaken`). It runs in
the `geldzaken` namespace as two Deployments from one app-template HelmRelease:

| Deployment | Containers | Volumes |
| --- | --- | --- |
| `geldzaken` | `dashboard` (port 8080) and `sync`, the Actual bank-sync loop | `geldzaken-scherm`, `geldzaken-standen`, `geldzaken-cache`, the optional Secret `geldzaken-actual` |
| `geldzaken-actual` | Actual Budget server (port 5006), Service `actual` | `geldzaken-actual` |

`dashboard` and `sync` share one Pod because both mount `geldzaken-standen`, a ReadWriteOnce
volume: `sync` writes the bank state, the dashboard reads it. Every volume except the derived
`geldzaken-standen` is enrolled in the nightly Longhorn backup.

## Access

Both routes are LAN-only on `envoy-internal`: `geld.<domain>` for the dashboard and
`actual.<domain>` for Actual. Each sits behind the gateway's OIDC `SecurityPolicy` with the
Authentik client `geldzaken`. Authentik issues that client a token only to the group of the
`personal-finance` capability, which is granted to its owner by name. The dashboard and Actual
keep their own logins behind that.

The dashboard login: `kubectl -n geldzaken exec deploy/geldzaken -c dashboard -- node src/login.mjs`.

## Images

`harbor.webgrip.dev/webgrip/geldzaken-dashboard` and `geldzaken-bank` are built and signed by the
`Release images` workflow of `webgrip/geldzaken` on Forgejo, on a published release or a manual
run with a version. Kyverno's `image-verify-harbor-enforce` refuses an unsigned image, so an image
pushed by hand never starts here. `webgrip/geldzaken` is in the `cosign-signer` role's repository
list in `kubernetes/apps/security/openbao/bootstrap/config.sh`.

## First start

1. Import the private profile once. It never enters Git or OpenBao:

    ```sh
    kubectl -n geldzaken exec -i deploy/geldzaken -c dashboard -- node src/import.mjs < Geldzaken-prive.json
    ```

    A second, different profile is refused without overwriting.

2. Open Actual, set its own server password, and create the budget.

3. Link the banks in Actual as in the repository's `docs/BANKEN.md`. The Enable Banking callback is
   `https://actual.<domain>/enablebanking/auth_callback`.

4. Give the sync loop its Actual credentials: in Actual, **Settings → API keys**, a key with
   **Allow bank sync using shared connections**, and the budget's Sync ID. Store them in OpenBao:

    ```sh
    bao kv put secret/geldzaken/actual sync_id=<sync id> api_key=<api key>
    ```

    Add `budget_password=<password>` only when the budget is end-to-end encrypted. The
    ExternalSecret `geldzaken-actual` renders `actual.json`, Reloader restarts the Pod, and `sync`
    starts its twelve-hourly run. Until the Secret exists, `sync` waits and logs
    `Wacht op de lokale configuratie.`

## Checks

- `kubectl -n geldzaken exec deploy/geldzaken -c dashboard -- node src/controle.mjs --bank`:
  exit 2 means no bank state yet, exit 3 a missing, stale or manual source.
- `kubectl -n geldzaken logs deploy/geldzaken -c sync --tail 20` carries only fixed status lines,
  never counterparties or amounts.
- Bank consent lapses after at most 90 days. Re-authorise in Actual on the existing account.
