# Architecture Decision Records

One defensible decision per record — the durable answer to *"why is it built this way?"*.
Design exploration lives in [RFCs](../rfc/index.md); an RFC is the umbrella, its ADRs are the
individual choices. Operational procedure lives in [runbooks](../runbooks/index.md).
Coverage of the whole estate — which domains have records, which don't — is mapped in the
[decision landscape](landscape.md) (audited 2026-07-02).

## Conventions

- **Location:** `docs/techdocs/docs/adr/adr-NNNN-<kebab-title>.md`, zero-padded, monotonically
  increasing, never reused. Start from the template: [adr-0000-template.md](adr-0000-template.md).
- **Format: [MADR 4.0.0](https://adr.github.io/madr/)** (new records since 2026-07-12).
  `status` / `date` live in YAML frontmatter (`date` = when the decision was **last updated**,
  per MADR; MkDocs does not render frontmatter, so status is also visible in the table below and
  in the record's dated history). Bare-title `# H1`, then: Context and Problem Statement →
  (Decision Drivers) → Considered Options (chosen option first) → Decision Outcome
  ("Chosen option: …, because …" + Consequences as `Good/Bad, because` bullets + Confirmation:
  the concrete check that proves compliance) → (Pros and Cons of the Options) → More
  Information (parent RFC as `Technical story:`, dated history, cross-ADR relations).
  Exemplar: [ADR-0017](adr-0017-adopt-harbor.md).
- **Records keep their birth format.** ADRs written before 2026-07-12 are MADR 2.1.2
  (`* Status:`/`* Date:` bullets, Positive/Negative Consequences, `## Links`) and are **not**
  retro-migrated — amendments append in the record's own format. Sole exception: ADR-0017 was
  restructured to 4.0.0 (format-only) to serve as the exemplar.
- **ADRs are records, not living docs.** When reality changes (revert, partial rollout,
  supersession), append a dated entry to the ADR's **More Information** section (`## Links` in
  2.1.2-era records) and update `status`/`date` — never silently rewrite the body. A reversed
  decision gets a *new* ADR that supersedes the old. **This binds mechanical sweeps too**: a repo,
  tool, or service rename must update live pointers (prose that tells a reader where something *is*)
  while leaving dated history entries naming whatever they named on that date — they are a record of
  what was true then, and a global find-and-replace across them corrupts it.
- **Ordering (re-baselined 2026-07-03):** 0001–0039 read bottom-up through the stack — nodes
  first, then network, storage, delivery, and so on up to docs — so reading the set in order
  tells the story of the platform. This was a **one-time renumbering** (mapping
  [below](#renumbering-2026-07-03)); from here on, a new ADR simply takes the next free number
  and its layer is expressed by the section it joins in the table below, not by its number.
- **Register every new ADR** in the table below AND in `docs/techdocs/mkdocs.yml` nav (numeric
  slot). Verify with `./scripts/check-docs-links.sh` and
  `python3 scripts/validate_adr_consistency.py .` — both run in e2e CI, which enforces file ↔
  table consistency (status, date, sections). The `adr-writer` skill
  (`webgrip/ai-skills`) automates all of this and defers to these conventions.
- **Dates come from git** — `git log --follow --oneline -- <file>` or the triggering commit,
  never from memory. If no ratification commit exists, log
  `status corrected in audit YYYY-MM-DD` in the history; don't backdate acceptance. (Repo
  markdownlint MD060: table delimiter rows need spaced pipes, `| --- |`.)

## Status legend

| Status | Meaning |
| ------ | ------- |
| **proposed** | Decided to pursue, not yet ratified/implemented end-to-end. |
| **accepted** | Decided. Current source of truth. |
| **rejected** | Considered and declined; kept to prevent re-derivation. |
| **superseded by ADR-NNNN** | Replaced by a later ADR. Never deleted. |
| **deprecated** | No longer relevant, not directly replaced. |

The `Date` column is the decision's **last update** (MADR semantics); the dated history behind
any change lives in that ADR's **More Information** section (`## Links` in 2.1.2-era records).

## Records

### 1. Foundation — nodes & platform patterns

What the cluster runs on, and the cross-cutting patterns everything above assumes.

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0001](adr-0001-node-taxonomy.md) | Capability-based node taxonomy; retire fringe/nodegroup | accepted | 2026-10-11 |
| [0002](adr-0002-application-workload-placement.md) | Pin application workloads to the worker pool (hard) | accepted | 2026-10-04 |
| [0003](adr-0003-bootstrap-task-pattern.md) | Bootstrap / one-shot tasks — pick the lowest trigger tier | accepted | 2026-06-14 |
| [0062](adr-0062-talos-configs-from-plain-talosctl.md) | Talos machine configs come from plain talosctl gen config, driven by a node inventory | accepted | 2026-10-04 |

### 2. Network & zero trust

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0004](adr-0004-cilium-wireguard-encryption.md) | Transparent pod-to-pod encryption via Cilium WireGuard | accepted | 2026-06-12 |
| [0005](adr-0005-cilium-gateway-egress-for-oidc.md) | Identity-based egress to the gateway for server-side OIDC | accepted (superseded in scope by 0006) | 2026-10-04 |
| [0006](adr-0006-default-deny-network-policies.md) | Opt-in per-namespace default-deny NetworkPolicies | accepted | 2026-10-04 |
| [0054](adr-0054-forgejo-ssh-off-lan-cloudflare-tunnel.md) | Off-LAN git-SSH rides the Cloudflare Tunnel, on SSH key auth alone | accepted | 2026-09-02 |
| [0056](adr-0056-searxng-public-behind-gateway-basic-auth.md) | SearXNG goes public behind gateway-level basic auth, not naked | accepted | 2026-09-11 |
| [0057](adr-0057-google-only-login-closed-enrolment.md) | Google Workspace is the only interactive login; enrolment is closed; the password door stays, unlisted | accepted | 2026-10-04 |
| [0058](adr-0058-access-plane-one-module-one-model.md) | The access plane is one OpenTofu module reconciled by tofu-controller, from a four-file model | accepted | 2026-09-14 |
| [0059](adr-0059-per-user-kubernetes-identity-via-google.md) | Humans reach the Kubernetes API as themselves, via Google directly | accepted | 2026-09-14 |
| [0060](adr-0060-gateway-oidc-for-apps-without-a-login.md) | Applications without a login of their own sit behind the broker at the gateway | accepted | 2026-10-04 |
| [0063](adr-0063-kagent-machine-identity.md) | kagent acts only for the person asking: their broker token passes through, and machine principals keep only what pass-through cannot carry | proposed | 2026-10-04 |
| [0068](adr-0068-agents-reach-kubernetes-as-agent-email-read-only.md) | Agents reach the Kubernetes API on the person's own token, as `agent:<email>`, read-only | proposed | 2026-10-04 |
| [0070](adr-0070-agent-code-runs-restricted-and-in-its-own-kernel.md) | Agent code runs under the restricted Pod Security Standard and in a kernel of its own | accepted | 2026-10-24 |
| [0079](adr-0079-gvisor-runs-beside-kata-on-the-workers.md) | gVisor runs beside Kata on the workers, and each agent workload takes the runtime that fits it | accepted | 2026-10-24 |
| [0080](adr-0080-node-disks-are-encrypted-with-luks2.md) | Node disks are encrypted with LUKS2: TPM-sealed on the control planes, node-derived on the workers until their TPM is on | accepted | 2026-10-24 |
| [0087](adr-0087-each-namespace-reads-only-its-own-openbao-paths.md) | Each namespace reads only its own OpenBao paths | proposed | 2026-10-25 |
| [0071](adr-0071-agent-egress-reaches-only-what-it-needs.md) | Agent egress reaches only what it needs: DNS, the model gateway, the forge and its own control plane | accepted | 2026-10-18 |
| [0077](adr-0077-admins-prove-a-security-key-at-google-and-sessions-end-in-twelve-hours.md) | Admins prove a security key at Google, and the estate re-checks Google every twelve hours | accepted | 2026-10-18 |
| [0090](adr-0090-claude-reaches-unfold-mcp-through-the-tunnel-from-anthropic-addresses-only.md) | Claude reaches Unfold's MCP endpoint through the tunnel, from Anthropic's addresses only | accepted | 2026-11-01 |
| [0092](adr-0092-authentik-sign-in-is-public-through-the-tunnel.md) | Authentik's sign-in is public through the tunnel, its admin interface stays on the LAN | accepted | 2026-11-18 |

