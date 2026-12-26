# Wiring a secret, level by level

Contents: [the six levels](#the-six-levels) · [into a pod](#into-a-pod) · [into a Forgejo workflow](#into-a-forgejo-workflow) · [short-lived](#short-lived) · [rotate](#rotate) · [examples and runbooks](#examples-and-runbooks)

Paths are in [homelab-cluster](https://forgejo.webgrip.dev/webgrip/homelab-cluster), checked in
December 2026. Open the example before you copy its shape; the manifest wins over this page.

## The six levels

| Level | Holds | Written by | Read by |
| --- | --- | --- | --- |
| L0 floor | `bootstrap/sops-age`, `talos/talsecret`, `kubernetes/components/sops/cluster-secrets`, the unseal key in Secret `security/openbao-keys` | a person, by ADR | Flux, Talos, the unsealer |
| L1 vault (OpenBao) | every given value, keys that already encrypt data, the engines | a person over OIDC and MFA, or a roller through a `PushSecret` | External Secrets, bridges, people |
| L2 cluster | Kubernetes Secrets; random values are born here | External Secrets | pods. Survives a vault outage |
| L3 bridge | copies in Forgejo Actions and Cloudflare Workers | a CronJob, hourly, checked against the provider | the platform |
| L4 short-lived | nothing at rest | the vault, per request | the job that asked, until it expires |
| L5 person | a shell export | that person, from L1 | that shell |

## Into a pod

**Random value:** `dataFrom.sourceRef.generatorRef` to the `ClusterGenerator` `password-generator`
(`-16` or `-32` for an exact length), `refreshInterval: "0"`, `target.deletionPolicy: Retain`.

**Value from the vault:**

1. `secretStoreRef: {kind: SecretStore, name: openbao}` and `target.creationPolicy: Owner`.
   `remoteRef.key` leaves out the mount: `<provider>/<purpose>`. Name keys as the consumer reads them.
2. Run `mise exec -- python3 scripts/eso_grants.py --write`. Each namespace reads only the paths its own
   manifests name, so a new path needs a grant.
3. Read the new lines in `eso-grants.txt`. A path that another namespace also reads is a shared
   credential; say why in the pull request.
4. Commit the manifest and both generated files together.

A `ClusterSecretStore` for OpenBao no longer exists and the gate refuses it.

Put `reloader.stakater.com/auto: "true"` on a consumer whose secret rotates. Leave it off a workload
whose secret encrypts stored data.

## Into a Forgejo workflow

1. `ExternalSecret/forgejo-<provider>` in namespace `forgejo`.
2. An `env` entry and a `put_repo_secret "<repo>" <NAME> "$<NAME>"` block in
   `forgejo-actions-secrets.cronjob.yaml`, with a `curl` that proves the provider accepts the value. If
   the provider has nothing to check against, write that in the block.
3. The workflow reads `${{ secrets.<NAME> }}` in a job's `env`. The template is in the L3 runbook.

- **Scope:** one repository. Organisation-wide only with the reason in the block. A repository secret wins
  over an organisation secret with the same name.
- **Name:** `<PROVIDER>_<PURPOSE>`. Forgejo refuses the prefixes `FORGEJO_`, `GITHUB_` and `GITEA_`.
- **Reusable workflow:** pass each secret from the calling job. Forgejo's parser rejects
  `workflow_call: secrets:`, and we do not use `secrets: inherit`.
- **Did it arrive?** Values cannot be read back. The bridge logs `PUT ... 201` or `204`.

A Cloudflare Worker gets its own bridge CronJob in the shape of `counterscale-worker-secrets`.

## Short-lived

| Need | How |
| --- | --- |
| A database login | an `ExternalSecret` on the `SecretStore` `openbao-db`, path `database/creds/<role>` |
| A release job that signs | a JWT role at `auth/forgejo` in `openbao/bootstrap/config.sh`, limited by `bound_claims.repository` |
| A forge token for an agent run | a lease from the platform that starts the run, never a stored token |

## Rotate

- **Given value:** a person stores the new value at the same vault path. The copies follow within the
  hour. Revoke the old one at the provider after the consumers work.
- **Random value:** `refreshInterval: "0"` means it is made once. A changed length or character set does
  nothing to the Secret that exists. Rename the `ExternalSecret` and its target, or delete the Secret.
  Then follow every copy: the `PushSecret` to the vault, `ExternalSecret`s that read it, the restart,
  and any app or identity provider that stored the old value.
- **Key that encrypts stored data:** do not regenerate. Follow the rotation runbook.
- **Leaked:** revoke at the provider first, then store the new value. For more than one secret, use the
  break-glass runbook. Rewriting git history does not undo a leak.

## Examples and runbooks

| Shape | Path |
| --- | --- |
| Generator, several keys, exact lengths | `kubernetes/apps/harbor/harbor/app/harbor-admin.externalsecret.yaml` |
| Vault value for the bridge | `kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-deploy.externalsecret.yaml` |
| Bridge block for one repository | `BREVO_API_KEY` in `forgejo-actions-secrets.cronjob.yaml`, same folder |
| Roller that writes back to the vault | `cloudflare-deploy-rolled.pushsecret.yaml`, same folder |
| Worker bridge | `counterscale-worker-secrets.cronjob.yaml`, same folder |
| Signing role | `cosign-signer` in `kubernetes/apps/security/openbao/bootstrap/config.sh` |
| Commands for people | `bao-login`, `secret-set`, `secret-env` in `justfile` |

Runbooks, under `docs/techdocs/docs/runbooks/`: `secrets-level-0-floor.md`, `secrets-level-1-vault.md`,
`secrets-level-2-cluster.md`, `secrets-level-3-bridge.md`, `secrets-level-4-short-lived.md`,
`secrets-level-5-person.md`, `external-secrets.md`, `external-secrets-per-namespace.md`,
`secret-rotation.md`, `secret-break-glass.md`, `openbao-restore.md`.
