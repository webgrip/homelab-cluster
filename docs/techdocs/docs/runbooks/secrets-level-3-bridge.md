# Runbook: Secrets level 3 — bridges

**Status:** active · **Scope:** copies of L1 values in stores that cannot pull from the vault:
Forgejo Actions secrets, Cloudflare Worker secrets · **Model:**
[ADR-0055](../adr/adr-0055-one-secrets-model-six-levels.md) · **Engine notes:**
[forgejo-actions-engine](../general/forgejo-actions-engine.md)

> A bridge is a CronJob that reads an L2 copy of an L1 value and PUTs it into a platform on a
> timer, validates it against the provider, and fails loud when the provider rejects it. It
> never holds an original, so a rotation is a vault write and an hour of patience.

## The bridges

| CronJob | Namespace, schedule | From | To | Alert |
| --- | --- | --- | --- | --- |
| [`forgejo-actions-secrets`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/forgejo-actions-secrets.cronjob.yaml) | `forgejo`, hourly at :23 | `forgejo-*` ExternalSecrets in the same namespace | Forgejo org and repo Actions secrets and variables | `ForgejoActionsSecretsReconcileStale` |
| [`counterscale-worker-secrets`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/counterscale-worker-secrets.cronjob.yaml) | `forgejo`, hourly | `counterscale-worker`, `counterscale-jwt` | Cloudflare Worker runtime secrets | same family |
| [`vinted-pipeline-worker-secret`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/vinted-pipeline-worker-secret.cronjob.yaml) | `forgejo`, hourly at :53 | `vinted-pipeline-worker`, the LiteLLM key `vinted-pipeline` | `LITELLM_SLEUTEL` on the Cloudflare Worker `kleding` | `KubeJobFailed` |
| [`vinted-pipeline-staging-worker-secret`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/vinted-pipeline-staging-worker-secret.cronjob.yaml) | `forgejo`, hourly at :56 | `vinted-pipeline-staging-worker`, the LiteLLM key `vinted-pipeline-staging` | `LITELLM_SLEUTEL` on the Cloudflare Worker `kleding-staging` | `KubeJobFailed` |
| [`cloudflare-token-roller`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-token-roller.cronjob.yaml) | `forgejo`, monthly | the manager token | a rolled deploy token value, pushed back to L1 by PushSecret | fails loud on API error |

## Add a repo-scoped Forgejo Actions secret

Repo-scoped is the default. Org-wide is for values every release-path workflow needs
(`HARBOR_ROBOT_*`, `WEBGRIP_CI_TOKEN`, `DT_API_KEY`) and the block says why.

1. **L1:** a person seeds `secret/<provider>/<purpose>` with key `<PROVIDER>_<PURPOSE>`
   ([L1](secrets-level-1-vault.md)). Until then every step below is fail-soft: the
   ExternalSecret reports `SecretSyncedError` and the bridge logs "not present yet; skipping".
2. **L2:** add `kubernetes/apps/forgejo/forgejo-actions-secrets/app/forgejo-<provider>.externalsecret.yaml`
   reading that path into Secret `forgejo-<provider>`, and list it in the directory's
   `kustomization.yaml`. Template: `forgejo-brevo.externalsecret.yaml` in the same directory.
3. **Bridge:** in the CronJob, add an `env` entry with `secretKeyRef: {name: forgejo-<provider>,
   key: <NAME>, optional: true}` and, where the target repo is a fixed fact, a plain `value`
   env for the repo name. Then a block before the final reconcile line:

   ```sh
   if [ -n "${<NAME>:-}" ]; then
     put_repo_secret "${<REPO_ENV>}" <NAME> "$<NAME>" || rc=1
     _code="$(curl -sS -o /dev/null -w '%{http_code}' -H "<auth header>" <provider verify url>)" || _code=000
     if [ "$_code" != "200" ]; then
       echo "[forgejo-actions-secrets] ERROR: <NAME> rejected by <provider> (HTTP ${_code}); rotate at OpenBao secret/<provider>/<purpose>"
       rc=1
     else
       echo "[forgejo-actions-secrets] <NAME> valid"
     fi
   else
     echo "[forgejo-actions-secrets] <provider> key not present yet; skipping (seed OpenBao secret/<provider>/<purpose>)"
   fi
   ```

   The verify call is not optional. A provider without a verify endpoint is written down in the
   block as such, so a reviewer sees which tokens fail only at use.
4. **Validate and ship:** `./scripts/run-flux-local-test.sh`, commit, push. The next :23 tick
   publishes; or a person runs the job now:
   `kubectl create job --from=cronjob/forgejo-actions-secrets forgejo-actions-secrets-now -n forgejo`.
