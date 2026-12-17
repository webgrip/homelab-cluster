---
status: proposed
date: 2026-12-17
---

# Workers reserve memory for the system and evict pods before they wedge

Technical Story: `fringe-workstation` went NotReady on 2026-12-13 at 23:29 and again on
2026-12-16 at 18:19 UTC. It still answered ping and Talos apid, but `talosctl memory` showed
81 MiB available of 15700 MiB, and kubelet, containerd, cri, apid and machined all failed their
health checks with timeouts. Extends [ADR-0062](adr-0062-talos-configs-from-plain-talosctl.md):
the change is one worker patch in `talos/nodes.yaml`.

## Context and Problem Statement

The kubelet on every worker ran with Talos's defaults, read live from
`/api/v1/nodes/<node>/proxy/configz` on 2026-12-17: `systemReserved.memory: 384Mi`, no
`kubeReserved`, `evictionHard` `memory.available: 100Mi`, no soft eviction, and
`enforceNodeAllocatable: [pods]`. Allocatable was therefore capacity minus 484 MiB, and the
`kubepods` cgroup could grow to capacity minus 384 MiB.

What runs outside `kubepods` needs far more than that. `talosctl cgroups --preset memory` on
2026-12-17:

| cgroup | worker-1 now / peak | worker-2 now / peak |
| --- | --- | --- |
| `init` | 147 MiB / 180 MiB | 168 MiB / 187 MiB |
| `system` (apid, udevd, dashboard, extensions, runtime) | 130 MiB / 149 MiB | 99 MiB / 136 MiB |
| `podruntime/kubelet` | 495 MiB / 700 MiB | 702 MiB / 771 MiB |
| `podruntime/runtime` (containerd, CRI) | 1.6 GiB / 3.4 GiB | 1.1 GiB / 4.1 GiB |
| `kata_overhead` | 0.2 MiB / 1.5 GiB | 14 MiB / 612 MiB |
| `docker/buildx` | 0 / 4.6 GiB | 0 / 2.5 GiB |

The steady state outside `kubepods` is about 2.2–2.4 GiB, six times the 384 MiB the kubelet held
back. Memory limits on the workers add up to 222–334 % of allocatable, so pods are allowed to
grow into memory the system is using. The kubelet evicts only once less than 100 MiB is left,
and a fast-growing pod crosses that between two of the eviction manager's ten-second checks. When that happens, Talos's
own services starve before anything is evicted, the kubelet stops reporting, and the node is
NotReady with nobody left on it to recover.

## Decision Drivers

* A worker under memory pressure loses pods, not its kubelet, containerd or apid.
* Sized from what the system cgroups use on these nodes, not from a cloud provider's formula.
* No new moving part: plain kubelet configuration through the existing patch inventory.
* Allocatable has to keep telling the scheduler the truth, even when that shows a node is full.

## Considered Options

* **Reserve memory for the system and kubelet on workers, and evict earlier (soft and hard)**
* Raise only `evictionHard`
* Lower memory limits until no worker is overcommitted
* Apply the same reserve to the control planes too

## Decision Outcome

Chosen option: **reserve memory on workers and evict earlier**, because it is the only option
that stops the `kubepods` cgroup from growing into the memory the Talos services need, and it
does so with kubelet settings Talos already supports.

`talos/patches/worker/kubelet-memory-reserve.yaml`, listed under `patches.worker` in
`talos/nodes.yaml`, sets on `fringe-workstation`, `worker-1` and `worker-2`:

| Setting | Value | Why this number |
| --- | --- | --- |
| `systemReserved.memory` | `1Gi` | `init` and `system` peak at about 340 MiB together; the rest covers kernel memory outside any cgroup and part of the `kata_overhead` and `docker` cgroups, which also sit outside `kubepods` |
| `kubeReserved.memory` | `1536Mi` | the kubelet steadily uses 0.5–0.7 GiB and containerd 1.1–1.6 GiB; their peaks up to 4.1 GiB are mostly page cache from image pulls, which the kernel can reclaim |
| `evictionHard.memory.available` | `512Mi` | five times the old 100 MiB: enough for the kubelet to evict a pod while there is still memory to run the eviction |
| `evictionSoft.memory.available` | `1Gi`, grace `1m30s` | the kubelet starts evicting gracefully before the hard line, with `evictionMaxPodGracePeriod: 60` so a pod gets a minute to stop |