### 3. Storage

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0007](adr-0007-storage-engine-gated-on-dedicated-disks.md) | Storage engine stays Longhorn v1; v2/LINSTOR gated on disks | accepted | 2026-10-04 |
| [0008](adr-0008-confine-longhorn-to-workers.md) | Confine Longhorn storage to the worker nodes | accepted | 2026-10-04 |
| [0009](adr-0009-longhorn-hot-cold-tiers.md) | Longhorn hot/cold storage tiers from node annotations | proposed | 2026-07-01 |
| [0010](adr-0010-storageclass-consolidation.md) | Consolidate Longhorn StorageClasses | proposed | 2026-07-02 |
| [0065](adr-0065-forgejo-objects-on-its-own-volume.md) | Forgejo keeps its objects on its own volume; the off-site Garage holds only backups | accepted | 2026-10-04 |
| [0081](adr-0081-backups-land-on-a-capped-garage-are-proven-by-canary-drills-and-lock-elsewhere.md) | Backups land on a capped Garage, are proven by canary drills, and lock elsewhere | accepted | 2026-10-25 |

### 4. GitOps source & delivery

How change reaches the cluster — the forge, the Flux source, and the escape hatches.

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0011](adr-0011-flux-source-forgejo.md) | Make Forgejo the authoritative GitOps source for Flux | accepted | 2026-10-04 |
| [0012](adr-0012-external-bootstrap-fallback-source.md) | External mirror as cold-bootstrap + break-glass source | accepted | 2026-11-17 |
| [0013](adr-0013-forgejo-leading-application-repos.md) | Forgejo-authoritative application repos (de-mirror) | accepted | 2026-10-04 |
| [0014](adr-0014-codeberg-offsite-push-mirror.md) | Codeberg as a second off-site push-mirror | rejected | 2026-10-04 |
| [0069](adr-0069-one-delivery-contract.md) | One delivery contract: forges produce, registries carry, clusters consume | accepted | 2026-10-17 |
| [0082](adr-0082-a-failed-change-is-a-flux-reported-failure-or-a-declared-revert.md) | A failed change is a Flux-reported failure or a declared revert, counted per deployment | accepted | 2026-10-25 |
| [0085](adr-0085-github-push-mirrors-are-tracked-in-the-model-and-reconciled-for-drift-and-releases.md) | GitHub push mirrors are tracked in the model, watched for drift, and get their releases copied | accepted | 2026-11-17 |
| [0091](adr-0091-github-push-mirrors-push-with-a-deploy-key-the-reconciler-registers.md) | GitHub push mirrors push over SSH with a deploy key the reconciler registers | proposed | 2026-11-17 |
| [0094](adr-0094-geldzaken-is-public-behind-authentik-and-a-passkey.md) | Geldzaken's dashboard is public behind Authentik and a passkey, Actual stays on the LAN | proposed | 2026-12-21 |