5. **Consume:** in the repo's workflow, `${{ secrets.<NAME> }}` in a job's `env`, passed to a
   reusable workflow from the calling job. `workflow_call: secrets:` is rejected by Forgejo's
   parser.

The first instance of this recipe is `BREVO_API_KEY` for `twente.dev`: `secret/brevo/twente-dev`,
`forgejo-brevo`, verified against `GET https://api.brevo.com/v3/account`.

## A Cloudflare Worker secret

[`cloudflare-worker-secret.sh`](../../../../kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-worker-secret.sh)
keeps one secret on one Worker current. For another Worker, copy the ExternalSecret and the CronJob of
`vinted-pipeline-worker-secret` and set `WORKER_NAME`, `SECRET_NAME` and `SECRET_VALUE`.

- **It writes only when the value changed.** Every write to a Worker's secrets deploys a new version of
  the Worker, and a rollback reaches only the 100 newest versions. Cloudflare lists secrets by name and
  never returns a value, so the script stores a second secret named after the first 12 characters of the
  value's SHA-256 (`LITELLM_SLEUTEL_SHA_...`) and compares names.
- **It waits, and does not fail,** while the value is not in the cluster or the Worker is not deployed
  (Cloudflare error 10007). Any other refusal fails the Job.
- **It does not verify the LiteLLM key,** because LiteLLM admits no traffic from `forgejo`. The Job
  `litellm-key-register-vinted-pipeline` looks the key up in LiteLLM, and the app's page
  `/api/toegang` calls LiteLLM with it.

`sh scripts/test-cloudflare-worker-secret.sh` runs the script against a fake Cloudflare. To publish
without waiting for the hour:
`kubectl create job --from=cronjob/vinted-pipeline-worker-secret vinted-pipeline-worker-secret-now -n forgejo`.

## The Open VSX publish token (retired)

Unfold's VS Code extension publishes to Open VSX from `unfold-hq/unfold` on GitHub through
Trusted Publishing: the release workflow proves its identity with GitHub OIDC, so there is no
long-lived `OVSX_PAT` to bridge. This bridge published one to Forgejo `webgrip/unfold` until
2026-11-16 and deletes that copy through `RETIRED_REPO_SECRETS`
([unfold-hq runbook](github-app-unfold-hq.md)). The ExternalSecret `forgejo-openvsx-publish`, its
ESO grant on `openvsx/unfold` and the `just openvsx-cred` recipe are gone. The value at
`secret/openvsx/unfold` stays in OpenBao until the owner deletes it.

## The Cloudflare Access client secret (retired)

This bridge published `AUTHENTIK_ACCESS_CLIENT_SECRET` to `webgrip/cloudflare` for an Authentik login
in front of `staging.twente.dev`. The Cloudflare side was never merged, and since 2026-12-29 staging
sites are public with a `noindex` header. The Authentik application, both ExternalSecrets, the PushSecret and
their grants on `cloudflare/access-oidc` are gone, and `RETIRED_REPO_SECRETS` deletes the copy in the
repository. The PushSecret had no `deletionPolicy`, so the value at `secret/cloudflare/access-oidc`
stays in OpenBao until the owner deletes it:

```sh
bao kv metadata delete -mount=secret cloudflare/access-oidc
```

## The Talos image robot

`webgrip/talos-kata-extension` publishes to the Harbor project `talos`, not `webgrip`, so it gets a
project robot of its own and repo-level `HARBOR_ROBOT_USER` / `HARBOR_ROBOT_TOKEN` that shadow the
org-level pair.

| Secret | Vault path | Secret name | Seed | Verify |
| --- | --- | --- | --- | --- |
| `HARBOR_ROBOT_*` (repo-level) | `secret/harbor/robot-talos` | `forgejo-harbor-robot-talos` | generated in the `harbor` namespace (`harbor-robot-talos`, generate-once) and set on `robot$talos+ci` by `harbor-proxy-config` | the Harbor token service must grant `push` on `talos/kata-containers` |

Harbor's token service answers `200` for any credential, a wrong one included, and returns an
anonymous token. The block therefore decodes the issued token and checks its `access` claim for
`push` rather than trusting the status code.

## Production cluster (`webgrip/unfold-cluster`)

