# Talos Cluster Reference

_**Physical hardware, disks and addressing now live in [Infrastructure at a glance](infrastructure.md)** — that page is the canonical inventory; this one covers Talos/Kubernetes runtime state._

_Kubernetes/Talos versions track `talos/talenv.yaml` (Kubernetes v1.36.1). Five nodes run Talos v1.13.4; `worker-2` joined 2026-08-02 on v1.13.7 (the current talenv pin), so the fleet is mid-upgrade. Node inventory refreshed 2026-08-02; the service/etcd/health snapshots further down are from 2025-12-08 — re-run the shown commands to refresh._

## Node Inventory

| Node | IP | Roles | Talos | Kubernetes | Kernel | Container Runtime |
| --- | --- | --- | --- | --- | --- | --- |
| soyo-1 | 10.0.0.20 | control-plane, schedulable | v1.13.4 | v1.36.1 | 6.18.34-talos | containerd 2.2.4 |
| soyo-2 | 10.0.0.21 | control-plane, schedulable | v1.13.4 | v1.36.1 | 6.18.34-talos | containerd 2.2.4 |
| soyo-3 | 10.0.0.22 | control-plane, schedulable | v1.13.4 | v1.36.1 | 6.18.34-talos | containerd 2.2.4 |
| fringe-workstation | 10.0.0.23 | worker, schedulable | v1.13.4 | v1.36.1 | 6.18.34-talos | containerd 2.2.4 |
| worker-1 | 10.0.0.24 | worker, schedulable | v1.13.4 | v1.36.1 | 6.18.34-talos | containerd 2.2.4 |
| worker-2 | 10.0.0.32 | worker, schedulable | v1.13.7 | v1.36.1 | — | — |

Captured via:

```bash
$ kubectl get nodes -o wide
NAME                 STATUS   ROLES           VERSION   INTERNAL-IP   KERNEL-VERSION   CONTAINER-RUNTIME
soyo-1               Ready    control-plane   v1.36.1   10.0.0.20     6.18.34-talos    containerd://2.2.4
soyo-2               Ready    control-plane   v1.36.1   10.0.0.21     6.18.34-talos    containerd://2.2.4
soyo-3               Ready    control-plane   v1.36.1   10.0.0.22     6.18.34-talos    containerd://2.2.4
fringe-workstation   Ready    <none>          v1.36.1   10.0.0.23     6.18.34-talos    containerd://2.2.4
worker-1             Ready    <none>          v1.36.1   10.0.0.24     6.18.34-talos    containerd://2.2.4
```

## Talos Versions

`talosctl version` confirms every node runs Talos `v1.13.4`:

```bash
$ talosctl version
Client:
   Tag:         v1.13.3
   SHA:         bc34de6e
Server:
   NODE:        10.0.0.21
   Tag:         v1.13.3
   Enabled:     RBAC
   NODE:        10.0.0.20
   Tag:         v1.13.3
   Enabled:     RBAC
   NODE:        10.0.0.22
   Tag:         v1.13.3
   Enabled:     RBAC
```

## Talos Services

`talosctl -n <node> services` shows each controller node is running the same service set. Service health is `OK` everywhere except for `dashboard`, which reports `?` (expected because the dashboard process does not emit health probes).

| Service | Purpose | State |
| --- | --- | --- |
| `apid` | Talos API endpoint | Running / OK on all nodes |
| `auditd` | Kernel + Talos auditing | Running / OK on all nodes |
| `containerd` & `cri` | Workload runtime | Running / OK on all nodes |
| `dashboard` | Minimal on-device UI | Running / health unknown |
| `etcd` | Control-plane datastore | Running / OK on all nodes |
| `kubelet` | Schedules control-plane + workloads | Running / OK on all nodes |
| `machined`, `syslogd`, `trustd`, `udevd` | Core Talos services | Running / OK on all nodes |

Example output (soyo-1):

```bash
$ talosctl -n 10.0.0.20 services
SERVICE      STATE     HEALTH
apid         Running   OK
auditd       Running   OK
containerd   Running   OK
cri          Running   OK
dashboard    Running   ?
etcd         Running   OK
kubelet      Running   OK
machined     Running   OK
syslogd      Running   OK
trustd       Running   OK
udevd        Running   OK
```

## etcd Membership

`talosctl -n 10.0.0.20 etcd members` returns the current quorum:

| Node | Member ID | Peer URL | Client URL |
| --- | --- | --- | --- |
| soyo-3 | `095b01a1ed665202` | `https://10.0.0.22:2380` | `https://10.0.0.22:2379` |
| soyo-2 | `6f0eaeed2ed89b10` | `https://10.0.0.21:2380` | `https://10.0.0.21:2379` |
| soyo-1 | `f159b31c2ef7d8a1` | `https://10.0.0.20:2380` | `https://10.0.0.20:2379` |

Ensure any future membership adjustments (replacements, learners) maintain three healthy voters.

## Cluster Health Snapshot

`talosctl -n 10.0.0.20 health` ran to completion with every check returning `OK`. The kube-proxy probe is skipped because Cilium is deployed in kube-proxy-free mode (`kubernetes/apps/kube-system/cilium`). Re-run this command after any control-plane maintenance to validate boot sequences and Kubernetes readiness end-to-end.

## Configuration Workflow

1. Generate base configs:
   ```bash
   talosctl gen config homelab https://k8s-api.home.arpa:6443 \
     --output ./talos/clusterconfig
   ```
2. Commit the generated `kubernetes-soyo-{1,2,3}.yaml` plus `talosconfig` (encrypted or stored securely) to this repo.
3. Apply edits with `talosctl apply-config --nodes <ip> --file talos/clusterconfig/kubernetes-<node>.yaml`.
4. Use `talosctl etcd members` and `talosctl health` after each change.

## Talos Patches in Use

- `talos/patches/controller/cluster.yaml` enables scheduling on control-plane nodes, turns off the built-in CoreDNS and kube-proxy components, and exposes control-plane metrics on every interface.
- `talos/patches/global/machine-*.yaml` standardize networking (`10.0.0.0/24`), kubelet node IP detection, sysctls, and time sync.
- `talos/patches/worker/kubelet-memory-reserve.yaml` (every worker, through `patches.worker` in `talos/nodes.yaml`) reserves memory for the Talos services and the kubelet and makes the kubelet evict pods earlier ([ADR-0093](../adr/adr-0093-workers-reserve-memory-for-the-system-and-evict-before-they-wedge.md)).

### Kubelet memory reserve on workers

| Setting | Value |
| --- | --- |
| `systemReserved` | `memory: 1Gi`, plus Talos's own `cpu: 50m`, `pid: "100"`, `ephemeral-storage: 256Mi` |
| `kubeReserved` | `memory: 1536Mi` |
| `evictionHard` | `memory.available: 512Mi`; the four disk signals at the kubelet defaults |
| `evictionSoft` | `memory.available: 1Gi` for `1m30s`, pods get at most 60 s to stop |

A worker's allocatable memory is its capacity minus 3072 MiB, and pods together can use at most
capacity minus 2560 MiB. The control planes keep Talos's defaults (512 MiB system reserve, 100 MiB
hard eviction). ADR-0093 has the measurements behind the numbers.

Applying it restarts the kubelet and needs no reboot. One worker at a time, `worker-2` last:

1. Render: `mise exec -- just talos-generate-config`.
2. Check the node still fits: `kubectl describe node <node>` under "Allocated resources" must show
   memory requests below capacity minus 3072 MiB. On 2026-12-17 `worker-2` was about 2.4 GiB over;
   move or shrink workloads there first.
3. Preview: `mise exec -- talosctl --talosconfig talos/clusterconfig/talosconfig apply-config -n <ip> -e 10.0.0.20 --file talos/clusterconfig/kubernetes-<node>.yaml --dry-run`.
   Expect only the kubelet `extraConfig` keys to change.
4. Apply live: `mise exec -- just talos-apply-node <node> '' no-reboot`.
5. Confirm: `kubectl get --raw /api/v1/nodes/<node>/proxy/configz | jq '.kubeletconfig | {systemReserved, kubeReserved, evictionHard, evictionSoft}'`,
   then check `kubectl get node <node>` is `Ready` and no pod on it went `Failed` with `OutOfmemory`.

A node that is already wedged (`talosctl memory` near zero, services failing health checks) may
not take the apply; recover it with a reboot first, then apply.

Any new behavior (taints, sysctls, network changes) should be added via these patch files so `make configure` and `talosctl apply-config` remain deterministic.

## Gateway + VIP Assignments

Values from `cluster.yaml`:

| Purpose | Variable | Address |
| --- | --- | --- |
| Talos & Kubernetes API VIP | `cluster_api_addr` | `10.0.0.25` |
| Split-DNS LoadBalancer (`k8s-gateway`) | `cluster_dns_gateway_addr` | `10.0.0.26` |
| Internal Envoy gateway | `cluster_gateway_addr` | `10.0.0.27` |
| External Envoy / Cloudflare tunnel | `cloudflare_gateway_addr` | `10.0.0.28` |

Update the table whenever the load-balancer IPs shift so downstream split-DNS instructions stay correct.

## Hardware

The cluster is five bare-metal Talos nodes: three identical **SOYO N150 mini-PCs** as control-plane/etcd (also schedulable), plus two desktop-class **workers** — an **HP Z230 tower** and a **Gigabyte / Core-i5 build** (`worker-1`, added 2026-06-19). Aggregate capacity is **24 vCPU** and **~76 GiB RAM**.

Specs below were captured live on **2026-06-19** with `talosctl get` (see [Re-capturing hardware specs](#re-capturing-hardware-specs)). The three soyos and fringe run **Talos v1.13.2 / kernel 6.18.29-talos**; the freshly-joined `worker-1` came up on the declared **v1.13.3 / kernel 6.18.33-talos** (kubelet v1.36.1 everywhere). The cluster is therefore briefly version-skewed — `talos/talenv.yaml` declares `v1.13.3`, and the four older nodes are one patch behind until they roll forward.

| Node | IP | Chassis / board | CPU | Cores / threads | RAM | Boot SSD | Extra physical disk |
| --- | --- | --- | --- | --- | --- | --- | --- |
| soyo-1 | 10.0.0.20 | SOYO N150 mini-PC (M4) | Intel N150 (Twin Lake) | 4C / 4T | 12 GiB | 512 GB SATA SSD (WUXIN G15) | — |
| soyo-2 | 10.0.0.21 | SOYO N150 mini-PC (M4) | Intel N150 (Twin Lake) | 4C / 4T | 12 GiB | 512 GB SATA SSD (WUXIN G15) | — |
| soyo-3 | 10.0.0.22 | SOYO N150 mini-PC (M4) | Intel N150 (Twin Lake) | 4C / 4T | 12 GiB | 512 GB SATA SSD (WUXIN G15) | — |
| fringe-workstation | 10.0.0.23 | HP Z230 Tower Workstation (SKU `WM572ET#ABB`) | Intel Core i7-4770 @ 3.40 GHz (Haswell) | 4C / 8T | 16 GiB | 256 GB SATA SSD (Micron `MTFDDAK256MAM-1K`) | 1 TB SATA HDD (Seagate `ST1000DM003`, 7200 rpm) + DVD-RAM (`sr0`) |
| worker-1 | 10.0.0.24 | Gigabyte Z87X-D3H (Haswell ATX) | Intel Core i5-4670K @ 3.40 GHz (Haswell, unlocked) | 4C / 4T | **24 GiB** | 1 TB SATA SSD (Samsung `870 EVO 1TB`; replaced the failed Netac 960 GB in 2026-07) | — (USB installer stick still attached, removable) |

The SOYO boards report no SMBIOS vendor/product strings (`Default string`); the `M4` model name comes from the purchase, not firmware, and their Wi-Fi/Bluetooth radios stay disabled in firmware. `fringe-workstation` (HP Z230) and `worker-1` (Gigabyte Z87X-D3H) are repurposed Haswell desktops that report full SMBIOS strings. Kubernetes-reported _allocatable_ memory is below physical: firmware and the kernel keep some, and the kubelet reserves the rest. Soyo ≈ 11.4 GiB of 12 GiB; on the workers allocatable is capacity minus 3072 MiB once [the kubelet memory reserve](#kubelet-memory-reserve-on-workers) is applied (fringe ≈ 12.3 GiB, worker-1 ≈ 20.3 GiB, worker-2 ≈ 12.6 GiB).

### Memory modules

| Node | Populated | Modules | Total |
| --- | --- | --- | --- |
| soyo-1/2/3 | 4 channels | 4 × 3 GiB Samsung — LPDDR5, soldered (SMBIOS `Controller0-ChannelA…D`) | 12 GiB |
| fringe-workstation | 3 of 4 DIMMs | Micron DDR3-1600 UDIMM: 8 GiB (`DIMM2`) + 4 GiB (`DIMM1`) + 4 GiB (`DIMM3`); `DIMM4` empty | 16 GiB |
| worker-1 | 4 of 4 DIMMs | Crucial Ballistix DDR3-1600 UDIMM: 2 × 8 GiB + 2 × 4 GiB (dual-channel, all slots full) | 24 GiB |

`fringe-workstation` has **one free DIMM slot** (DDR3 UDIMM on the Z230/Haswell platform), so it can still be expanded.

### Storage — physical vs. Longhorn

`talosctl get disks` is dominated by noise: every Longhorn replica is attached to its node as an **iSCSI `VIRTUAL-DISK`** (the `iscsi-tools` system extension), and runtime device letters (`sda`, `sdb`, …) shift as those volumes attach/detach. **Only rows with `transport: sata` are physical hardware:**

- **soyo-1/2/3** — a single 512 GB SATA SSD each. etcd, the OS, _and_ every Longhorn replica share this one disk, which is the cluster's primary I/O bottleneck and the reason write-heavy workloads are pinned off the control plane (see below). At capture soyo-2 had ~17 and soyo-3 ~20 iSCSI virtual disks attached.
- **fringe-workstation** — a 256 GB Micron SSD (OS / install disk) plus a **dedicated 1 TB Seagate HDD** (rotational) and a DVD-RAM drive. That separate spindle is why this node absorbs bulk/write-heavy storage.
- **worker-1** — a single **1 TB SATA SSD** (Samsung 870 EVO, confirmed from the kernel log on 2026-10-25; the original Netac 960 GB failed with EIO in 2026-07 and was replaced), its OS + data disk (`installDisk: /dev/sda`). A 7.7 GB USB stick (`sdb`, the Talos installer) is still attached and can be pulled. Freshly joined, so no Longhorn replicas yet — but as a second independent worker it is the natural home for a second Longhorn replica, so data stops piling onto one node.

Install disks are pinned in `talos/nodes.yaml` (`installDisk:` — `/dev/sdb` on soyo, `/dev/sda` on fringe and worker-1). Because runtime letters are unstable, treat `installDisk` as an install-time selector only, not a way to identify a disk on a running node.

### Workload placement consequence

The three control-plane nodes share one SSD apiece; the two workers sit outside that contention. `worker-1` brings the most RAM in the cluster (**24 GiB**) and a large 960 GB SSD; `fringe-workstation` has SMT (8 threads) and a dedicated 1 TB HDD. Write-heavy and stateful workloads should land on the workers via hard nodeAffinity (`node-role.kubernetes.io/control-plane DoesNotExist`) — and with **two** independent workers, Longhorn can finally keep replicas on separate machines instead of piling onto one. See the `talos` skill and [Adding a workstation node](talos-add-workstation-node.md).

### Re-capturing hardware specs

All read-only and safe to run any time:

```bash
TC=talos/clusterconfig/talosconfig
NODES=10.0.0.20,10.0.0.21,10.0.0.22,10.0.0.23,10.0.0.24

mise exec -- talosctl --talosconfig "$TC" -n "$NODES" get systeminformation  # chassis / board / SKU
mise exec -- talosctl --talosconfig "$TC" -n "$NODES" get processors         # CPU model, cores, threads
mise exec -- talosctl --talosconfig "$TC" -n "$NODES" get memorymodules      # per-DIMM size + vendor
mise exec -- talosctl --talosconfig "$TC" -n "$NODES" get disks              # disks (keep transport=sata for physical)

# Kubernetes-reported capacity / kernel / kubelet:
mise exec -- kubectl get nodes -o wide
```

## Network Wiring

- Protectli V1410 running OPNsense terminates Odido fiber, WireGuard, and split-horizon DNS at `10.0.0.1`.
- Switching path mirrors the README diagram: TP-Link TL-SG108PE (`10.0.0.2`) uplinks the Protectli and Zyxel VMG8825-T50 AP, while a downstream Q-Link switch fans out to the SOYO nodes, NAS, Proxmox, and Home Assistant.

**Port map (summarized):**

- TP-Link TL-SG108PE
   - Port 1 → Protectli/ONT uplink
   - Port 2 → Zyxel AP
   - Port 3 → Q-Link downstream switch
- Q-Link switch
   - Port 8 ← uplink from TP-Link switch
   - Ports 7/6/5 → `soyo-1`/`soyo-2`/`soyo-3`
   - Port 2 → NAS
   - Port 1 → Proxmox host
- Zyxel VMG8825-T50
   - Port 4 ← uplink from TP-Link switch
   - Port 1 → Philips Hue bridge
   - Port 2 → Raspberry Pi Home Assistant

Replicate these assignments any time hardware is replaced so the TechDocs, README, and wiring closet labels stay synchronized.