### 5. Secrets

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0015](adr-0015-secret-rotation-model.md) | Secret rotation model — vault write + Reloader | accepted | 2026-10-04 |
| [0016](adr-0016-openbao-dynamic-postgres-credentials.md) | OpenBao database engine for short-lived Postgres credentials | accepted | 2026-10-04 |
| [0055](adr-0055-one-secrets-model-six-levels.md) | One secrets model: six levels, the vault as the only source, repo-scoped delivery by default | accepted | 2026-10-04 |
| [0061](adr-0061-ci-reads-over-oidc-writes-from-the-cluster.md) | CI never holds a write credential: reads minted per run over OIDC, writes reconciled from the cluster | accepted | 2026-10-04 |

### 6. Registry & artifacts

The Harbor family — adoption, backing services, exposure, SSO — then the caching tier.

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0017](adr-0017-adopt-harbor.md) | Adopt Harbor as the self-hosted OCI registry | accepted | 2026-06-23 |
| [0018](adr-0018-registry-blob-storage-garage-s3.md) | Registry blob storage on Garage S3 | superseded by 0067 | 2026-10-04 |
| [0019](adr-0019-external-cnpg-database.md) | External CNPG Postgres for Harbor | accepted | 2026-10-04 |
| [0020](adr-0020-chart-internal-redis.md) | Use Harbor's chart-bundled Redis | accepted | 2026-06-12 |
| [0021](adr-0021-lan-only-exposure.md) | Expose Harbor LAN-only via envoy-internal | accepted | 2026-06-12 |
| [0022](adr-0022-authentik-oidc-phased.md) | Authenticate Harbor via Authentik OIDC, phased | accepted | 2026-10-04 |
| [0023](adr-0023-harbor-pull-through-proxy-cache.md) | Harbor pull-through proxy cache for third-party images | accepted | 2026-10-04 |
| [0024](adr-0024-registry-mirror-talos-spegel.md) | Harbor mirror at the Talos/containerd layer, with Spegel | accepted | 2026-10-04 |
| [0025](adr-0025-harbor-config-idempotent-job.md) | Harbor proxy config via an idempotent API CronJob | accepted | 2026-10-04 |
| [0067](adr-0067-harbor-blobs-on-in-cluster-garage.md) | Harbor keeps its registry blobs on the in-cluster Garage, on Longhorn | accepted | 2026-10-04 |

