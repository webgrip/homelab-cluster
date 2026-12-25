# Forgejo Actions Runner (KEDA)

The in-cluster CI runner: a KEDA **ScaledJob** that turns "jobs pending in Forgejo" into
ephemeral `forgejo-runner one-job` pods, each with a privileged Docker-in-Docker sidecar for
image builds. This is **Topology A, host-mode** from [ADR-0026](../adr/adr-0026-rootless-ci-image-builds.md)
— proven on a real job 2026-06-18.

- **Manifests:** `kubernetes/apps/forgejo/forgejo-runner/`
- **Scaler:** KEDA `ScaledJob/forgejo-runner` (namespace `forgejo`), trigger type `forgejo-runner`
  against `forgejo-http.forgejo.svc.cluster.local:3000`, `global: "true"`, `labels: docker`
- **Nodes:** `nodeSelector node.webgrip.io/pool: worker` (the `dedicated=fringe` taint was retired
  2026-06-19; the toleration stays, dormant). Since 2026-12-25 no runner lands on
  `fringe-workstation`; see [CI stays off fringe-workstation](#ci-stays-off-fringe-workstation).
- **Label:** advertises exactly one honest label — `docker` (host-mode). Workflows `runs-on: docker`.

## How it scales

```
pollingInterval: 15        # scaler asks Forgejo "how many `docker` jobs are pending?" every 15s
minReplicaCount: 1         # WARM POOL: always keep N runners blocked on `one-job --wait`
maxReplicaCount: 4         # burst ceiling
# NO activeDeadlineSeconds: the warm pool intentionally blocks on `one-job --wait`; a k8s deadline
# would kill idle waiters as DeadlineExceeded (false KubeJobFailed churn). Job runtime is capped by
# Forgejo's per-job timeout (config.yaml `timeout: 1h`). failedJobsHistoryLimit: 0 (don't retain).
```

- **Warm pool.** `minReplicaCount: N` keeps N runner Jobs running permanently. Each runs
  `forgejo-runner one-job **--wait**`, which *blocks until Forgejo assigns a task* — so a warm
  pod sits ready and grabs the next job with no cold-start. Without `--wait`, a warm pod (started
  with no pending job) would exit immediately and KEDA would hot-loop respawning it. `--wait` is a
  no-op for burst pods (their task is already pending).
- **Burst.** When pending jobs exceed the warm pool, KEDA creates more Jobs up to
  `maxReplicaCount`. As each warm runner takes a job and exits, KEDA backfills to maintain the floor.
- **Capacity bound.** Memory requests decide how many runners fit on fringe-workstation and
  worker-2; CPU requests decide it on worker-1. Since 2026-11-01 a `docker` runner requests
  **250m / 1Gi** (limit 6Gi), the shared `forgejo-dind` daemon requests **1Gi** (limit 6Gi) once
  per node, `docker-large` requests 3Gi and `unfold-infra` 512Mi. The measurements and the
  reasoning are in [Right-sizing the runner reservations](#right-sizing-the-runner-reservations).
- **Do not size from `kube_node_status_allocatable` summed per node.** kube-state-metrics and
  opencost both export it, so the sum is twice the node. Read `kubectl describe node`
  (Allocated resources). Worker pool on 2026-10-24: fringe-workstation and worker-2 8c / ~15Gi,
  worker-1 4c / ~23Gi; fringe at 98% and worker-2 at 87% memory requested.
- **A 1-core CPU request does not fit.** Tried 2026-10-24 (d415ed68, reverted in a396dc8e):
  2 runners scheduled, 8 sat `Pending`. A busy runner uses ~0.8 core, but the pool has no CPU
  requests left to promise it.
- **Placement.** Runners never run on fringe-workstation and prefer worker-2 (`node.webgrip.io/cpu=high`):
  worker-1 has 4 cores and runs at ~99% CPU when it carries most runners.
- **Priority.** Runner pods run at the `ci-batch` PriorityClass (-100, `preemptionPolicy: Never`).
  Ploeg runs and every default-priority pod schedule first and may preempt a runner when the pool
  is full; under node memory pressure the kubelet evicts runners before them. CI never preempts.
- **2026-08-11 node-level kill.** At 512Mi requests every runner bin-packed onto worker-1, the node
  took a memory-pressure taint and the kernel killed syft, then grype, in a sign job despite the
  6Gi limit. Keep the request honest enough that scan jobs spread across nodes.

## Right-sizing the runner reservations

Measured 2026-11-01 over 14 days (VictoriaMetrics, cAdvisor and kube-state-metrics, 1-5 minute
samples). A sampled peak misses spikes shorter than the scrape interval: the fringe dind daemon was
OOM-killed at its 6Gi limit on 2026-10-26 while its highest sample was 3.96Gi.

### Where a job's memory lands

A runner pod is only half of a job. Steps run in the runner container (host mode), but every
`container:` job, `docker build` and `docker run` runs under the per-node `forgejo-dind` daemon,
whose cgroup holds those containers (see the cgroup containment in `dind-daemonset.yaml`). A
runner pod's own working set therefore understates many jobs, and the daemon, which used to
request 128Mi, carried the rest unreserved. The honest unit is per node: the runners' working
sets plus the daemon's.

### Per pool, per container

Per-pod peak working set, then the percentile across pods:

| Pool | Pods | Memory p50 | p95 | p99 | max | CPU (5m peak) p50 / p95 / max | Request before → after |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `docker` (default) | 7,841 | 73Mi | 1.17Gi | 1.52Gi | 3.04Gi | 0.11 / 0.76 / 3.28 cores (7d) | 1536Mi → **1Gi** |
| `docker-large` | 40 | 807Mi | 2.78Gi | 2.84Gi | 2.85Gi | – / 0.94 / 1.12 cores | 3Gi (unchanged) |
| `unfold-infra` | 109 | 61Mi | 247Mi | 344Mi | 359Mi | – / 0.40 / 0.54 cores | 1536Mi → **512Mi** |

`unfold-infra` jobs (`infra.yml`, `etcd-backup-check.yml`, `rebuild-drill.yml` in unfold-cluster)
use no Docker, so the runner container is their whole footprint; 30 days give the same maximum.
No runner container was OOM-killed in the 14 days.

The `forgejo-dind` daemon, time percentiles per node:

| Node | Working set p50 | p95 | p99 | max | RSS p50 / p95 / max | CPU p95 / max |
| --- | --- | --- | --- | --- | --- | --- |
| fringe-workstation | 357Mi | 1.61Gi | 2.25Gi | 3.96Gi (OOM-killed 2026-10-26) | 140Mi / 683Mi / 2.53Gi | 1.02 / 4.88 cores |
| worker-1 | 462Mi | 1.65Gi | 2.25Gi | 4.23Gi | 129Mi / 529Mi / 2.18Gi | 0.66 / 2.23 cores |
| worker-2 | 117Mi | 603Mi | 1.26Gi | 2.13Gi | 98Mi / 108Mi / 1.60Gi | 0.35 / 4.11 cores |

### Per node, runners and daemon together

Runner pods per node (5-minute samples with at least one runner): fringe-workstation p50 2,
p95 3, max 6; worker-1 p50 1, p95 3, max 6; worker-2 p50 1, p95 2, max 2.

CI memory (runner working sets plus the daemon) by how many runners were on the node:

| Node | 1 runner p95 / max | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- |
| fringe-workstation | 1.56 / 3.00Gi | 2.57 / 4.02Gi | 3.07 / 4.89Gi | 2.00 / 3.55Gi | 2.42Gi (3 samples) |
| worker-1 | 2.04 / 2.95Gi | 2.40 / 3.17Gi | 2.90 / 3.65Gi | 3.88 / 4.05Gi | 4.47 / 4.75Gi |
| worker-2 | 1.48 / 2.32Gi | 1.39 / 1.74Gi | – | – | – |

A node needs about 1.5-2Gi for the daemon and its first runner, then 0.6-0.75Gi per extra runner
at p95. Share of samples where CI used more than CI reserved:

| Reservation | fringe-workstation | worker-1 | worker-2 |
| --- | --- | --- | --- |
| before: 1.5Gi per runner + 128Mi daemon | 1.9% (worst +1.37Gi) | 9.4% (worst +1.32Gi) | 3.5% (worst +0.69Gi) |
| after: 1Gi per runner + 1Gi daemon | 1.5% (worst +1.02Gi) | 3.4% (worst +0.95Gi) | 0.5% (worst +0.32Gi) |

The new split reserves less from two runners on a node upwards (six runners: 7Gi instead of
9.1Gi) and still overruns less often on every node, because it puts the reservation where the
memory is. Each extra runner now costs 1Gi of node room instead of 1.5Gi.

### What this does not fix

- **worker-1 is bound by CPU, not memory.** It has 7Gi of memory unrequested but 3.73 of 3.95
  cores requested, and it is really busy (74% CPU at p50, 99.8% at p95), so the 250m runner CPU
  request stays. A busy runner peaks at 0.76 cores at p95, so the request is already low.
- **worker-2 is full of other workloads.** On 2026-11-01 its non-CI pods requested 13.9Gi of
  15.1Gi, so no runner fits there at any of these sizes.
- **Renovate executors are under-requested.** They request 512Mi and peaked at 1.33Gi p95 and
  2.33Gi max over 7,458 pods; that unreserved memory competes with runners on the same nodes.
- **The daemon's CPU request stays at 50m.** It bursts to several cores, but worker-1 has no CPU
  requests left, and a daemon that cannot schedule leaves that node's runners without Docker
  (2026-07-24).

### Queries

```promql
# per-pod peak working set, percentile across pods (default pool; large/infra: pod=~"forgejo-runner-(large|infra)-.*")
quantile(0.95, max by (pod) (max_over_time(container_memory_working_set_bytes{namespace="forgejo",container="runner",pod=~"forgejo-runner-[a-z0-9]+-[a-z0-9]+"}[14d])))
# per-pod peak CPU (7d: 14d exceeds the query memory budget)
quantile(0.95, max by (pod) (max_over_time(rate(container_cpu_usage_seconds_total{namespace="forgejo",container="runner",pod=~"forgejo-runner-[a-z0-9]+-[a-z0-9]+"}[5m])[7d:5m])))
# daemon working set / RSS / CPU per node over time
quantile_over_time(0.95, (max by (node) (container_memory_working_set_bytes{namespace="forgejo",container="dind"}))[14d:1m])
quantile_over_time(0.95, (max by (node) (container_memory_rss{namespace="forgejo",container="dind"}))[14d:1m])
quantile_over_time(0.95, (max by (node) (rate(container_cpu_usage_seconds_total{namespace="forgejo",container="dind"}[5m])))[14d:5m])
# per-node joint view: range queries at step 300s over 14d, joined offline per timestamp
count by (node) (container_memory_working_set_bytes{namespace="forgejo",container="runner",pod=~"forgejo-runner-.*"})
sum by (node) (max by (node, pod) (container_memory_working_set_bytes{namespace="forgejo",container="runner",pod=~"forgejo-runner-.*"}))
max by (node) (container_memory_working_set_bytes{namespace="forgejo",container="dind"})
# OOM kills (kube-state-metrics relabels the target labels to exported_*)
count by (exported_container, reason) (max_over_time(kube_pod_container_status_last_terminated_reason{exported_namespace="forgejo",reason!="Completed"}[14d]))
count by (exported_container, reason) (max_over_time(kube_pod_container_status_terminated_reason{exported_namespace="forgejo",exported_pod=~"forgejo-runner.*",reason!="Completed"}[14d]) > 0)
# requests on a node right now (running and pending pods)
sum by (node, resource) (kube_pod_container_resource_requests{job="kube-state-metrics",resource=~"cpu|memory"} * on (uid) group_left() max by (uid) (kube_pod_status_phase{job="kube-state-metrics",phase=~"Running|Pending"}))
# runner pod wait: scheduled minus created, per pod
max by (exported_pod) (max_over_time(kube_pod_status_scheduled_time{exported_namespace="forgejo",exported_pod=~"forgejo-runner-[a-z0-9]+-[a-z0-9]+"}[14d])) - max by (exported_pod) (max_over_time(kube_pod_created{exported_namespace="forgejo",exported_pod=~"forgejo-runner-[a-z0-9]+-[a-z0-9]+"}[14d]))
```

kube-state-metrics series carry `exported_namespace`, `exported_pod` and `exported_container`;
`namespace="forgejo"` on a `kube_*` metric matches nothing. `container_oom_events_total` showed 0
for every forgejo container while kube-state-metrics recorded the dind OOM kill, because the
counter restarts with the container.

Runner pods waited for a node (created to scheduled) 29s at p50, 4.9 min at p90 and 27.6 min
at p99 over 13,845 pods; 1,338 waited more than 5 minutes.


**2026-11-01 correction: the Docker daemon reserves 128Mi again.** The 1Gi reservation from #1023 did not fit on worker-2. The DaemonSet replaced worker-2's daemon, and the new pod stayed `Pending` with `0/6 nodes are available: 1 Insufficient memory`, which left that node's runners without Docker. worker-2's reservations are almost all non-CI services (Harbor, Forgejo, OpenBao, databases), and nothing there has a lower priority to preempt. A DaemonSet reservation has to fit on the fullest node it runs on. Until worker-2 has room, the daemon reserves 128Mi and the runner request (1Gi) carries the daemon's share, as it did before. Raise it only after `kubectl describe node worker-2` shows at least 1Gi of memory request headroom.

## The runner identity (registration)

The `one-job` command consumes a **static, reused** runner identity — `--uuid` + `--token-url`
read from Secret `forgejo-runner-secret` (keys `uuid`, `token`). All pods share that one
registration (the KEDA Forgejo pattern; it is registered **non-ephemeral** so Forgejo doesn't
delete it after one job).

That identity is **minted, not hand-seeded**, by `forgejo-runner-provisioner` (a Tier-1 idempotent
Job, [ADR-0003](../adr/adr-0003-bootstrap-task-pattern.md), mirroring `forgejo-ci-provisioner`):

- It registers **one persistent global runner** via `POST /api/v1/admin/actions/runners`
  (`{name: keda-global-docker, ephemeral: false}`) using the admin Secret, and writes the
  server-issued `uuid` + `token` into `forgejo-runner-secret`.
- **Idempotent:** no-ops when the stored `uuid` is already a well-formed 36-char UUID; otherwise it
  drops any same-named stale runner and re-registers.
- The Job **owns** the Secret (there is no ESO ExternalSecret for it). `forgejo-runner-secret` was
  previously seeded from the retired SOPS secret, whose `uuid` was a malformed 16-hex string — that
  is what the provisioner replaced.
- `force: true` on the app's Flux Kustomization recreates the immutable Job on spec change so it
  re-runs.

> The **scaler** token (`forgejo-runner-scaler-token`, the API token KEDA uses to *read* pending
> jobs) is separate and stays OpenBao-backed via ESO. Only the *registration* secret is
> provisioner-owned.

## The two privileged gates

The `dind` sidecar is `privileged: true`. `forgejo` is an application namespace, so **two
independent admission layers** must be opened — opening one without the other still blocks the
runner (each only surfaces once the prior is cleared):

1. **Kyverno** `pod-security-baseline-privileged` denies the **Job**.
   Fix: PolicyException `exception-forgejo-runner-privileged-cel` (in `security` ns),
   a CEL-dialect waiver referencing the `pod-security-baseline-privileged` and
   `pod-security-baseline-host-path` ValidatingPolicies for the runner Job
   (2026-08-09: the single `pod-security-baseline-enforce` ClusterPolicy was split
   into four ValidatingPolicies, one per rule, because a CEL PolicyException waives
   whole policies and the six live waivers cover four different rule subsets. There
   are no `autogen-*` rule names any more — CEL policies match controller kinds
   explicitly instead of relying on Kyverno's autogen)
   (`scaledjob.keda.sh/name=forgejo-runner`) and Pod (`app.kubernetes.io/name=forgejo-runner`).
2. **Built-in Pod Security Admission** denies the **Pod** (`violates PodSecurity baseline:latest`).
   PSA is namespace-scoped (no per-pod exemption), and `namespace-tenancy-audit`'s `+()` mutate
   defaults app namespaces to `enforce: baseline`. Fix: pin
   `pod-security.kubernetes.io/enforce: privileged` on the `forgejo` namespace (mirrors the
   `security` ns). Kyverno's baseline policy + the runner-only exception remain the real gate for
   every other pod in the namespace.

## Troubleshooting

Every one of these passed `kubeconform`/`flux-local` and only failed at runtime.

| Symptom | Cause | Fix |
|---|---|---|
| Scaler `Active`, `triggersActivity.isActive: true`, but **no runner pod**; KEDA log: `admission webhook "validate.kyverno.svc-fail" denied ... autogen-privileged-containers` | Kyverno blocks the privileged **Job** at admission | Ensure `exception-forgejo-runner` PolicyException exists (gate 1 above) |
| Job exists but pods never appear; `kubectl get events -n forgejo` shows `FailedCreate ... violates PodSecurity "baseline:latest": privileged` | Built-in **PSA** blocks the **Pod** | Set `pod-security.kubernetes.io/enforce: privileged` on the `forgejo` namespace (gate 2 above) |
| Runner pod reaches `Error`; `kubectl logs <pod> -c runner` → `invalid configuration: malformed uuid "<16hex>": invalid UUID length: 16` | `forgejo-runner-secret.uuid` is not a real runner UUID | Run/inspect `forgejo-runner-provisioner`; the stored `uuid` must be 36 chars. (`kubectl -n forgejo get secret forgejo-runner-secret -o jsonpath='{.data.uuid}' \| base64 -d` and check length) |
| Job log: `FATAL: no node on PATH` (or `Cannot find: node in PATH` on an older spec) | host-mode steps run in the toolchain container and need `node` on `PATH` | The image installs it via nodesource at `/usr/bin/node` (v24.19.0, measured by `runner-node-canary` run 1712). The runner `args` used to prepend `/home/runner/externals/node20/bin`, which shadowed it with v20.19.5 and pulled npm/npx from the node20 tree too; removed 2026-09-18 in favour of an explicit assertion. `externals/` is the runner's own tree for JS actions, not a PATH substitute |
| Warm pod stuck `Pending`; event: `FailedScheduling ... Insufficient memory` | the single `fringe` node can't fit another runner | lower `minReplicaCount`, free/add `fringe` memory, or trim the dind/runner memory requests (the last over-commits — watch for OOM) |
| KEDA `keda-operator` restart count climbing | RAM-pressure OOM on tight nodes (a recurring cluster theme) | check `kubectl -n keda get pods`; correlate with node memory |
| A push's job never starts; runner pods **are** spawning and completing | the queue is **instance-wide** and those runners are serving *other* repos — each pod is a single-task poller that fetches one task and exits, so pods churning is no evidence *your* job is progressing | confirm which repo each live runner took: `kubectl logs -n forgejo <runner-pod> -c runner --tail=25` → `task <N> repo is webgrip/<repo>`. Then wait it out — see the latency note below |

> **Queue latency: don't call a stall early.** Observed gaps between a workflow's first job
> finishing and its dependent job *starting*, same repo, same day (2026-07-18): **5 min, ~17 min,
> and 26 min**. The run sits at `status: waiting` throughout — visible via
> `GET /api/v1/repos/<o>/<r>/actions/runs`, **not** via `…/actions/tasks`, which lists only
> runner-assigned tasks (a queued job is simply absent there). Three samples is not a baseline
> either; treat ~30 min as the point to start investigating rather than a hard ceiling.

Two **workflow-side** failures that look like runner bugs but live in the repo's `.forgejo/`:

| Symptom | Cause | Fix |
|---|---|---|
| `failed to read action 'X', no files found after reading paths: action.yml, action.yaml, Dockerfile` | a job uses a local `uses: ./...` action **without checking out the repo first** (the workspace is empty until `actions/checkout`) | add an `actions/checkout@v5` step before the local-action step (each ephemeral job runs in a fresh pod, so every job that uses a local action must check out) |
| semantic-release: `remote: mirror repository is read-only` (HTTP 403) on `git push` | the Forgejo repo is a **read-only pull-mirror**; semantic-release must push a tag | make the repo authoritative — see [ADR-0013](../adr/adr-0013-forgejo-leading-application-repos.md) |

## CI stays off fringe-workstation

`fringe-workstation` runs the only Postgres instance of Forgejo, next to those of Grafana, FreshRSS
and Dependency-Track. CI wrote its images and workspaces to the node's system disk (`sda`, a SATA
SSD). On 2026-12-25 that disk was 71-93% busy from 07:55 to 08:55 UTC, at a load of 22-36 on 8 cores.
The Forgejo database missed its liveness probe at 08:48:34 and Forgejo answered requests with a 500
until 08:53. The same probe failed at 06:43. That the load caused it is inferred from these numbers.

All three runner pools therefore exclude the node with a required node affinity in
`app/base/scaledjob.yaml`, and `maxReplicaCount` went from 8 to 4. The Docker daemon's disk cap does
not cover what a runner pod or `forgejo-buildkitd` writes itself.

What is left for runners, measured on 2026-12-25 around 09:00 UTC without the runners' own requests:

| Node | CPU unrequested | Memory unrequested | `docker` runners that fit (250m / 1Gi) |
| --- | --- | --- | --- |
| worker-1 | 626m | 7.71Gi | 2 |
| worker-2 | 2361m | 0.04Gi | 0 |

CI keeps running at about two jobs at a time, all on worker-1. A `docker-large` job takes one of those
two places. More runners stay `Pending` until worker-2 has memory to give. To undo this, revert the
commit; running jobs finish on the old spec because the rollout is gradual.

## The shared Docker daemon's disk cap

CI containers run under the per-node `forgejo-dind` daemon, inside its own cgroup. That cgroup
already has a 6 CPU and 6 GiB memory limit. Since 2026-10-17 it also has a disk limit: on start
the daemon writes `io.max` for the whole disk behind `/var/lib/forgejo-dind`, 64 MiB/s reads and
8 MiB/s writes, set by `DIND_DISK_READ_BPS` and `DIND_DISK_WRITE_BPS` in
`kubernetes/apps/forgejo/forgejo-runner/app/dind-daemonset.yaml`.

Why: on 2026-10-17 a burst of merges ran several CI jobs on `fringe-workstation` at once. The
daemon wrote about 22 MB/s to `sda`, a 256 GB SATA SSD that also holds Forgejo and its Postgres.
The node spent 40-50% of its time stalled on IO from 16:30 UTC and was NotReady for about 15
minutes from 16:45. Forgejo stopped answering, runners could not upload their logs, and Unfold
run 1769 failed with a log that stops where its checks start. After the node returned, the
daemon reached its memory limit, re-read evicted page cache at up to 350 MB/s, and Postgres
failed its liveness probe once.

With the cap, a CI burst queues on the disk instead of stalling the node. The cost is slower
cold image pulls: a 4 GB image takes about 8 minutes to extract instead of 1-2.

| Symptom | Cause | Fix |
|---|---|---|
| `ForgejoCINodeDiskStalled` fires | the node spends over 30% of its time stalled on disk | `kubectl -n forgejo logs <forgejo-dind-pod> -c dind \| grep "CI disk IO"`; without a `capped:` line, the cap was not applied |
| dind log: `WARN: disk IO cap failed; CI disk IO runs UNCAPPED` | the `io` controller or the disk's `/sys/dev/block` entry is missing in the daemon's cgroup | CI still runs; check `cgroup.controllers` and `/proc/self/mountinfo` for `/var/lib/docker` in the dind container |
| Jobs fail at "Set up job" within a second: `all predefined address pools have been fully subnetted` | every job gets its own Docker network, and a killed job can leave its network behind. Docker's default pools hold 31 | the prune sidecar removes unused networks older than 3 hours every 15 minutes, and the daemon has room for 4096. If it returns, count them in the dind pod with `docker -H tcp://localhost:2375 network ls`. Rerun the failed job afterwards |
| Jobs slow at "Set up job" after a release of a CI image | the write cap slows the first extraction of a new image on each node | expected once per node per image; raise `DIND_DISK_WRITE_BPS` only with node IO stall data |

The lasting fix is to keep CI's image store on a different disk from Forgejo and Postgres.

## Operations

```sh
# Status
kubectl -n forgejo get scaledjob forgejo-runner -o jsonpath='{.status.triggersActivity}{"\n"}'
kubectl -n forgejo get pods -l app.kubernetes.io/name=forgejo-runner
kubectl -n keda logs deploy/keda-operator --tail=40 | grep -E 'Scaling Jobs|Created jobs|Failed to create'

# Change the warm-pool size: edit minReplicaCount in
#   kubernetes/apps/forgejo/forgejo-runner/app/base/scaledjob.yaml  (validate + commit; Flux reconciles)

# Force a re-registration (e.g. the runner was deleted in Forgejo): clear the stored uuid so the
# provisioner re-mints on its next run, then nudge the app. GitOps-friendly — no imperative apply:
#   - delete the runner under Forgejo → Site Admin → Actions → Runners
#   - then bump the provisioner Job spec (it has force:true) so Flux recreates + re-runs it
```

> Imperative `kubectl delete job` on a KEDA-generated runner is blocked by the cluster's
> GitOps-only guardrails (and unnecessary — KEDA backfills). Drive everything through manifests.

The privileged DinD is deliberate but interim ([ADR-0026](../adr/adr-0026-rootless-ci-image-builds.md) Topology C is the endgame — see roadmap).
