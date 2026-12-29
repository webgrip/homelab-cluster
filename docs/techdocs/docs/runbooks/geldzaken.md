# Geldzaken

Geldzaken is the owner's personal money dashboard (repository `webgrip/geldzaken`). The app itself is a
Cloudflare Worker at `geldzaken.webgrip.nl`. The cluster only fetches bank bookings and delivers them to
that app. It runs in the `geldzaken` namespace as two Deployments from one app-template HelmRelease:

| Deployment | Containers | Volumes |
| --- | --- | --- |
| `geldzaken` | `sync`: the Actual bank sync and the delivery to the app | `geldzaken-standen`, `geldzaken-cache`, the optional Secret `geldzaken-actual` |
| `geldzaken-actual` | Actual Budget server (port 5006), Service `actual` | `geldzaken-actual` |

Every volume except the derived `geldzaken-standen` is enrolled in the nightly Longhorn backup.

The volume `geldzaken-scherm` belongs to the old dashboard, which no longer runs. Nothing mounts it. It
holds the owner's old settings, tasks and imported profile, and stays until the owner asks to delete it.

## Access

`actual.<domain>` is public: its route sits on `envoy-external`, behind the Cloudflare tunnel
([ADR-0094](../adr/adr-0094-geldzaken-is-public-behind-authentik-and-a-passkey.md)). It sits
behind the gateway's OIDC `SecurityPolicy` with the Authentik client `geldzaken`. Authentik issues that client a token only to
the group of the `personal-finance` capability, granted to its owner by name, and only after a passkey
(`passkey_required`). Someone without one is refused; they enroll it in Authentik under **Settings →
MFA Devices → Passkey or security key**. Actual keeps its own login behind that.

`blackbox-actual` fails when the hostname answers anything but a redirect to Authentik.
`GeldzakenGateOpen` pages when Actual itself answers, so when the Authentik gate is gone.

## Images

`ghcr.io/webgrip/geldzaken-bank` is built by the `Release images`
GitHub Actions workflow of `webgrip/geldzaken`, on a published release or a manual run with a
version, and is signed keyless with cosign through GitHub's OIDC token. The cluster pulls it through
the Harbor GHCR proxy, `harbor.<domain>/ghcr/webgrip/geldzaken-*`, pinned by tag and digest.
Kyverno's `image-verify-geldzaken-audit` checks the signature against that workflow's identity.

## First start

1. Open Actual, set its own server password, and create the budget.

2. Link the banks in Actual as in the repository's `docs/BANKEN.md`. The Enable Banking callback is
   `https://actual.<domain>/enablebanking/auth_callback`.

3. Give the sync loop its Actual credentials: in Actual, **Settings → API keys**, a key with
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

ING Privé, ING WebGrip, PayPal Privé and SNS Privé are linked in Actual through Enable Banking, and `sync` fetches them every twelve hours. The ING credit card has no link: the owner reads its export into the app at `geldzaken.webgrip.nl`, not here.

To fill a gap in a linked account in Actual itself, import an export by account name:

```sh
kubectl -n geldzaken exec -i deploy/geldzaken -c sync -- node src/importeer.mjs "ING Privé" < export.csv
```

The cluster does not watch how fresh the bookings are. The app does: it warns after twelve hours without a delivery, on its own pages only.

## Checks

- `kubectl -n geldzaken logs deploy/geldzaken -c sync --tail 20` carries only fixed status lines,
  never counterparties or amounts.
- Bank consent lapses after at most 90 days. Re-authorise in Actual on the existing account.