### 7. CI & dependency automation

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0026](adr-0026-rootless-ci-image-builds.md) | Rootless CI image builds (drop privileged Docker-in-Docker) | proposed | 2026-10-04 |
| [0027](adr-0027-amd64-default-constrictor-build.md) | amd64-by-default builds via the constrictor fast workflow | accepted | 2026-10-04 |
| [0028](adr-0028-action-clone-wall.md) | Action-clone wall — measure first; no offline mode exists | superseded by 0066 | 2026-10-04 |
| [0029](adr-0029-dual-run-renovate-forgejo.md) | Dual-run Renovate across GitHub and Forgejo | accepted | 2026-10-04 |
| [0030](adr-0030-forgejo-static-bot-pat.md) | Authenticate Renovate to Forgejo with a static bot PAT | accepted | 2026-06-16 |
| [0031](adr-0031-github-as-renovate-data-oracle.md) | Keep GitHub as a read-only data oracle during the cutover | accepted | 2026-10-04 |
| [0066](adr-0066-actions-resolve-from-the-local-forge.md) | Forgejo Actions resolve bare `uses:` refs from the local forge, against mirrored action repos | accepted | 2026-10-04 |
| [0078](adr-0078-one-release-recipe-four-kinds.md) | One release recipe: semantic-release tags-only, four kinds of project, fast-forward promotion | accepted | 2026-10-31 |
| [0088](adr-0088-one-branch-every-merge-releases-and-environments-promote-the-artifact.md) | One branch, every merge releases, and environments promote the artifact | accepted | 2026-10-31 |
| [0089](adr-0089-tooling-repositories-release-in-layers.md) | Tooling repositories release in layers | accepted | 2026-11-02 |

### 8. Policy & admission

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0032](adr-0032-kyverno-enforce-promotion-policy.md) | Gated Kyverno audit→enforce promotion + mandatory tests | accepted | 2026-10-04 |
| [0033](adr-0033-approved-registries-stays-audit.md) | `require-approved-registries` stays Audit | accepted | 2026-10-04 |
| [0064](adr-0064-dependency-track-only-sbom-platform.md) | Dependency-Track is the only SBOM platform; GUAC is removed | accepted | 2026-10-04 |
| [0072](adr-0072-tetragon-watches-agent-pods.md) | Tetragon alone watches agent pods, on the worker pool, inside a reserved memory budget; Falco is removed | accepted | 2026-10-18 |
| [0073](adr-0073-image-admission-signatures-enforced.md) | Image admission refuses unsigned first-party images; the CVE budget follows on evidence | accepted | 2026-10-18 |
| [0074](adr-0074-audit-to-deny-exec-secrets-seccomp-tokens.md) | pods/exec, cluster-wide Secret reads, seccomp opt-outs and default-token opt-ins are denied; Secrets in env vars stay Audit | accepted | 2026-10-18 |

### 9. Observability

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0034](adr-0034-victoriametrics-metrics-backend.md) | VictoriaMetrics replaces kube-prometheus-stack | accepted | 2026-07-02 |
| [0035](adr-0035-grafana-threshold-rule-shape.md) | Standardize + lint the Grafana threshold alert-rule shape | accepted | 2026-07-02 |
| [0036](adr-0036-meta-monitoring-alert-rule-health.md) | Meta-monitoring of Grafana alert-rule health | accepted | 2026-07-01 |
| [0037](adr-0037-reenable-pyroscope-worker-pool.md) | Re-enable Pyroscope, hard-pinned to the worker pool | deprecated | 2026-10-04 |
| [0041](adr-0041-victorialogs-logging-backend.md) | VictoriaLogs replaces Loki as the logging backend | accepted | 2026-10-04 |
| [0042](adr-0042-victoriatraces-tracing-backend.md) | VictoriaTraces replaces Tempo as the tracing backend | accepted | 2026-07-12 |
| [0076](adr-0076-kubernetes-audit-trail-watches-the-agent-plane.md) | The Kubernetes audit trail watches the agent plane: control planes only, more detail where agents run, four more alerts | accepted | 2026-10-18 |

