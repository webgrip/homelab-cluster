# Geldzaken

Geldzaken is the owner's personal budget dashboard (repository `webgrip/geldzaken`). It runs in
the `geldzaken` namespace as two Deployments from one app-template HelmRelease:

| Deployment | Containers | Volumes |
| --- | --- | --- |
| `geldzaken` | `dashboard` (port 8080, metrics on 9464) and `sync`, the Actual bank-sync loop and upload inbox | `geldzaken-scherm`, `geldzaken-standen`, `geldzaken-cache`, the optional Secret `geldzaken-actual` |
| `geldzaken-actual` | Actual Budget server (port 5006), Service `actual` | `geldzaken-actual` |

`dashboard` and `sync` share one Pod because both mount `geldzaken-standen`, a ReadWriteOnce
volume: `sync` writes the bank state, the dashboard reads it. Every volume except the derived
`geldzaken-standen` is enrolled in the nightly Longhorn backup.

## Access

`geld.<domain>`, the dashboard, and `actual.<domain>` are public: their routes sit on
`envoy-external`, behind the Cloudflare tunnel
([ADR-0094](../adr/adr-0094-geldzaken-is-public-behind-authentik-and-a-passkey.md)). Both sit
behind the gateway's OIDC `SecurityPolicy` with the Authentik client `geldzaken`. Authentik issues that client a token only to
the group of the `personal-finance` capability, granted to its owner by name, and only after a passkey
(`passkey_required`). Someone without one is refused; they enroll it in Authentik under **Settings →
MFA Devices → Passkey or security key**. Actual keeps its own login behind
that. The dashboard has none: `GELDZAKEN_LOGIN: extern` leaves the login to the gateway.

`blackbox-geldzaken` and `blackbox-actual` fail when either hostname answers anything but a redirect
to Authentik. `GeldzakenGateOpen` pages when the application itself answers, so when the Authentik
gate is gone.

To bring the dashboard password back, remove `GELDZAKEN_LOGIN` from the HelmRelease. Its login is then
shown by `kubectl -n geldzaken exec deploy/geldzaken -c dashboard -- node src/login.mjs`.

## Images

`ghcr.io/webgrip/geldzaken-dashboard` and `geldzaken-bank` are built by the `Release images`
GitHub Actions workflow of `webgrip/geldzaken`, on a published release or a manual run with a
version, and signed keyless with cosign through GitHub's OIDC token. The cluster pulls them through
the Harbor GHCR proxy, `harbor.<domain>/ghcr/webgrip/geldzaken-*`, pinned by tag and digest.
Kyverno's `image-verify-geldzaken-audit` checks the signature against that workflow's identity.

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

## Delivery to the new app

`src/bezorg.mjs` in the `sync` container reads Actual every hour, without a bank sync and without
writing, and delivers the changed months to the new Geldzaken app over HTTPS. The NetworkPolicy
`geldzaken-internet-egress` opens port 443 to the internet for it. The app sits behind Cloudflare Access, so
delivery needs an Access service token as well as a pairing code. Until both exist it only waits, and
the bank sync carries on as before.

1. In Cloudflare, open **Zero Trust → Access controls → Service credentials**, take the service token
   `geldzaken-homelab`, and store its Client ID and Client Secret:

    ```sh
    pbpaste | bao kv patch secret/geldzaken/actual toegang_id=<client id> toegang_sleutel=-
    ```

2. In the new app, open **Rekeningen → Koppeling met Actual → Koppel Actual**.
3. Store the code in OpenBao next to the existing Actual credentials. `patch` keeps those:

    ```sh
    pbpaste | bao kv patch secret/geldzaken/actual koppelcode=-
    ```

4. Within two hours the app shows **Werkt**. A new code in the app stops the old one at once.

The app lives at geldzaken.webgrip.nl. `GELDZAKEN_ADRES` on the `sync` container sets where bookings go
and overrides the address inside the pairing code, so a move needs no new code.

**Nu bijwerken** in the app queues a request. `src/luister.mjs` asks the app for one every twenty
seconds, so nothing at home is opened. On a request the container runs the bank sync and then delivers
at once. The button asks the banks at most once every two hours, because many banks allow only four
background fetches a day; a sooner press delivers what Actual already has.

The code can deliver bookings and see whether a request is waiting. It reads no bookings. The app warns after twelve hours without a delivery.

## Exports

ING Privé, ING WebGrip, PayPal Privé and SNS Privé are linked in Actual through Enable Banking, and `sync` fetches them every twelve hours. The ING credit card has no link: its bookings arrive only as an export the owner uploads. The upload also works for the linked accounts, for a gap or an expired consent. In the dashboard, **Koppelingen → Exports inlezen** takes Mijn ING CSV, ING creditcard CSV, PayPal activity CSV and CAMT.053 files. The dashboard writes each file to the `postbus` emptyDir; `src/postbus.mjs` in the `sync` container imports it into the matching Actual account, deletes it and rebuilds the dashboard state. The page shows the outcome per file. The first SNS export binds itself to `SNS Privé`, which the importer creates in Actual. An ING account must be imported once by name first, so its IBAN is bound:

```sh
kubectl -n geldzaken exec -i deploy/geldzaken -c sync -- node src/importeer.mjs "ING Privé" < export.csv
```

`GeldzakenExportStale` is the reminder: it fires when the newest booking of ING Privé or the credit card is older than 8 days, or of ING WebGrip, PayPal Privé or SNS Privé older than 35 days. The dashboard serves `geldzaken_source_newest_booking_timestamp_seconds` on port 9464, scraped by the `geldzaken` VMServiceScrape; it carries dates only, never amounts.

## Tasks

The **Te doen** tab lists the owner's own tasks. The owner loads them there as a `geldzaken-taken-v1` JSON file; they are stored with the dashboard settings on `geldzaken-scherm`, never in Git or OpenBao. Loading a newer file keeps the steps already ticked.

## MCP

`src/mcp.mjs` in the dashboard image is a read-only MCP server over the bookings and contracts. Claude Code starts it with `kubectl -n geldzaken exec -i deploy/geldzaken -c dashboard -- node src/mcp.mjs`, so the right to exec into the Pod is the login. It opens no port and holds no Actual credentials.

## Checks

- `kubectl -n geldzaken exec deploy/geldzaken -c dashboard -- node src/controle.mjs --bank`:
  exit 2 means no bank state yet, exit 3 a missing, stale or manual source.
- `kubectl -n geldzaken logs deploy/geldzaken -c sync --tail 20` carries only fixed status lines,
  never counterparties or amounts.
- Bank consent lapses after at most 90 days. Re-authorise in Actual on the existing account.
