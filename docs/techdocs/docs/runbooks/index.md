# Runbooks

Links-only index. Each runbook is its own page; authoring recipes live in skills, incident history under [incidents](../incidents/index.md).

## Flux / GitOps

- [New-machine setup (work against the live cluster from a fresh clone)](new-machine-setup.md)
- [Flux](flux.md)
- [Renovate (operator, dual-forge, Forgejo gotchas)](renovate.md)

## Talos / nodes

- [Talos rolling upgrade](talos-rolling-upgrade.md)
- [Kubernetes upgrade (via Talos)](kubernetes-upgrade-via-talos.md)
- [Add node from maintenance mode](talos-maintenance-mode-add-node.md) — full tutorial: [talos-add-workstation-node](../general/talos-add-workstation-node.md)
- [etcd health (defrag, fsync latency, disk contention)](etcd-health.md)

## Storage (Longhorn)

- [Rebuild wedge — zombie replicas hold the rebuild slot](longhorn-rebuild-wedge.md)
- [Guaranteed-IM-CPU staged convergence](longhorn-im-cpu-converge.md)

## Secrets

- [External Secrets (ESO + OpenBao) — triage, DR, gotchas](external-secrets.md)
- [External Secrets per namespace — grants, moving a namespace, store not ready](external-secrets-per-namespace.md)
- [Rotate a secret in OpenBao (and how it reaches pods)](secret-rotation.md)
- [OpenBao restore (unseal / raft snapshot)](openbao-restore.md)
- [cosign Transit key rotation](cosign-transit-key-rotation.md)
- [Level 0 — the floor: age key, talsecret, cluster-secrets, unseal key](secrets-level-0-floor.md)
- [Level 1 — the vault: seed, name, back up, who may write](secrets-level-1-vault.md)
- [Level 2 — the cluster: generator or ExternalSecret, and Reloader](secrets-level-2-cluster.md)
- [Level 3 — bridges: a repo-scoped Forgejo Actions secret, end to end](secrets-level-3-bridge.md)
- [The ploeg-hq GitHub App: rulesets, settings and Actions secrets from git](github-app-ploeg-hq.md)
- [The unfold-hq GitHub Apps: Unfold moves to its own GitHub organisation](github-app-unfold-hq.md)
- [The wellhead-dev Renovate GitHub App](github-app-wellhead-dev.md)
- [The webgrip GitHub App: archive the dead GitHub mirrors from git](github-app-webgrip.md)
- [The ryangr0 GitHub App: Cloudflare deploy secrets for dusk-vesper](github-app-ryangr0.md)
- [GitHub mirrors: drift, release copies, and what to do when one stops](github-mirrors.md)
- [Level 4 — short-lived: OIDC roles, dynamic credentials, per-run tokens](secrets-level-4-short-lived.md)
- [Level 5 — a person: read the vault, cache by name, never an original](secrets-level-5-person.md)

## Identity & access

- [The access model (joiner, mover, leaver, dated grants, recertification)](access-model.md)
- [The access plane (tofu-controller, the two Terraform objects, plans, drift)](access-plane.md)
- [Google OAuth clients for the access plane (one-time Google Cloud setup)](google-oauth-clients.md)
- [Kubernetes login (OIDC as yourself, the three tiers, break-glass)](kubernetes-login.md)
- [Kubernetes audit trail (what the API server records, where it lands, the agent-plane alerts)](kubernetes-audit-trail.md)

## Databases (CNPG)

- [CloudNativePG & backups (ObjectStore, force-prune WAL, restore/DR drill)](cnpg-backups.md)
- [Backup restore drills (CNPG, Longhorn, OpenBao, etcd, escrow): results, on-demand runs, mutation tests](backup-restore-drills.md)
- [Dynamic Postgres credentials (OpenBao database engine)](dynamic-db-credentials.md)

## Observability

- [VictoriaMetrics (metrics backend + namespace triage)](victoriametrics.md)
- [Off-site Garage (garage-fsn1): capacity, emergency relief, bucket deletion, LMDB compaction, lost blocks](garage-offsite.md)
- [Hetzner Cloud costs (Unfold project): exporter, billing model, budget alerts, read-only token](hetzner-cloud-costs.md)
- [Synthetic probes (blackbox, incl. Garage S3)](synthetic-probes-blackbox.md)
- [k6 canaries](k6-canaries.md)

## Apps

- [Apps baseline triage](apps-baseline.md)
- [Harbor (container registry)](harbor.md)
- [Geldzaken (personal budget dashboard)](geldzaken.md)
- [Authentik OIDC login failures](authentik-oidc-login.md)
- [agent-sandbox and Ploeg's sandbox executor](agent-sandbox.md)
- [gVisor next to Kata on the workers](gvisor-runtime.md)
- [Talos disk encryption, one node at a time](talos-disk-encryption.md)
- [Runtime detection (Tetragon on agent pods)](runtime-detection.md)

## Network / DNS / certs

- [Cilium](cilium.md)
- [Envoy Gateway](envoy-gateway.md)
- [Split-horizon DNS (CoreDNS + k8s-gateway)](dns-split-dns.md)
- [cert-manager](cert-manager.md)

## CI

- [Forgejo Actions runner (KEDA ScaledJob, warm pool)](forgejo-runner.md)
- [Forgejo branch protection rollout (ADR-0050 delivery contract)](forgejo-branch-protection-rollout.md)
- [Signed commits on the GitOps repositories](signed-commits.md)
- [Forgejo upgrades (tag + digest pin, LTS line, backup, fix-forward)](forgejo-upgrade.md)

## Incidents / postmortems

- [2026-06-09 — Longhorn OOM cascade + dependency-track-db outage](../incidents/2026-06-09-longhorn-oom-cascade.md)
- [2026-06-18 — Longhorn rolling-IM detonation + guac-db faulted](../incidents/2026-06-18-longhorn-im-cpu-rolling-detonation.md)
- [2026-06-19 — Node-taxonomy migration storage churn / rebuild wedge](../incidents/2026-06-19-node-taxonomy-migration-storage-churn.md)
- [Test Ploeg and Unfold together](ploeg-unfold-test.md)
- [Know whether an Unfold rollout went well](unfold-rollout.md)
- [Omnigraph (agent memory, second brain, company meetings)](omnigraph.md)
- [Open WebUI (chat over LiteLLM with the Omnigraph tools)](open-webui.md)
