# Off-site Garage (garage-fsn1)

The off-site Garage behind `https://s3-offsite.webgrip.dev` holds every backup the cluster makes:
CNPG WAL and base backups, Longhorn volume backups, OpenBao raft snapshots and the invoiceninja
dumps. Forgejo's own objects moved to its `forgejo-data` volume
([ADR-0065](../adr/adr-0065-forgejo-objects-on-its-own-volume.md)). When its disk fills, all of those fail
at once. This runbook covers the host, the checks, the capacity alerts, emptying and deleting a
bucket, reclaiming disk after a mass deletion, and data blocks lost to a full disk.

Outage triage for "Garage unreachable" lives in the
[blackbox runbook](synthetic-probes-blackbox.md#garage-s3-cnpg-backup-wal-target-unavailable).
The 2026-09-28 disk-full incident is VIK-1405; its cause, GUAC's blob store, is removed by
[ADR-0064](../adr/adr-0064-dependency-track-only-sbom-platform.md). The purge left a 128 GB
`data.mdb` and filled the disk again on 2026-10-01; the
[full-disk compaction](#compacting-when-the-disk-is-full) brought it to 69.3 GB.

## Host facts

| Item | Value |
| --- | --- |
| Host | `garage-fsn1`, Hetzner dedicated, Falkenstein. `116.202.53.185` |
| Hardware | i7-6700 (4C/8T), 62 GB RAM, 2 × 512 GB Samsung NVMe in RAID1 (`/dev/md2`, 452 GB, mounted on `/`), Debian 12 |
| Garage | v2.4.1 since 2026-12-24 (static binary `/usr/local/bin/garage`, not a package), systemd unit `garage.service`, runs as user `garage` |
| Garage config | `/etc/garage/garage.toml`, secrets in `/etc/garage/env` (`GARAGE_CONFIG_FILE`, `GARAGE_RPC_SECRET`, `GARAGE_ADMIN_TOKEN`) |
| Metadata | `db_engine = "lmdb"`, `/var/lib/garage/meta/db.lmdb/data.mdb`, same filesystem as data |
| Data | `/var/lib/garage/data` |
| Listeners | S3 `127.0.0.1:3900`, RPC `127.0.0.1:3901`, admin and `/metrics` `127.0.0.1:3903`. Nothing Garage-related listens publicly |
| Front door | Caddy v2.11 terminates TLS for `s3-offsite.webgrip.dev` and proxies to `127.0.0.1:3900`. The same Caddy serves `immich.webgrip.dev` and `uptime.webgrip.dev` (Docker, about 19 GB under `/var/lib/docker`, Immich data under `/srv/immich`) |
| Buckets | `cnpg-backups-bucket` (key `cnpg-backup`), `forgejo` (key `forgejo`; read-only rollback copy since the ADR-0065 cutover, deleted 30 days later, VIK-1691), `guac` (key `security`, being deleted) |
| Replication | `replication_factor = 1`. The RAID1 pair is the only redundancy; a lost block is lost |

## Access and checks

```sh
ssh root@116.202.53.185
set -a; . /etc/garage/env; set +a      # loads the CLI's RPC secret into this shell only; prints nothing
garage status
garage bucket list
garage bucket info cnpg-backups-bucket
garage worker list
garage block list-errors
df -h /; du -sh /var/lib/garage/meta /var/lib/garage/data
curl -s http://127.0.0.1:3903/metrics | grep -E '^garage_local_disk|^cluster_healthy|^table_size|^block_resync'
```

Never `cat` `/etc/garage/env` or `garage.toml` into a shared terminal or a log; both hold secrets.

The key for a workstation is a dedicated one, `~/.ssh/garage-fsn1`, with its public half in
`/root/.ssh/authorized_keys`:

```sh
ssh -i ~/.ssh/garage-fsn1 -o IdentitiesOnly=yes root@116.202.53.185
```

If no key works, boot the server into Hetzner's rescue system from the
[Hetzner console](https://console.hetzner.com/projects), mount `/dev/md2`, append the public key to
`authorized_keys` and reboot. Check first that the disk has free space, and read
[Empty blocks after a full disk](#empty-blocks-after-a-full-disk): starting Garage on a full disk
makes new empty blocks.

## Metrics scrape

vmagent scrapes Garage's own metrics as `job="garage-offsite"`
(`victoria-metrics/app/scrapes/vmstaticscrape-garage-offsite.yaml`) at
`https://s3-offsite.webgrip.dev/_garage/metrics`. Caddy maps that path to the admin listener's
`/metrics` behind basic auth. S3 bucket names cannot start with `_`, so the path can never shadow a
bucket. The password is generated in-cluster (`observability/garage-offsite-metrics`,
generate-once); only its bcrypt hash lives on the host.

One-time setup, from a machine with cluster access, Docker and the SSH key. The bcrypt hash is computed locally with the same Caddy version as the host, so the password never leaves the machine; `caddy hash-password` on the host does not read a piped password (it fails with `Error: EOF` and yields an empty hash). The new config is validated as a separate file before it replaces the live one, so a bad hash can never leave an invalid Caddyfile behind:

```sh
HASH="$(kubectl -n observability get secret garage-offsite-metrics -o jsonpath='{.data.password}' \
  | base64 -d | docker run --rm -i caddy:2.11.4 sh -c 'caddy hash-password --algorithm bcrypt --plaintext "$(cat)"')"
ssh root@116.202.53.185 "HASH='$HASH' sh -s" <<'EOF'
set -eu
f=/etc/caddy/Caddyfile
if grep -q '_garage/metrics' "$f"; then echo "handler already present"; exit 0; fi
[ -n "$HASH" ] || { echo "empty hash, aborting"; exit 1; }
cp "$f" "$f.bak-vik62"
awk -v h="$HASH" '
  { print }
  /^s3-offsite\.webgrip\.dev \{/ {
    print "\thandle /_garage/metrics {"
    print "\t\tbasic_auth bcrypt {"
    print "\t\t\tvmagent " h
    print "\t\t}"
    print "\t\trewrite * /metrics"
    print "\t\treverse_proxy 127.0.0.1:3903"
    print "\t}"
  }' "$f" > "$f.new"
caddy validate --config "$f.new" --adapter caddyfile >/dev/null 2>&1 || { echo "new config invalid, left untouched"; rm -f "$f.new"; exit 1; }
mv "$f.new" "$f"
systemctl reload caddy
EOF
```

Applied 2026-09-29; `up{job="garage-offsite"}` is 1 and `garage_local_disk_avail` reports both volumes.

Verify: `curl -s -o /dev/null -w '%{http_code}\n' https://s3-offsite.webgrip.dev/_garage/metrics`
returns `401`, and in Grafana `up{job="garage-offsite"}` is `1` within two minutes. If the
ExternalSecret is ever regenerated, the hash no longer matches and `GarageOffsiteMetricsMissing`
fires: restore `/etc/caddy/Caddyfile.bak-vik62`, reload Caddy and run the setup again. The same
restore is the rollback.

## Disk capacity

Alerts (`victoria-metrics/app/rules/prometheusrule-platform-garage-offsite.yaml`):

| Alert | Fires when |
| --- | --- |
| `GarageOffsiteDiskLow` | the tightest Garage volume has less than 15% free for 30m |
| `GarageOffsiteDiskCritical` | less than 5% free for 10m |
| `GarageOffsiteDiskExhausted` | less than 2 GB free for 2m; uploads can be stored empty from here on |
| `GarageOffsiteUploadsRejected` | more than 20 uploads in 15m answered with a server error |
| `GarageOffsiteDiskFillingUp` | the last 2 days' trend reaches zero within 4 days |
| `GarageOffsiteDiskFullIn14Days` | the last 7 days' trend reaches zero within 14 days |
| `GarageOffsiteQueueBacklog` | a table insert queue or the resync queue holds more than 100k entries |
| `GarageOffsiteBlocksUnreadable` | any block keeps failing resync |
| `GarageOffsiteUnhealthy` | `cluster_healthy` is 0 |
| `GarageOffsiteMetricsMissing` | no successful scrape for 15m |

Metadata and data share `/`, so `garage_local_disk_avail{volume="metadata"}` and `{volume="data"}`
report the same number here.

Find the grower: compare `garage bucket info <bucket>` object counts and sizes over a day. Objects
smaller than 3 KB are stored inline in the LMDB metadata, so millions of tiny objects grow
`data.mdb`, not `/var/lib/garage/data`. That was the 2026-09-28 failure: 36.8 million GUAC
documents averaging 2.4 KB made `data.mdb` 115 GB.

## Permission model

Each Garage key holds `read`, `write` and/or `owner` per bucket, nothing finer. `write` includes
DeleteObject and PutBucketLifecycleConfiguration, keys cannot be limited to a prefix, and Garage
v2 has no versioning or object lock. A "write-only" key here is a key without `read`: it cannot
list or download, but it can still delete. Only the admin token changes quotas. The full table,
which key holds what, and why the immutable copy lives at another provider are in the
[backup RFC](../rfc/rfc-backup-dr.md#what-garage-can-and-cannot-enforce).

| Key | Bucket and permission | Used by |
| --- | --- | --- |
| `cnpg-backup` | `cnpg-backups-bucket`: read, write (no owner) | CNPG, Longhorn, OpenBao uploader, InvoiceNinja dump |
| `homelab-etcd-writer` | `homelab-etcd`: write | `backup/etcd-backup` |
| `backup-verify` | `cnpg-backups-bucket`, `homelab-etcd`, `unfold-cluster-etcd`: read | restore drills |

Keys, buckets, grants and quotas are declared in `garage-fsn1/state.yaml`. Compare the host with
it, read-only, and converge it:

```sh
mise exec -- just garage-offsite-plan
mise exec -- just garage-offsite-apply
```

The apply runs Garage's admin API on the host's loopback over SSH, puts new key secrets straight
into OpenBao, and never deletes a bucket or key. How it decides, and why it does not run from the
cluster, is in the [backup RFC](../rfc/rfc-backup-dr.md#making-quotas-declarative).

## Quotas

Every bucket carries a quota so one runaway writer cannot fill the disk for all of them. The
sizes live in `garage-fsn1/state.yaml` (reasoning in the
[backup RFC](../rfc/rfc-backup-dr.md#quotas-proposed)); `just garage-offsite-apply` sets them and
never caps a bucket below its current usage plus `quotaHeadroom`. Read the current state:

```sh
for b in $(garage bucket list | awk 'NR>1 {print $NF}'); do echo "== $b"; garage bucket info "$b" | grep -E 'Size|Objects|quota'; done
```

`GarageOffsiteDiskFullIn14Days` warns when the 7-day trend fills the disk within 14 days. Immich
and uptime-kuma run in fixed-size ext4 images mounted at their data directories once the RFC's
step 6 has run, so they cannot eat the backups' space either.

## Emergency relief

Stop Caddy before anything else (`systemctl stop caddy`). While the disk is full, Garage before
v2.3.0 can answer success for an upload it stored empty, so clients must get an error instead. Stopping Caddy
also takes Immich and Uptime Kuma offline. Start it again only when `df` shows free space and
`journalctl -u garage` has no new `No space left on device`. v2.4.1 returns the write error, but the
running version is worth checking (`garage --version`) before relying on that.

Used on 2026-09-29, when `/` was at 100% and every write failed with
`LMDB: No space left on device`. Each step is reversible.

1. Stop the inflow. Cap the growing bucket at its current object count; deletes still work under
   a quota, only writes are refused (Garage checks quotas on PutObject and CompleteMultipartUpload
   only).

    ```sh
    garage bucket info <bucket> | grep Objects
    garage bucket set-quotas <bucket> --max-objects <that count>
    # undo: garage bucket set-quotas <bucket> --max-objects none
    ```

2. Cap the journal (freed about 3.9 GB):

    ```sh
    mkdir -p /etc/systemd/journald.conf.d
    printf '[Journal]\nSystemMaxUse=500M\n' > /etc/systemd/journald.conf.d/size.conf
    systemctl restart systemd-journald && journalctl --vacuum-size=500M
    ```

3. Release most of ext4's root reserve (5% to 1%, about 18 GB). Garage runs as `garage` and
   cannot use reserved blocks, so they are wasted headroom for it:

    ```sh
    tune2fs -m 1 /dev/md2
    # undo once the disk has room again: tune2fs -m 5 /dev/md2
    ```

Result on 2026-09-29: 10.4 GB free, no `No space left` after 20:09:30 local time, and WAL
archiving recovered in all 11 CNPG clusters.

## Lifecycle and deletion

Garage v2.1 supports S3 lifecycle rules with `Filter` on `Prefix` and object size, `Expiration`
in days or at a date, and `AbortIncompleteMultipartUpload`. `PutBucketLifecycleConfiguration`
needs write permission on the bucket, not owner. The lifecycle worker starts once a day at
midnight UTC (`use_local_tz` is unset) and records its last pass in
`/var/lib/garage/meta/lifecycle_worker_state`. An object written on day D with `Days: N` is
deleted by the pass on day D+N+1 at the latest.

Do not use a lifecycle rule to delete millions of objects at once on this host. The worker writes
each expiry into the object table's insert queue, which lives in the same LMDB file and has no
backpressure; the inline data is only freed when the queue worker applies the entry. With a few
GB free, a large backlog can fill the disk again. Delete in batches with `DeleteObjects` instead:
each delete applies synchronously and frees the inline data in the same transaction.

Deleted objects stay as tombstones in the object table for 24 hours, then the table GC removes
them. `garage bucket delete` only requires that no object in the bucket still has data, so it
works right after the batch delete, but the disk space is not reusable by the filesystem until
the compaction below.

### Emptying and deleting the `guac` bucket

State on 2026-09-29: 36,841,849 objects, 83.4 GiB, keys `sha256_<hash>` at the bucket root
(GUAC documents), plus `_db-backups/` (guac-db dumps) and a quota of `--max-objects 36841849`.
The purge is a one-shot in-cluster Job with the bucket's own key: list 1,000 keys, delete them
with one `DeleteObjects` call, repeat, in eight parallel workers over the sixteen `sha256_<hex>`
prefixes, then delete everything else and abort pending multipart uploads. It was tested against
a local Garage v2.1.0 and waits for the owner's go-ahead (VIK-1405). Expect a few hours for 36.8M
objects; progress is the Job log and `garage bucket info guac | grep Objects`.

When the Job logs `purge: bucket guac is empty`:

```sh
garage bucket info guac | grep -E 'Objects|Size'     # Objects: 0
garage bucket delete --yes guac
garage key info security                              # confirm it has no other bucket
garage key delete --yes security
```

Then retire the OpenBao path `secret/s3/security-offsite` (`bao kv metadata delete secret/s3/security-offsite`)
after removing the Job and its ExternalSecret from git.

## Reclaiming disk: LMDB compaction

LMDB never shrinks `data.mdb`. Deleted objects free pages inside the file, which Garage reuses,
but the filesystem sees no change. To give the space back, copy the live pages into a new file
with Garage stopped.

Run this only when all of these hold:

```sh
garage bucket list                                        # no guac
curl -s http://127.0.0.1:3903/metrics | grep -E '^table_size\{table_name="object"\}|^table_gc_todo_queue_length\{table_name="object"\}|^table_insert_queue_length\{table_name="object"\}|^table_merkle_updater_todo_queue_length\{table_name="object"\}'
```

- `table_size{table_name="object"}` is in the low hundreds of thousands (it was 36,994,802 on
  2026-09-29; about 150,000 of those are not GUAC). A value still in the millions means the
  tombstone GC has not finished; wait.
- The three queue lengths are 0 or close to it.
- It is between 09:00 and 17:00 UTC. Longhorn backups run 02:00 to about 04:00 UTC, the OpenBao
  snapshot at 03:00, CNPG base backups at night.

Procedure. Downtime is the copy time: `mdb_copy -c` walks the B-tree, not the file, and on
2026-10-01 it needed about 45 minutes and 440 GB of reads for a 128 GB `data.mdb`.

Debian's `mdb_stat` (LMDB 0.9.24) hangs on the live database while Garage runs, so measure only
after the stop. The live size includes object tombstones and the GC queues, not just the live
objects: with 16 million tombstones still queued, the 128 GB file compacted to 69.3 GB.

```sh
apt-get install -y lmdb-utils
M=/var/lib/garage/meta

systemctl stop garage
sync
mdb_stat -ef "$M/db.lmdb" | grep -E 'Page size|Number of pages used|Free pages'
df -B1 / | tail -1
# live bytes = (pages used - free pages) x page size; continue only if df's free column is at
# least twice that, otherwise start Garage again and use the next section
mkdir "$M/db.lmdb.compact"
mdb_copy -c "$M/db.lmdb" "$M/db.lmdb.compact"
ls -la "$M/db.lmdb.compact"
mv "$M/db.lmdb" "$M/db.lmdb.old"
mv "$M/db.lmdb.compact" "$M/db.lmdb"
chown -R garage:garage "$M/db.lmdb"
chmod 600 "$M/db.lmdb/data.mdb"
systemctl start garage

garage status
garage bucket info cnpg-backups-bucket | grep -E 'Objects|Size'   # same as before the stop
df -h /
```

Clients see 502 from Caddy while Garage is stopped. CNPG retries WAL archiving on its own and
keeps unarchived WAL locally, so minutes are harmless. Verify from the cluster that
`CNPGWALArchivingFailed` stays clear and the next Longhorn backup completes. Keep
`db.lmdb.old` for a day, then `rm -rf /var/lib/garage/meta/db.lmdb.old`.

Rollback: `systemctl stop garage`, move `db.lmdb` aside, `mv db.lmdb.old db.lmdb`, start.

Any LMDB tool run as root against the directory recreates `lock.mdb` owned by root, and Garage
then fails to start with `Unable to open metadata db: Cannot open LMDB database: Permission
denied (os error 13)`. Run `chown -R garage:garage "$M/db.lmdb"` again after the last `mdb_stat`.

### Compacting when the disk is full

With no free space the compacted copy has nowhere to go. `/dev/shm` is too small: on 2026-10-01 a
RAM attempt passed 41 GB of a 69 GB result and was aborted. Use a Hetzner Storage Box in FSN1
instead (BX11, 1 TB, SSH on port 23, about 110 MB/s from garage-fsn1 with `dd` over `ssh`). The
original stays on the box until the swap is verified, so there is never a moment without a good
copy. Downtime on 2026-10-01 was 84 minutes: 20 for the raw upload, 45 for the compaction, 18 for
the download.

On a full disk nothing can be written under `/root`, so keep the SSH key, scripts and logs in
`/dev/shm`. Install the public key on the box from a workstation with
`ssh-copy-id -f -s -p 23 -i <key>.pub <user>@<user>.your-storagebox.de`, which asks for the box
password there and never on garage-fsn1.

```sh
M=/var/lib/garage/meta/db.lmdb
S="ssh -p 23 -i /dev/shm/work/sbox -o BatchMode=yes -o ServerAliveInterval=30 <user>@<user>.your-storagebox.de"
set -o pipefail
systemctl stop garage
sync
dd if=$M/data.mdb bs=4M status=none | $S "dd of=garage-meta/original-data.mdb bs=4M status=none"
stat -c %s $M/data.mdb; $S "ls -l garage-meta/original-data.mdb"      # sizes must match
mdb_copy -c $M | $S "dd of=garage-meta/compact-data.mdb bs=4M status=none"
$S "ls -l garage-meta/compact-data.mdb"

rm $M/data.mdb $M/lock.mdb
$S "dd if=garage-meta/compact-data.mdb bs=4M status=none" | dd of=$M/data.mdb bs=4M status=none
stat -c %s $M/data.mdb                                                # same as on the box
mdb_stat -e $M | grep 'Number of pages used'
rm $M/lock.mdb
chown -R garage:garage $M; chmod 600 $M/data.mdb
systemctl start garage
```

Then run the checks from the procedure above. Keep both copies on the box for a few days; rollback is
the same download with `original-data.mdb`. Afterwards delete `garage-meta/`, remove the key from
the box's `.ssh/authorized_keys` and cancel the box: the copies hold every S3 key secret.

Afterwards, consider `metadata_auto_snapshot_interval = "6h"` in `garage.toml`: with a single node
and `metadata_fsync` off, a metadata snapshot is the only way back from a corrupted `data.mdb`.
Each snapshot is a compacted copy of the live metadata, and Garage keeps two.

## Unreadable blocks

With one node, a block that fails resync is gone. `GarageOffsiteBlocksUnreadable` fires on
`block_resync_errored_blocks > 0`. Map blocks to objects:

```sh
garage block list-errors
garage block info <hash>          # lists bucket, key and version of every reference
```

On 2026-09-29 the full disk had left 41 such blocks: 31 in `guac` (they go with the bucket) and
10 elsewhere:

| Bucket | Object | Remedy |
| --- | --- | --- |
| `cnpg-backups-bucket` | forgejo-db WAL `0000000100000079000000AB` | Take a new base backup, then purge the block |
| `cnpg-backups-bucket` | ploeg-db WAL `0000000500000001000000CD`, `000000050000000200000047`, `000000050000000200000048` | same |
| `cnpg-backups-bucket` | vikunja-db WAL `0000000400000013000000EA` to `…ED` | same |
| `cnpg-backups-bucket` | Longhorn block of `pvc-6d204c8b` (vmsingle) | Purge; the next backup uploads the block again |
| `forgejo` | `repo-archive/53/60/60c78830….bundle` | Purge; Forgejo regenerates archives on request |

A WAL segment that cannot be read breaks point-in-time recovery across it: a restore can reach the
last base backup before the gap, or a time after the next base backup, but nothing in between.
A base backup taken after the gap makes the cluster fully recoverable again. `garage block purge
--yes <hash>` deletes every object that references the block, so the gap becomes an explicit
missing file instead of a read error.

## Empty blocks after a full disk

### What happened in December 2026

The disk was full most of the time from 9 December, and on 24 December `ploeg-db` stopped because
its WAL could not be archived. A check of the files on the host found:

- 29,331 blocks that Garage already listed as unreadable, and 119,955 further `.zst` files of 0
  bytes, dated 27 November to 24 December, that it did not list.
- CNPG base backups, OpenBao snapshots and Longhorn backups marked completed whose blocks were
  empty. 108 of 282 Longhorn backups had an unreadable `cfg`.
- 3,252 empty blocks from the six minutes after the server was started on a full disk with Caddy
  running. About 1,859 WAL files that the databases consider archived point at them.

### Why a full disk loses data silently

Garage v2.1.0 writes a block with `write_all` on a tokio file and renames it without a `flush`. Tokio
reports a failed write on the next operation, and there is none, so the error is lost and an empty
file takes the block's place. [v2.3.0](https://git.deuxfleurs.fr/Deuxfleurs/garage/releases/tag/v2.3.0)
fixes this ("fix silent write errors", #1360). garage-fsn1 was upgraded to v2.4.1 on 2026-12-24.

An empty block then survives new backups:

- Garage skips a write when a `.zst` file with that hash exists, whatever its size.
- Longhorn skips a block when a HEAD request finds the object, unless the backup runs in `full` mode.

### Find them

```sh
find /var/lib/garage/data -type f -name '*.zst' -size 0 | wc -l
```

`garage block list-errors` shows only blocks that a read or a scrub has already found.

### Repair without deleting

Reproduced on 2026-12-24 with a throwaway Garage v2.1.0: a block was emptied, a new upload of the
same data left it empty, and after a scrub the next upload stored it again. The first object, which
shared the block, was then readable too.

1. Make sure the disk has free space.
2. Start a scrub. It renames every damaged file to `<hash>.zst.corrupted` and deletes nothing. The
   number of errored blocks rises by the number of empty files.

    ```sh
    garage repair --yes scrub start
    garage worker list | grep scrub
    ```

    The worker waits at least a second for every file that an earlier scrub already renamed. With
    60,516 of those on 2026-12-24 it covered about 0.1% a minute, so expect 14 to 18 hours. The load
    stays low. `garage repair --yes scrub pause` stops it; Garage resumes it after 24 hours.

3. Upload the data again. For Longhorn that is a backup with `backupMode: full`, or a recurring job
   with the parameter `full-backup-interval`. A normal incremental backup does not repair anything.
   For CNPG, take a new base backup.
4. Count the empty files again, and check the new backup's own blocks before trusting it.

Only data that still exists on the live volume comes back. Blocks that only an old backup used stay
lost. Do not use `garage block purge` for this: it deletes every object that references the block.

## Upgrading Garage

Garage is one static binary. The upgrade from v2.1.0 to v2.4.1 on 2026-12-24 took 19 seconds of
downtime; upstream lists no breaking changes between them, and going back to v2.1.0 on the same
metadata worked in a local test. Read the release notes of every version in between first.

```sh
V=v2.4.1; N=/root/garage-$V; mkdir -m 700 $N
curl -fL -o $N/garage https://garagehq.deuxfleurs.fr/_releases/$V/x86_64-unknown-linux-musl/garage
sha256sum $N/garage                                  # equal to /garage in the image dxflrs/garage:$V
cp -p /usr/local/bin/garage $N/garage-old
garage bucket info cnpg-backups-bucket | grep Objects

systemctl stop caddy && systemctl stop garage
cp -a /var/lib/garage/meta $N/meta-old               # needs the size of data.mdb in free space
cmp /var/lib/garage/meta/db.lmdb/data.mdb $N/meta-old/db.lmdb/data.mdb
install -o root -g root -m 755 $N/garage /usr/local/bin/garage
systemctl start garage && garage status && garage bucket info cnpg-backups-bucket | grep Objects
systemctl start caddy
```

Rollback: stop Caddy and Garage, install `$N/garage-old` as `/usr/local/bin/garage`, start both. Put
`meta-old` back only when the old version cannot read the metadata; writes made since then are lost.

## Longhorn backups

The Longhorn `BackupTarget` reports `AVAILABLE` even when every backup fails, so the alerts look at
the backups themselves: `LonghornBackupFailed` (a Backup CR in state Error, from
`longhorn_backup_state == 4`) and `LonghornVolumeBackupStale` (an attached volume whose last
completed backup is older than 36 hours; all backup recurring jobs run daily).

```sh
kubectl -n longhorn-system get backups.longhorn.io -o custom-columns=NAME:.metadata.name,STATE:.status.state,VOLUME:.status.volumeName,ERROR:.status.error
```

Failed Backup CRs are deleted after the `failed-backup-ttl` setting, 720 minutes
(`defaultSettings.failedBackupTTL` in the Longhorn HelmRelease). To prove recovery after a Garage
problem, run a backup on demand:
`kubectl -n longhorn-system create job --from=cronjob/<backup-cronjob> <name>-manual`.

### Why the TTL is 12 hours, not 24

Deleting a backup, a failed one included, takes an exclusive deletion lock (type 2) on that
volume's backup volume on the target, then garbage-collects its blocks. Over the WAN to garage-fsn1
that takes an hour or more for the bulk volumes: 58 minutes for `vlsingle-victorialogs`, 94 for
`vmsingle-vmsingle` and 130 for `garage/data-garage-0` on 2026-09-30. A backup that finds the deletion lock
fails at once with `failed to acquire lock backupstore/volumes/<xx>/<yy>/<volume>/locks/lock-<id>.lck
when performing backup create/restore, please try again later`. The recurring job does not retry.

With a 24-hour TTL the cleanup of a failed backup starts at the same time of day as the cron that
created it. So the next night's backup of that volume runs into the deletion lock and fails too,
and its own failed backup is cleaned up at the same time the night after. One outage turns into a
nightly failure for every volume whose backup takes longer to delete than the gap before its next
turn. This happened after the Garage-full outage of 2026-09-29: the 09-29 failures of
`vlsingle-victorialogs` and `vmsingle-vmsingle` were deleted from 02:31 and 02:41 on 09-30, and the
backups of those volumes at 02:36 and 02:44 failed on the lock. A 12-hour TTL moves the cleanup to
about 14:00-15:30, away from every backup cron (02:00, 02:30, 03:15). Keep it away from any multiple
of 24 hours.

To see who holds the lock, search the instance-manager log for `contains locks`; it lists every
lock on the backup volume with its type and `serverTime`.