`webgrip/unfold-cluster` builds and runs the production Talos cluster on Hetzner, so its
credentials reach production: the Hetzner API tokens, the OpenTofu state passphrase and bucket
keys, and the etcd backup keys and age identity. Forgejo hands
repository secrets to `pull_request` runs from same-repository branches, so any branch could add
a workflow and read them. They therefore move off this bridge to per-run OIDC reads through the
`ci-unfold-cluster` role ([level 4](secrets-level-4-short-lived.md#roles)), bound to `main` and
refusing pull requests.

| Vault path | Was published as | Now |
| --- | --- | --- |
| `secret/hetzner/unfold-tofu`, `unfold-cluster`, `unfold-vip` | `HCLOUD_TOKEN`, `HCLOUD_TOKEN_CLUSTER`, `HCLOUD_TOKEN_VIP` | OIDC read, `ci-unfold-cluster` |
| `secret/unfold-cluster/tofu-state` | `STATE_S3_ACCESS_KEY`, `STATE_S3_SECRET_KEY`, `STATE_PASSPHRASE` | OIDC read |
| `secret/unfold-cluster/etcd-backup` | `ETCD_BACKUP_*`, `ETCD_BACKUP_AGE_IDENTITY` | OIDC read |
| `secret/unfold-cluster/vars` | repository variables | stays on this bridge |

The bridge no longer publishes them. The five ExternalSecrets that fed them are gone, and
`RETIRED_REPO_SECRETS` lists the thirteen names, so every tick deletes them from the repository
and logs `already gone` once they are. The Hetzner token check that ran here
(`GET /v1/locations`) went with them: a revoked token now fails the workflow that reads it, not
the bridge.

## Each secret reaches only the repositories that use it

Forgejo hands an org-level secret to every job of every repository in the org, including
`pull_request` runs from any same-repository branch. A branch in an unrelated repository, or a
job on the production cluster's `unfold-ci` runner, could therefore read the npm, Cloudflare,
GHCR and Harbor credentials. The bridge publishes each credential as a **repository** secret
instead, only to the repositories listed for it in the CronJob's `SECRET_REPOS`
(`NAME=repo,repo`). `put_secret` refuses a name with no entry, so a new credential cannot fall
back to the whole org.

The list was taken from every workflow in the org, including the reusable workflows a
repository calls from `webgrip/workflows`. `TECHDOCS_S3_*` goes to `homelab-cluster` alone,
because the docs repositories get their own bucket-scoped pair from `DOCS_REPOS`, and
`HARBOR_ROBOT_*` leaves out `talos-kata-extension`, which has its own robot.

A repository that starts using one of these secrets needs its name added to that secret's
entry. Until then its workflow sees an empty value and fails at the step that uses it.

The org-level copies stay until every listed repository has run green on its repository
secret. They are then retired in a separate change.

## Naming

- Forgejo rejects the reserved prefixes `FORGEJO_`, `GITHUB_`, `GITEA_`; the bot token is
  published as `WEBGRIP_CI_TOKEN` for that reason.
- A repo-level secret shadows an org-level one of the same name. `TECHDOCS_S3_*` relies on
  that to give each docs repo a bucket-scoped key while the org keeps a read-only one.
- Non-secret configuration goes out as an org or repo **variable** (`put_var`), never as a
  secret, so a workflow can read it without masking.

## Rotate

Write the new value at L1 ([secret-rotation](secret-rotation.md)). The ExternalSecret refreshes
within an hour, the bridge re-publishes on its next tick, and the verify call proves the new
value works before any workflow uses it. To skip the wait: force-sync the ExternalSecret, then
run the job as in step 4.

## Revoke

Revoke at the provider first. The bridge's next tick fails its verify call, the alert fires,
and the log names the vault path to fix. Seed the replacement; the following tick clears it.
A revoked value that is still published is harmless: it no longer works anywhere.

## Verify

- The bridge log shows `created repo secret webgrip/<repo>/<NAME>` or `updated ...` and
  `<NAME> valid`.
- Forgejo, repository settings, Actions, Secrets lists `<NAME>`; the org settings do not.
- Values are write-only over the API; existence is the `PUT ... 201|204` line, never a read.
- `ForgejoActionsSecretsReconcileStale` is quiet in Alertmanager.

## Gotchas

- `secrets: inherit` is used nowhere in the estate; every secret crosses a `uses:` boundary
  explicitly, which is what makes repo scoping reviewable.
- A workflow in a repo that was never listed for a repo-scoped secret fails with an empty
  value. That is the contract, not a bug; add the repo to the block.
- The CronJob reads Secrets only from its own namespace, which is why the Cloudflare Worker
  bridge lives in `forgejo` beside its transport credential.

## See also

- [L4 short-lived](secrets-level-4-short-lived.md) — the direction that retires bridge rows.
- [workflows ADR-0004](https://forgejo.webgrip.dev/webgrip/workflows/src/branch/main/docs/adrs/0004-ci-bot-identity-and-forgejo-package-distribution.md) — the `CI_TOKEN` contract.
