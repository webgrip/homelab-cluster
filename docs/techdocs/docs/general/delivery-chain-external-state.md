# Delivery chain: state that git does not hold

> Inventory taken 2026-10-18 against `origin/main` of this repo, `origin/development` of
> `ploeg-hq/ploeg` (8ffd3b7) and of `webgrip/unfold`, read-only `gh api` calls, and anonymous
> Forgejo API reads. No secret value was read. Plan for
> [ADR-0069](../adr/adr-0069-one-delivery-contract.md) and the
> [delivery contract RFC](../rfc/rfc-unfold-release-train.md).

## The question

The delivery chain is:

```text
Ploeg (GitHub ploeg-hq/ploeg)
  → release + contract bundle on GHCR
  → Unfold (Forgejo webgrip/unfold) opens/merges its Ploeg bump
  → Unfold image + chart on Harbor
  → homelab-cluster bump by Renovate, merged on e2e, applied by Flux
```

Every hop depends on state that lives in a forge, a registry or the vault rather than in a
manifest: bot users, tokens, branch rules, webhooks, CI variables. If that state is lost, or the
estate is rebuilt elsewhere, git alone does not bring the chain back. This page lists that state
(part A) and names the mechanism that should own each item (part B).

**Terms used below.** *Reconciled* means a controller or scheduled job rewrites the state from git
on its own (Flux, a CronJob, tofu-controller). *Script* means a person runs a script from this
repo with the right environment; the result is right once and then drifts. *Hand* means a
person clicked it or typed it. *Provided* means a value that came from outside the estate (an
account's API key) and was typed into OpenBao once; it cannot be regenerated, only re-issued by
the provider. The secrets levels L0–L5 are those of
[ADR-0055](../adr/adr-0055-one-secrets-model-six-levels.md).

## What is already declarative

Large parts of the chain already rebuild from git. They are listed so the gaps stand out.

| State | Owner in git | How |
| --- | --- | --- |
| Harbor projects (`webgrip`, the proxy-cache projects), proxy registries, robots `webgrip+ci` and the Renovate robot, retention, immutability, scanning, GC | `kubernetes/apps/harbor/harbor/app/harbor-proxy-config.*` | hourly CronJob against the Harbor API; robot secrets from `password-generator-32`, pushed to OpenBao |
| Forgejo bots `renovate`, `webgrip-ci`, `unfold-reports`, `agent-builder`, `agent-reviewer`, their team memberships and tokens | provisioner Jobs/CronJobs in `kubernetes/apps/renovate/renovate-operator/forgejo-provisioner` and `kubernetes/apps/forgejo/forgejo-actions-secrets/app` | idempotent API calls with the Forgejo admin credential; passwords from generators; tokens written to Secrets and PushSecret to OpenBao |
| Forgejo producer bot `ploeg-release` | retired 2026-11-16 | Unfold moved to `unfold-hq/unfold`, so Ploeg's release consumer is GitHub-only and nothing reads the bot's token. Its provisioner, PushSecret and alerts are gone; the Forgejo user, its token `ploeg-release-hook` and OpenBao `forgejo/ploeg-release` are left for the owner to delete ([unfold-hq runbook](../runbooks/github-app-unfold-hq.md#still-open-after-pr-3)) |
| Forgejo org and repo Actions secrets (`WEBGRIP_CI_TOKEN`, `WEBGRIP_INVENTORY_TOKEN`, `HARBOR_ROBOT_*`, `GHCR_*`, `CLOUDFLARE_*`, `TECHDOCS_S3_*`) | `forgejo-actions-secrets.cronjob.yaml` | L3 bridge, hourly, validated against the provider |
| Forgejo package-to-repo links | `forgejo-package-link-reconciler.cronjob.yaml` | CronJob |
| OpenBao policies, auth roles (`ci-unfold`, the Forgejo OIDC signing role, `access-plane`) | `kubernetes/apps/security/openbao/bootstrap/` | bootstrap CronJob running `config.sh` |
| Authentik groups, Harbor group memberships, OIDC capability projections | `kubernetes/apps/security/access-plane/` | tofu-controller with the `authentik`, `harbor` and `vault` providers |
| Renovate jobs, presets wiring, GitHub App token minting | `kubernetes/apps/renovate/renovate-operator/jobs/` | RenovateJob CRs; CronJob `renovate-github-app-token` mints installation tokens every 15 minutes |
| Delivery verify alerts (P4 slice 1) | `prometheusrule-delivery-verify.yaml` | VMRule |

## A. Inventory of state git does not reconcile

"Fresh install" answers: could a rebuild from git alone, plus the L0 floor, recreate it?

### GitHub (`ploeg-hq/ploeg`, `webgrip` mirrors)

| # | What | Where | Created by today | Fresh install | Failure if missing or drifted |
| --- | --- | --- | --- | --- | --- |
| G1 | Ruleset **Protect development** (id 24451069): no deletion, no force push, required check `verify`, admin bypass | GitHub repo rulesets | hand, 2026-10-04; modelled as entry `ploeg-hq/ploeg` in the repo-config model (`kubernetes/apps/repo-config/repo-config/model/repos.yaml`), applied by `Terraform/ploeg-hq` since 2026-10-23 | after the App step | `development` accepts red or rewritten history; candidates cut from unverified code |
| G2 | Ruleset **Protect main** (24445411), same rules | GitHub | hand; modelled, as G1 | after the App step | same for stables |
| G3 | Ruleset **Release tags are immutable** (24445407): `refs/tags/v*`, no bypass | GitHub | hand; modelled, as G1 | after the App step | a moved tag changes what a pinned version means; Harbor and Unfold pins stop being reproducible |
| G4 | Repo settings: public, default branch `development`, Actions on, default workflow permission `read`, Actions may not approve PRs | GitHub | hand; modelled (repository, default branch, Actions and workflow permissions), as G1 | after the App step | wrong default branch breaks the release workflows; write-default tokens widen every job |
| G5 | Visibility of GHCR packages `ploegd`, `claude-runner`, `charts/ploeg`, `ploeg-contract` (all public today) | GHCR package settings | hand, per package, after its first push | no | Harbor's `ghcr` proxy and Unfold's bundle pull get 401/404; a new package is private until someone clicks |
| G6 | Repo variable `RELEASE_CONSUMERS` (JSON consumer list, D5) | GitHub Actions variables | set since 2026-10-23 from the `release_consumers` field of `ploeg-hq/ploeg` in the repo-config model ([switch](../runbooks/github-app-ploeg-hq.md#switching-ploeg-unfold-bumps-to-the-producer-d5)); branch `ci/notify-release-consumers` (ploeg#173) reads it | after the App step and the switch | consumer job skips silently: no Unfold bump PR is opened |
| G7 | Repo secret `RELEASE_CONSUMER_TOKEN_FORGEJO` (Forgejo token of the producer bot, D6) | GitHub Actions secrets | **retired 2026-11-16**: the bridge no longer publishes it, because Ploeg's only release consumer is `unfold-hq/unfold` on GitHub (G15). The copy already on `ploeg-hq/ploeg` stays until the owner deletes it | n/a | none: Ploeg's release workflow reads it as optional |
| G8 | Renovate GitHub App (registration, private key, installation on the `webgrip` org) | GitHub App settings; key in OpenBao `renovate/operator` | hand | key: provided L1; app: no | `webgrip-gitops` RenovateJob and GHCR lookups for Renovate fail (`RenovateTokenMinterFailing`) |
| G9 | Classic PAT `github/ci-pat` (`repo` + `write:packages`) | GitHub user settings; OpenBao `github/ci-pat` | hand | provided L1 | Forgejo CI cannot mirror Unfold images to `ghcr.io/webgrip/*` or mirror Releases |
| G10 | Push credential of Forgejo → GitHub push mirrors: one write deploy key per GitHub repository, private key in Forgejo. Was a person's PAT `GH_MIRROR_TOKEN` until [ADR-0091](../adr/adr-0091-github-push-mirrors-push-with-a-deploy-key-the-reconciler-registers.md) | Forgejo DB (private key), GitHub deploy keys (public key) | reconciler `github-config/github-mirrors` with the `webgrip-gitops` App (`administration: write`) | yes, once the App has that permission | a removed key is registered again within 15 minutes. Without the permission, old token mirrors stay and stop when their token expires (2026-07-25, 2026-11-17): `GitHubMirrorDeployKeyAccessMissing`, `GitHubMirrorError`, `GitHubMirrorStale` ([runbook](../runbooks/github-mirrors.md)) |
| G11 | Mirror repos `github.com/webgrip/*` (e.g. `webgrip/unfold`) | GitHub | hand; since 2026-10-27 every live mirror is a tracked entry (`mirror_of`, no settings) in the repo-config model, and CronJob `github-config/github-mirrors` copies missing Forgejo releases to it ([ADR-0085](../adr/adr-0085-github-push-mirrors-are-tracked-in-the-model-and-reconciled-for-drift-and-releases.md)) | listed in the model; the repositories themselves are not created from it | push mirror errors; GitHub copies of releases vanish. `MirrorModelDrift` names a GitHub copy outside the model |
| G12 | Renovate GitHub App for `ploeg-hq` (registration, private key, installation on `ploeg-hq/ploeg`), separate from `ploeg-hq-gitops` | GitHub App settings; key in OpenBao `github/ploeg-hq-renovate-app` (V9) | created and installed on `ploeg-hq/ploeg`; CronJob `renovate/renovate-github-app-token-ploeg-hq` mints its token and RenovateJob `ploeg-hq` uses it ([runbook](../runbooks/github-app-ploeg-hq.md#the-renovate-app)). The bridge also publishes its id and key to `ploeg-hq/ploeg` as `AGENT_IMAGE_PINS_GITHUB_APP_ID` and `AGENT_IMAGE_PINS_GITHUB_APP_PRIVATE_KEY` for Ploeg's scheduled Agent image pins workflow, the one Ploeg workflow that opens a pull request in `ploeg-hq/ploeg` itself ([which App each secret carries](../runbooks/github-app-ploeg-hq.md#which-app-each-ploeg-hq-actions-secret-carries)) | key: provided L1; app: no | `ploeg-hq/ploeg` gets no dependency or security update PRs (`GitHubAppPloegHqRenovatePending`, info) and the Agent image pins workflow cannot mint a token (`GitHubSecretsBridgeSourcePending`, info) |
| G13 | Renovate GitHub App `wellhead-dev-renovate` (App ID 5500760, installation 175945578 on `wellhead-dev/wellhead`) | GitHub App settings; key in OpenBao `github/wellhead-dev-renovate-app` (V10) | created and installed 2026-10-27; CronJob `renovate/renovate-github-app-token-wellhead-dev` and RenovateJob `wellhead-dev` ([runbook](../runbooks/github-app-wellhead-dev.md)) | key: provided L1; app: no | `wellhead-dev/wellhead` gets no dependency or security update PRs (`GitHubAppWellheadDevRenovatePending`, info) |
| G14 | GitHub App `unfold-hq-gitops` (registration, private key, installation on `unfold-hq/unfold`) | GitHub App settings; key in OpenBao `github/unfold-hq-app` (V11) | **not created**; `Terraform/unfold-hq` is suspended and the `unfold-hq/unfold` bridge targets no-op until it exists ([runbook](../runbooks/github-app-unfold-hq.md)) | key: provided L1; app: no | no rulesets or settings on `unfold-hq/unfold` from git; its Cloudflare secrets are not published (`GitHubAppUnfoldHqPending`, info) |
| G15 | GitHub App `unfold-hq-bot` (registration, private key, installation on `unfold-hq/unfold`), separate from `unfold-hq-gitops` | GitHub App settings; key in OpenBao `github/unfold-hq-bot-app` (V12) | **not created**; CronJob `renovate/renovate-github-app-token-unfold-hq` and RenovateJob `unfold-hq` are built and no-op until it exists; the bridge publishes the key to `ploeg-hq/ploeg` as `RELEASE_CONSUMER_GITHUB_APP_ID` and `RELEASE_CONSUMER_GITHUB_APP_PRIVATE_KEY` for Ploeg's release-consumers job, which acts in `unfold-hq`. The App belongs on `unfold-hq` only, so no Ploeg workflow can use it against `ploeg-hq/ploeg`; the Agent image pins workflow uses the G12 App instead ([runbook](../runbooks/github-app-unfold-hq.md#the-secrets-bridge)) | key: provided L1; app: no | `unfold-hq/unfold` gets no Renovate PRs and Ploeg's release cannot open the pin PR there (`GitHubAppUnfoldHqBotPending`, `GitHubSecretsBridgeSourcePending`, info) |
| G16 | Repo secrets `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_DNS_READ_TOKEN` on `unfold-hq/unfold` | GitHub Actions secrets | **not set**; CronJob `github-secrets-bridge/github-secrets-bridge` publishes them from `secret/cloudflare/deploy` and `secret/cloudflare/dns/unfoldhq-dev-ro` once G14 exists | after the App step | Unfold's site deploy and DNS workflows on GitHub cannot reach Cloudflare; a hand-set copy would go stale with the monthly deploy-token rotation |
| G17 | GitHub App `unfold-hq-ploeg` (registration, private key, webhook secret, installation on `unfold-hq/unfold`), the homelab Ploeg's forge identity | GitHub App settings; key in OpenBao `github/unfold-hq-ploeg-app` (V13) | **not created**; nothing reads it until Ploeg can span two forges ([runbook](../runbooks/github-app-unfold-hq.md#the-ploeg-app-unfold-hq-ploeg)) | key: provided L1; app: no | Ploeg Runs for Unfold cannot push to `unfold-hq/unfold` |

### Forgejo (`forgejo.webgrip.dev`)

| # | What | Where | Created by today | Fresh install | Failure if missing or drifted |
| --- | --- | --- | --- | --- | --- |
| F1 | Branch protection on `homelab-cluster` `main`: push `ryangr0`, merge `ryangr0`,`renovate`, the four `e2e /` status contexts | Forgejo DB | **repo-config module** (`homelab` profile, applied hourly since 2026-10-18); lock-out guard in the schema and a module precondition | yes, from the model | owner lock-out (happened 2026-08-05), or `platformAutomerge` merges a red Renovate PR (P1b prerequisite 1, D8) |
| F2 | Branch protection on `webgrip/unfold` `development` and `main`, with `ploeg-docs` required on `development` | Forgejo DB | **repo-config module** (`repos.yaml` `unfold.branches`). Neither rule has a push or merge whitelist live: anyone with write pushes and merges, status checks gate the PR | yes, from the model | a Ploeg bump with a vocabulary clash merges red (ADR-0041) |
| F3 | Branch protection on the other chain repos (`semantic-release-config`, `workflows`, `renovate-config`, `infrastructure`) | Forgejo DB | `workflows` `main` (no whitelists) is in the repo-config module; the others have no rule live | partly | `webgrip-ci` missing from the push whitelist stops semantic-release; unprotected library tags move |
| F4 | Per-repo webhook → `renovate-operator` with a top-level `authorization_header` | Forgejo DB | script: `--only webhook` | no | Dependency Dashboard clicks wait for the hourly run; a nested header 401s silently |
| F5 | Repo units and merge settings (PRs, Releases, Actions on; merge styles; delete branch after merge) | Forgejo DB | **repo-config module** for PRs, Releases, Actions and merge settings; `forgejo-sync.sh --only settings` is retired | yes, from the model | Renovate skips repos with PRs off; semantic-release has no Releases tab |
| F6 | Topics (`renovate`) used for discovery | Forgejo DB | hand; `scripts/renovate-discovery-drift.sh` detects | no | repo drops out of Renovate autodiscovery |
| F7 | Push mirrors Forgejo → GitHub | Forgejo DB | reconciler `github-config/github-mirrors`, from the repo-config model ([ADR-0091](../adr/adr-0091-github-push-mirrors-push-with-a-deploy-key-the-reconciler-registers.md)) | yes | a deleted mirror is created again within 15 minutes; until then the GitHub copy goes stale |
| F8 | Pull mirror of `ploeg-hq/ploeg` on Forgejo | Forgejo DB | hand, New Migration form | no | read-only copy only; nothing in the chain reads it after D2, so low impact |
| F9 | Unfold repo Actions variables `UNFOLD_RELEASES_ENABLED`, `UNFOLD_DOCS_PUBLISH_ENABLED` | Forgejo DB | hand, repo settings | no | releases and docs publishing are skipped without an error |
| F10 | Producer bot `ploeg-release`: merging on `unfold` `development` | Forgejo, repo-config model | **retired 2026-11-16** with the archive of `webgrip/unfold`. The archived entry in `repo-config/model/repos.yaml` still names `ploeg-release` in its `development` merge list, so that rule plans no change | n/a | none |

### OpenBao provided values (L1, typed once by a person)

These are read by ExternalSecrets in git, so the *wiring* is declarative; the *value* is not.

| # | KV path | Holds | Origin | Failure if lost |
| --- | --- | --- | --- | --- |
| V1 | `forgejo/admin` | Forgejo admin username, password | seeded from SOPS; OpenBao is the original since 2026-11-01, when the write-back PushSecret went | every Forgejo provisioner stops; Forgejo chart cannot create its admin |
| V2 | `forgejo/oidc` | Authentik client for Forgejo login | seeded from SOPS | SSO login fails; local admin still works |
| V3 | `renovate/operator` | Renovate GitHub App id, installation id, private key; Docker Hub user and token | provided | G8 failure; Docker Hub rate limits |
| V4 | `renovate/webhook-auth` | bearer token list for the operator's webhook receiver | seeded from SOPS; OpenBao is the original since 2026-11-01, when the write-back PushSecret went | release relay and every F4 hook get 401; the chain falls back to the hourly schedule |
| V5 | `harbor/registry-proxy` | Docker Hub and GHCR pull credentials for Harbor's proxy projects | provided | proxy pulls fall back to anonymous limits or fail for private GHCR |
| V6 | `cloudflare/tunnel`, `cloudflare/manager` (and the tunnel object at Cloudflare) | tunnel token in front of `forgejo.webgrip.dev`; the token that mints the rolled deploy and DNS tokens | provided | GitHub-hosted runners cannot reach Forgejo (G6/G7 calls, npm registry, `semantic-release-config` clone); Unfold site deploys stop |
| V7 | `openvsx/unfold`, VS Marketplace PAT and Azure ids | extension publishing for Unfold, until 2026-11-16 | provided; nothing reads it since Unfold publishes to Open VSX with Trusted Publishing from GitHub | none |
| V8 | `github/ci-pat` | see G9 | provided | see G9 |
| V9 | `github/ploeg-hq-renovate-app` | App id, installation id, private key of the G12 App | provided, stored (the token minter reads it) | see G12 |
| V10 | `github/wellhead-dev-renovate-app` | App id, installation id, private key of the G13 App | provided, stored 2026-10-27 | see G13 |
| V11 | `github/unfold-hq-app` | App id, installation id, private key of the G14 App | provided, **not yet stored** | see G14 |
| V12 | `github/unfold-hq-bot-app` | App id, installation id, private key of the G15 App | provided, **not yet stored** | see G15 |
| V13 | `github/unfold-hq-ploeg-app` | App id, installation id, private key and webhook secret of the G17 App | provided, **not yet stored** | see G17 |

V8 is the vault copy of G9 and is counted once below.

### Count

| Category | Hand or script, not reconciled | Of which not yet created |
| --- | --- | --- |
| GitHub (G1–G12) | 12 | 3 (G6, G7, G12) |
| Forgejo (F1–F10) | 10 | 1 (F10) |
| OpenBao provided values (V1–V7, V9) | 8 | 1 (V9) |
| Harbor | 0 | 0 |
| Authentik | 0 | 0 |
| **Total** | **30** | **5** |

Plus one stale item: P1b of the RFC named a Ploeg secret `RENOVATE_TRIGGER_TOKEN` and variable
`RENOVATE_TRIGGER_URL`. D5 replaced that hop with the producer opening the PR; neither is set and
neither should be.

### External services the chain depends on

| Service | Used by | What breaks without it |
| --- | --- | --- |
| GitHub (api.github.com, hosted `ubuntu-24.04` runners, Releases) | Ploeg CI and releases; Renovate `webgrip-gitops`; mise and tofu provider downloads | Ploeg cannot release at all |
| GHCR (`ghcr.io/ploeg-hq/*`, `ghcr.io/webgrip/*`) | Ploeg images, chart, contract bundle; Unfold's public mirror; Harbor `ghcr` proxy | Unfold cannot fetch the bundle; homelab cannot pull Ploeg |
| Cloudflare (tunnel, DNS, Workers) | public reach of `forgejo.webgrip.dev` from GitHub runners; Unfold site | Ploeg → Unfold hop stops; site deploy stops |
| Let's Encrypt (cert-manager ClusterIssuer) | TLS on `forgejo.*`, `harbor.*` | certificates expire after 90 days |
| proxy.golang.org, PyPI, npmjs, the Forgejo npm registry | Go module `github.com/ploeg-hq/ploeg`, uv, pnpm, `@webgrip/semantic-release-config` | builds fail at dependency fetch |
| Docker Hub, quay.io, registry.k8s.io, mcr, code.forgejo.org, dhi.io, mirror.gcr.io | Harbor proxy-cache upstreams | pulls of uncached images fail |
| registry.opentofu.org | tofu-controller `tofu init` | every tofu module in part B stops planning |
| Open VSX, VS Marketplace (Azure) | Unfold extension | extension release only |
| Garage off-site (Hetzner) | OpenBao snapshots, CNPG WAL | recovery of L1 values, not the live chain |

## B. Plan: one owner per item

### Mechanisms

| Mechanism | Owns | Exists today? | Bootstrap credential it needs |
| --- | --- | --- | --- |
| **Forgejo repo-config module** ([RFC](../rfc/rfc-forgejo-repo-config-gitops.md), epic VIK-1302): tofu-controller + `svalabs/forgejo` provider, `profiles.yaml` + `repos.yaml` model, Terraform object `repo-config` in namespace `repo-config` | F1, F2, F5, the `workflows` part of F3 | **yes** since 2026-10-18: 27 repositories and 5 branch protection rules, `approvePlan: auto`, hourly. `ForgejoRepoConfigNotReady` and `ForgejoRepoConfigApplyChangedSomething` watch it | a `forgejo-repo-config` bot token, minted by a provisioner from V1 and read through OpenBao Kubernetes auth |
| **Forgejo identity provisioners** (the `unfold-reports-provisioner` pattern) | F10 user, collaboration and token | **yes**, the pattern runs in production | V1 |
| **GitHub module**: tofu-controller + `integrations/github` provider, app auth (`kubernetes/apps/repo-config/repo-config/tofu-github`, reading the same model as the Forgejo module since 2026-10-24, VIK-2320; one Terraform object per owner in `kubernetes/apps/github-config/`) | G1–G4, G6 for `ploeg-hq`; archiving the `webgrip` push mirrors and forks with a second App ([runbook](../runbooks/github-app-webgrip.md)); later G11 | **yes** for `ploeg-hq` since 2026-10-23 (VIK-2223); `Terraform/webgrip` built 2026-10-24 and suspended until the `webgrip` App exists | one GitHub App per owner (`ploeg-hq`, `webgrip`) with Administration, Actions variables and Secrets write on the listed repos; its private key in OpenBao |
| **GitHub L3 bridge** (`kubernetes/apps/github-secrets-bridge`) | G7 and any other GitHub Actions secret | **built 2026-10-18** (VIK-2224), runs hourly, no-ops with `GitHubAppPloegHqPending` (info) until the App exists | the same GitHub App; encrypts each value with the repo public key (sealed box), so no value enters tofu state |
| **Harbor provisioner** | Harbor | **yes** | `harbor/admin`, generated |
| **Access plane** | Authentik, Harbor memberships | **yes** | already wired |
| **ESO generators** | V1, V2, V4 once re-homed | **yes** | none |

Secrets stay out of tofu state, as the repo-config RFC §8.1 rows 18 and 21 decided: tofu owns
shape (rules, whitelists, variables, hooks), provisioners and bridges own values.

### The irreducible floor

After part B, a rebuild needs exactly this from a person:

1. **L0**, unchanged: age key, `talsecret`, `cluster-secrets`, OpenBao unseal key.
2. **External accounts that only their provider can issue a credential for**, stored once in L1:
   - one GitHub App private key per GitHub owner (`ploeg-hq` for the GitHub module and bridge;
     the existing Renovate App on `webgrip`). Creating and installing a GitHub App needs the
     GitHub web UI, even through the manifest flow.
   - the Cloudflare manager token (it mints every other Cloudflare token already).
   - the Docker Hub token, the Open VSX PAT, the VS Marketplace PAT.
   - the classic PAT in G9, unless GHCR accepts installation tokens of the GitHub App for push;
     test that before retiring it.
3. **One click per new GHCR package** (G5). GitHub has no REST endpoint that changes a container
   package's visibility. The best git can do is detect it: an anonymous `tags/list` probe per
   package, alerting on non-200.

Everything else, including V1, V2 and V4, can be born in-cluster from generators: Forgejo creates
its admin from the Secret it is given, Authentik's client secret for Harbor already comes from a
generator, and the webhook bearer list can be several generator outputs joined by the
ExternalSecret template.

### The `ploeg-release` bot today

Retired on 2026-11-16 with the move of Unfold to `unfold-hq/unfold`; the table records the plan as
it was.

| Piece | Declarative with what exists? | How, or what is missing |
| --- | --- | --- |
| Forgejo user `ploeg-release` | **yes** | copy `unfold-reports-provisioner.cronjob.yaml`: generator password, `POST /admin/users`, idempotent |
| Write on `webgrip/unfold` only | **yes** | same provisioner: `PUT /repos/webgrip/unfold/collaborators/ploeg-release` with `write`; not a team member |
| Token (`write:repository`, `write:issue`, `read:user`) | **yes** | same provisioner: keep while it authenticates, otherwise re-mint and revoke the rest; Secret → PushSecret → OpenBao `forgejo/ploeg-release` |
| Merge-whitelist entry on `development` | **not needed** | `development` has no merge whitelist live, so the write collaboration is enough. The rule itself (including `ploeg-docs`) is owned by the repo-config module, and `forgejo-sync.sh --only protect` is retired, so no hand sweep can rewrite it |
| GitHub secret `RELEASE_CONSUMER_TOKEN_FORGEJO` | **after the App step** | the GitHub L3 bridge is built; it waits only for the `ploeg-hq` GitHub App ([owner steps](../runbooks/github-app-ploeg-hq.md#owner-steps-the-one-ui-step)). GitHub-hosted runners cannot reach the LAN-only OpenBao, so an L4 OIDC read is not available |
| GitHub variable `RELEASE_CONSUMERS` | **after the App step and the switch** | the GitHub module holds it as the `release_consumers` field of `ploeg-hq/ploeg` in the repo-config model; the same App |

So three of six pieces can land today with one new CronJob; the other three wait on two missing
mechanisms. Until then the honest interim is one ordered hand step list run by the owner, recorded
on the ticket, with the token copied from OpenBao (not re-minted) so the provisioner stays its
owner.

### Order of work

1. **Repo-config module, branch protection first** (VIK-1310, VIK-1311): **done 2026-10-18.**
   `homelab-cluster` `main` is the `homelab` profile with the four `e2e /` contexts live (the owner
   kept four, not seven); `webgrip/unfold` `development` requires `ploeg-docs`. `forgejo-sync.sh`
   refuses `--only protect` and `--only settings`. Turning on merge whitelists on `unfold` is an
   open owner decision: it would restrict merging, which is open to every writer today.
2. **`ploeg-release` provisioner**, the pattern above, with a staleness alert like
   `unfold-reports`.
3. **`ploeg-hq` GitHub App and the GitHub module**: import G1–G4 into state with `import` blocks,
   prove an empty plan, then own G6. Plan-only first, as the repo-config RFC does.
4. **GitHub L3 bridge** for G7, validated against the Forgejo API with the token it publishes, and
   alerting when stale. D5 goes live after this.
5. **Rest of the repo-config scope**: F4 webhooks (bearer from OpenBao), F6 topics, F9 variables,
   F5 settings. F7 push mirrors and G10 are done by the `github-mirrors` reconciler (ADR-0091).
6. **Re-home seeded values to generators**: V4, V2, V1. Their write-back PushSecrets, and 24
   others like them, were removed on 2026-11-01.
7. **GHCR visibility probe** for G5, and a test that GHCR accepts App installation tokens (retire
   G9 if so).
8. **Rebuild rehearsal**: on a scratch Forgejo and a fixture GitHub repo, apply the modules from an
   empty state and check that the chain cuts an rc and opens the Unfold PR with no other step.
   Until that passes, "reproducible" is a claim, not a property.

## Related

- [ADR-0050](../adr/adr-0050-per-repo-delivery-contract.md) branch protection contract and
  [rollout runbook](../runbooks/forgejo-branch-protection-rollout.md)
- [ADR-0055](../adr/adr-0055-one-secrets-model-six-levels.md) and the
  [L3 bridge runbook](../runbooks/secrets-level-3-bridge.md)
- [Renovate runbook](../runbooks/renovate.md), [Harbor runbook](../runbooks/harbor.md)
- Unfold ADR-0041 and Ploeg ADR 0119 (producer opens the consumer's PR)
