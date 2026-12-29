---
status: proposed
date: 2026-12-21
---

# Geldzaken's dashboard and Actual are public behind Authentik and a passkey

Technical Story: owner request (2026-12-21), to open `geld.${SECRET_DOMAIN}` from the internet.
Extended the same day to `actual.${SECRET_DOMAIN}`, also on the owner's request. Narrows
[ADR-0021](adr-0021-lan-only-exposure.md) for these two hostnames.

**Amended 2026-12-29:** the dashboard is off, because its successor runs on Cloudflare at
`geldzaken.webgrip.nl`. `geld.${SECRET_DOMAIN}` no longer exists, and what this decision says about it is
history. It still holds for `actual.${SECRET_DOMAIN}`.

## Context and Problem Statement

The dashboard shows the owner's bank bookings and takes their bank exports as uploads. It answered on
the LAN only, so reading it or uploading an export from a phone needed the VPN. Authentik's sign-in
is already public ([ADR-0092](adr-0092-authentik-sign-in-is-public-through-the-tunnel.md)), so the
login works from anywhere. What has to stand between the internet and this data?

Actual holds the bookings and the bank links. Each link needs the owner's consent again within 90
days, and the bank then returns the owner's browser to `actual.${SECRET_DOMAIN}`, so on the LAN only
that renewal works at home alone.

## Decision Drivers

* The owner reaches the dashboard from any network, without a VPN.
* One stolen session or password does not open the bank records.
* Nothing becomes public that does not have to be.

## Considered Options

* **Publish the dashboard and Actual, with a passkey on every Authentik authorization**
* Publish the dashboard only, with that passkey, and keep Actual on the LAN
* Publish them with the Authentik login as it is
* Keep them on the LAN and use the WireGuard VPN

## Decision Outcome

Chosen option: **publish the dashboard and Actual, with a passkey on every Authentik
authorization**. The `geldzaken` and `geldzaken-actual` HTTPRoutes sit on `envoy-external`,
`geldzaken` is among the namespaces that may attach there, and the Authentik client both routes share
has `passkey_required`.

Two gates stand in a row for both: the gateway's OIDC policy, which only the `personal-finance`
capability passes, and a passkey with user verification. Actual adds its own password, set by the
owner. The dashboard had a generated password too; the owner had it removed on 2026-12-22, because
typing it after the passkey was a nuisance (`GELDZAKEN_LOGIN: extern`).

### Consequences

* Good, because the dashboard, its uploads and renewing a bank consent work from anywhere.
* Good, because a stolen Google session alone does not open it.
* Bad, because the Cloudflare tunnel ends TLS at Cloudflare, which can technically read every page
  and every uploaded export. For Actual that includes the Enable Banking key while the owner uploads
  it. The VPN option does not have this.
* Bad, because a flaw in Envoy's OIDC filter or in Authentik now matters for this data from the
  internet. Actual's own password is a gate that depends on neither. The dashboard has none, so
  such a flaw opens it.
* Bad, because Actual can also change the bookings and holds the read-only bank links, so more is at
  stake than with the dashboard alone.

### Confirmation

* `blackbox-geldzaken` and `blackbox-actual` ask `envoy-external` for each hostname without a session
  and fail unless the answer is a redirect to Authentik; `GeldzakenGateOpen` pages when the
  application itself answers.
* `tofu/broker/tests/passkey.tftest.hcl` fails when the client loses the passkey flow.

## Pros and Cons of the Options

### Publish the dashboard only, and keep Actual on the LAN

* Good, because the bank links and the booking store do not face the internet.
* Bad, because renewing a bank consent and correcting a booking then work at home only.

### Publish them with the Authentik login as it is

* Good, because nothing extra is asked at sign-in.
* Bad, because the Google session is then the only personal factor before the application's password.

### Keep them on the LAN and use the WireGuard VPN

* Good, because no third party can read the traffic and nothing faces the internet.
* Bad, because every visit and upload away from home needs the VPN first.

## More Information

* Runbook: [Geldzaken](../runbooks/geldzaken.md).
