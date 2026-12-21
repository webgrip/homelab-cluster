---
status: proposed
date: 2026-12-21
---

# Geldzaken's dashboard is public behind Authentik and a passkey, Actual stays on the LAN

Technical Story: owner request (2026-12-21), to open `geld.${SECRET_DOMAIN}` from the internet.
Narrows [ADR-0021](adr-0021-lan-only-exposure.md) for one hostname.

## Context and Problem Statement

The dashboard shows the owner's bank bookings and takes their bank exports as uploads. It answered on
the LAN only, so reading it or uploading an export from a phone needed the VPN. Authentik's sign-in
is already public ([ADR-0092](adr-0092-authentik-sign-in-is-public-through-the-tunnel.md)), so the
login works from anywhere. What has to stand between the internet and this data?

## Decision Drivers

* The owner reaches the dashboard from any network, without a VPN.
* One stolen session or password does not open the bank records.
* Nothing becomes public that does not have to be.

## Considered Options

* **Publish the dashboard only, with a passkey on every Authentik authorization**
* Publish it with the Authentik login as it is
* Keep it on the LAN and use the WireGuard VPN

## Decision Outcome

Chosen option: **publish the dashboard only, with a passkey on every Authentik authorization**. The
`geldzaken` HTTPRoute moves to `envoy-external`, `geldzaken` joins the namespaces that may attach
there, and the Authentik client gets `passkey_required`. Actual keeps its route on `envoy-internal`.

Three gates stand in a row: the gateway's OIDC policy, which only the `personal-finance` capability
passes; a passkey with user verification; and the dashboard's own generated password.

### Consequences

* Good, because the dashboard and its uploads work from anywhere.
* Good, because a stolen Google session alone does not open it.
* Bad, because the Cloudflare tunnel ends TLS at Cloudflare, which can technically read every page
  and every uploaded export. The VPN option does not have this.
* Bad, because a flaw in Envoy's OIDC filter or in Authentik now matters for this data from the
  internet. The dashboard's password is the gate that depends on neither.
* Neutral, because Actual shares the client, so its login on the LAN asks for the passkey too.

### Confirmation

* `blackbox-geldzaken` asks `envoy-external` for the dashboard without a session and fails unless the
  answer is a redirect to Authentik; `GeldzakenGateOpen` pages when the dashboard itself answers.
* `tofu/broker/tests/passkey.tftest.hcl` fails when the client loses the passkey flow.
* From outside the LAN, `https://actual.${SECRET_DOMAIN}` does not resolve.

## Pros and Cons of the Options

### Publish it with the Authentik login as it is

* Good, because nothing extra is asked at sign-in.
* Bad, because the Google session is then the only personal factor before the dashboard password.

### Keep it on the LAN and use the WireGuard VPN

* Good, because no third party can read the traffic and nothing faces the internet.
* Bad, because every visit and upload away from home needs the VPN first.

## More Information

* Runbook: [Geldzaken](../runbooks/geldzaken.md).