### 10. Docs & developer portal

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0038](adr-0038-codeberg-pages-techdocs.md) | Serve TechDocs from Codeberg Pages (interim + off-site) | superseded by 0052 | 2026-08-09 |
| [0039](adr-0039-backstage-techdocs.md) | TechDocs served by Backstage + Garage S3 (target) | proposed | 2026-07-02 |
| [0052](adr-0052-zensical-docs-site-garage-web.md) | Zensical builds the human docs site, served from Garage web | accepted | 2026-10-04 |

### 11. Applications

Tenant apps the platform hosts — decisions about *what* runs, not how the platform works.

| ADR | Decision | Status | Last updated |
| --- | -------- | ------ | ------------ |
| [0040](adr-0040-vikunja-task-management.md) | Vikunja as the task-management system, complementing Forgejo issues | accepted | 2026-10-04 |
| [0043](adr-0043-vikunja-roadmap-system-of-record.md) | Vikunja board is the roadmap system of record; roadmap.md retired | accepted | 2026-10-04 |
| [0044](adr-0044-metered-inference-plane-litellm.md) | All inference is metered through a self-hosted LiteLLM proxy | accepted | 2026-10-04 |
| [0045](adr-0045-opencode-runtime-server-side-guards.md) | opencode is the agent runtime; safety guards move server-side | superseded by 0047 | 2026-07-17 |
| [0046](adr-0046-harbor-proxy-credential-convergence.md) | Harbor proxy reconcile converges credentials and fails loud on upstream auth | accepted | 2026-10-04 |
| [0047](adr-0047-openhands-agent-runtime.md) | OpenHands is the agent runtime, superseding opencode | superseded by 0051 | 2026-07-29 |
| [0048](adr-0048-dark-factory-execution-layer.md) | Dark-factory agents run on a dedicated Forgejo Actions pool, poll-dispatched, as two role bots | deprecated | 2026-10-04 |
| [0049](adr-0049-dark-factory-failure-states.md) | Dark-factory failure-state management under permanent scarcity | accepted | 2026-10-04 |
| [0050](adr-0050-per-repo-delivery-contract.md) | Per-repo delivery contract, server-enforced via branch protection | accepted | 2026-10-26 |
| [0083](adr-0083-nobody-pushes-to-main-and-core-repositories-need-a-second-person.md) | Nobody pushes to main, and the core repositories need a second person | accepted | 2026-10-26 |
| [0084](adr-0084-a-branch-rule-requires-one-gate-and-forgejo-merges-renovate-on-it.md) | A branch rule requires one gate check, and Forgejo merges Renovate's pull requests on it | accepted | 2026-10-27 |
| [0086](adr-0086-a-repository-states-what-it-is-and-its-protection-follows.md) | A repository states what it is, and its protection follows | accepted | 2026-10-31 |
| [0051](adr-0051-harness-plurality-acp.md) | Agent harnesses are plural behind ACP; OpenHands stays the default | accepted | 2026-10-04 |
| [0053](adr-0053-daemonless-agent-plane.md) | The agent plane is daemonless: dind stays false everywhere, gates run in CI | accepted | 2026-10-04 |

## Renumbering (2026-07-03)

The set was renumbered **once** so it reads bottom-up through the stack. Slugs never changed —
only the number prefix — and mkdocs redirects cover every old URL. Anything written before
2026-07-03 (commit messages, PR threads, external links) uses **old** numbers; translate with
this table. Each ADR also carries a dated `renumbered from` entry in its own Links section.

| Old | New | Old | New | Old | New |
| --- | --- | --- | --- | --- | --- |
| 0001 | 0017 | 0014 | 0011 | 0027 | 0009 |
| 0002 | 0018 | 0015 | 0012 | 0028 | 0002 |
| 0003 | 0019 | 0016 | 0023 | 0029 | 0010 |
| 0004 | 0020 | 0017 | 0024 | 0030 | 0035 |
| 0005 | 0021 | 0018 | 0025 | 0031 | 0036 |
| 0006 | 0022 | 0019 | 0003 | 0032 | 0037 |
| 0007 | 0004 | 0020 | 0014 | 0033 | 0032 |
| 0008 | 0026 | 0021 | 0005 | 0034 | 0033 |
| 0009 | 0015 | 0022 | 0038 | 0035 | 0028 |
| 0010 | 0016 | 0023 | 0039 | 0036 | 0027 |
| 0011 | 0029 | 0024 | 0013 | 0037 | 0007 |
| 0012 | 0030 | 0025 | 0001 | 0038 | 0034 |
| 0013 | 0031 | 0026 | 0008 | 0039 | 0006 |