`systemReserved` also repeats Talos's `cpu: 50m`, `pid: "100"` and `ephemeral-storage: 256Mi`.
Talos fills in its defaults only when `systemReserved` is empty
(`NewKubeletConfiguration` in `internal/app/machined/pkg/controllers/k8s/kubelet_spec.go`,
v1.13.10), so a map that names memory alone would drop the other three. `evictionHard` lists all
five signals with the kubelet's default values for the four non-memory ones, because the kubelet
does not fill in signals that a partial `evictionHard` leaves out.

Allocatable becomes capacity minus 3072 MiB (was 484 MiB), and the `kubepods` cgroup is capped at
capacity minus 2560 MiB:

| Node | Capacity | Allocatable before → after | Memory requests (2026-12-17) | Requests / allocatable |
| --- | --- | --- | --- | --- |
| `fringe-workstation` | 15700 MiB | 15216 → 12628 MiB | 7154 MiB | 47 % → 57 % |
| `worker-1` | 23901 MiB | 23417 → 20829 MiB | 17178 MiB | 73 % → 82 % |
| `worker-2` | 15931 MiB | 15447 → 12859 MiB | 15268 MiB | 99 % → **119 %** |

`worker-2`'s current requests do not fit its new allocatable: about 2.4 GiB of them have to move
or shrink before the patch is applied there. The worker pool as a whole still fits (39.6 GiB of
requests for 46.3 GiB allocatable), and `fringe-workstation` has about 5.4 GiB free after the
change.

### Consequences

* Good, because a pod that grows past its share is OOM-killed inside `kubepods`, or evicted
  first, instead of starving the kubelet, containerd and apid.
* Good, because allocatable now shows the scheduler how much memory pods can really use, so a full
  node shows up as a scheduling failure and not later as a NotReady node.
* Bad, because every worker loses 2588 MiB of allocatable, and `worker-2` cannot keep what it
  runs today. Applying the patch there before its requests are reduced leaves new pods
  `Pending`, and a kubelet restart can reject running pods that no longer fit (`OutOfmemory`).
* Bad, because the `docker/buildx` and `kata_overhead` cgroups live outside `kubepods` and are
  not capped by this. A 4.6 GiB build there can still use more than the reserve. Moving them into
  the pod's cgroup is a separate change.
* Neutral, because the control planes keep Talos's defaults (512 MiB system reserve). Their
  limits are 66–78 % of allocatable, they are not overcommitted, and they have 12 GiB, not 16.

### Confirmation

* `kubectl get --raw /api/v1/nodes/<worker>/proxy/configz | jq '.kubeletconfig | {systemReserved, kubeReserved, evictionHard, evictionSoft}'`
  shows the values above on every worker.
* `kubectl describe node <worker>` shows allocatable memory equal to capacity minus 3072 MiB.
* `talosctl -n <worker> cgroups --preset memory` shows `kubepods` `MemMax` equal to capacity
  minus 2560 MiB.
* Under memory pressure the node reports `MemoryPressure=True` and evicts pods (events with
  reason `Evicted`) while `Ready` stays `True`.

## Pros and Cons of the Options

### Reserve memory for the system and kubelet on workers, and evict earlier

* Good, because it is the one setting that caps the `kubepods` cgroup below what the system needs.
* Bad, because it costs allocatable, and `worker-2` has to give up about 2.4 GiB of requests.

### Raise only evictionHard

* Good, because allocatable shrinks by the threshold alone.
* Bad, because the kubelet only polls every ten seconds and the `kubepods` cgroup stays capped at
  capacity minus 384 MiB, so a fast-growing pod can still take the system's memory between polls.

### Lower memory limits until no worker is overcommitted

* Good, because no pod could take more than the node has.
* Bad, because it means touching most workloads, takes away burst room that most of them use
  only briefly, and does not protect the system from cgroups outside `kubepods`.

### Apply the same reserve to the control planes too

* Good, because one patch for all nodes.
* Bad, because the control planes have 12 GiB, run etcd outside `kubepods`, and are not
  overcommitted; they would lose 2.5 GiB of the infra capacity
  [ADR-0002](adr-0002-application-workload-placement.md) puts on them on purpose. Revisit if a
  control plane ever reports `MemoryPressure`.

## More Information

* 2026-12-17: proposed. Measurements from `kubectl describe nodes`, kubelet `configz` and
  `talosctl cgroups --preset memory`. Accepted once the patch is applied to every worker and the
  confirmation checks pass.
* Apply node by node, `worker-2` last:
  [Kubelet memory reserve on workers](../general/talos-cluster.md#kubelet-memory-reserve-on-workers).
