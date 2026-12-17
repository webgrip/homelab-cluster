# The ploeg-hq GitHub App: rulesets and settings from git

One mechanism in this repository owns the GitHub side of the delivery chain
([inventory](../general/delivery-chain-external-state.md) items G1–G4, G6). It authenticates as
the GitHub App `ploeg-hq-gitops`, installed on `ploeg-hq/ploeg` only. Creating and installing
that App is the one step git cannot do (GitHub has no API for it).

| Mechanism | Path | Owns | Runs |
| --- | --- | --- | --- |
| GitHub module | model: entry `ploeg-hq/ploeg` in `kubernetes/apps/repo-config/repo-config/model/repos.yaml` plus the `github` block of the `baseline` profile; module: `kubernetes/apps/repo-config/repo-config/tofu-github/`; object: `kubernetes/apps/github-config/ploeg-hq/` (namespace `github-config`, `vars.github_owner: ploeg-hq`) | the three rulesets, repository settings, default branch, Actions permissions, the `RELEASE_CONSUMERS` variable | tofu-controller `Terraform/ploeg-hq`, hourly, `approvePlan: auto` |

No secret value enters tofu state: the module owns shape, not values (repo-config RFC §8.1). It
reads the App key through an ephemeral OpenBao read, and `github-config` holds no Secret but the
runner's state and plan.

The Actions secrets of `ploeg-hq/ploeg` live on GitHub only. Nothing in this cluster writes them
since 2026-12-17, when the GitHub secrets bridge was removed: the owner sets and rotates them with
`gh secret set` ([Actions secrets](#actions-secrets)).

## One model for both forges (since 2026-10-24)

GitHub repositories are entries in the same repo-config model as the Forgejo ones
([ADR-0078](../adr/adr-0078-one-release-recipe-four-kinds.md), VIK-2320). An entry's key is
`<owner>/<name>` and it carries `forge: github` and names no profile; `baseline`'s `github.settings` block supplies the
defaults and the entry adds `default_branch`, `rulesets` and `release_consumers`. The module
`tofu-github` serves one GitHub owner per Terraform object, chosen by the `github_owner` variable;
the owner's App key path is `github.owners.<owner>.app_secret_path` in `repos.yaml`, and the
OpenBao role is `github-config-<owner>`. `moved` blocks in `tofu-github/moved.tf` carry the
state of the old single-repository module over, so the switch planned no change: proven on
2026-10-24 with a local plan on state imported from the live repository
(`Plan: 0 to add, 0 to change, 0 to destroy`, eight moves). The `webgrip` owner has its own
object and App: [github-app-webgrip](github-app-webgrip.md).

## State until the App exists

| Piece | What it does without the App | What you see |
| --- | --- | --- |
| `Terraform/ploeg-hq` | `spec.suspend: true`: no runner pod, no plan | `kubectl -n github-config get terraform` shows it suspended |

Why suspended rather than a failing plan: without the key the ephemeral read fails with the
provider's bare `Vault response was nil`, the runner would be recreated every retry, and the
first plan has to be read and approved in git anyway. Suspension says the same thing plainly and
costs nothing. `GitHubConfigPloegHqNotReady` fires when the object has not been Ready for three
hours, so do not leave it unsuspended without the key.

## Owner steps (the one UI step)

1. Open <https://github.com/organizations/ploeg-hq/settings/apps/new>.
2. Fill in:
   - **GitHub App name:** `ploeg-hq-gitops` (any free name works; nothing reads it)
   - **Homepage URL:** `https://github.com/ploeg-hq/ploeg`
   - **Webhook:** untick **Active**. Leave the URL empty.
   - **Repository permissions:**
     - **Administration:** Read and write (rulesets, repository settings, Actions permissions)
     - **Secrets:** Read and write
     - **Variables:** Read and write
     - **Metadata:** Read-only (GitHub sets this itself)
     - every other repository permission: No access
   - **Organization permissions** and **Account permissions:** No access for all.
   - **Where can this GitHub App be installed?** Only on this account.
3. Click **Create GitHub App**. On the page that opens, note the **App ID** (a number).
4. Scroll to **Private keys**, click **Generate a private key**. A `.pem` file downloads.
5. In the left menu click **Install App**, then **Install** next to `ploeg-hq`. Choose
   **Only select repositories**, pick `ploeg-hq/ploeg`, click **Install**.
6. The browser lands on `https://github.com/organizations/ploeg-hq/settings/installations/<number>`.
   That number is the **installation ID**.
7. Store the three values in OpenBao:

   ```bash
   mise exec -- just bao-login
   export BAO_ADDR="$(mise exec -- just bao-addr)"
   mise exec -- bao kv put secret/github/ploeg-hq-app \
     app_id=<App ID> installation_id=<installation ID> private_key=@<path to the .pem>
   ```

8. Delete the downloaded `.pem` from your machine. OpenBao and its snapshots hold the copy.

That is all the owner has to do. The rest can be done by an agent.

## After the key is stored

1. **Module, plan only.** Remove `suspend: true` from
   `kubernetes/apps/github-config/ploeg-hq/app/terraform.yaml`, commit, push. Read the plan:

   ```bash
   mise exec -- kubectl -n github-config get terraform ploeg-hq -o jsonpath='{.status.plan.pending}'
   mise exec -- kubectl -n github-config get cm tfplan-default-ploeg-hq -o jsonpath='{.data.tfplan}'
   ```

   It must read **Plan: 7 to import, 0 to add, 0 to change, 0 to destroy.** This was proven on
   2026-10-18 with a read-only local plan against the live repository. Any change line means the
   model or GitHub drifted; resolve it in the model before approving.
2. **Approve.** Set `spec.approvePlan` to the pending plan id, commit, push. After that apply, set
   `approvePlan: auto` (as the [access plane](access-plane.md) does), so drift is corrected hourly.

## Switching Ploeg → Unfold bumps to the producer (D5)

Today Unfold's Renovate Ploeg group is the single writer of Unfold's Ploeg pin (unfold#437
interim). The producer path (ploeg#173 reads `RELEASE_CONSUMERS` and uses
`RELEASE_CONSUMER_TOKEN_FORGEJO`) must not run at the same time, or two writers race on the same
pin. The model holds the variable as the `release_consumers` field of the `ploeg-hq/ploeg` entry; absent means
unmanaged. Switch in this order,
with no Ploeg release in flight:

1. Confirm `RELEASE_CONSUMER_TOKEN_FORGEJO` exists and the module applies with
   `approvePlan: auto`.
2. Add `release_consumers` to the `ploeg-hq/ploeg` entry in `repos.yaml`, commit, push. The next plan
   shows `1 to add` (`github_actions_variable.release_consumers["ploeg-hq/ploeg"]`); once
   applied, `gh api repos/ploeg-hq/ploeg/actions/variables/RELEASE_CONSUMERS` returns it. Nothing
   reads it yet, so this step alone changes no behaviour.
3. Revert unfold#437 so Renovate stops bumping Ploeg in Unfold.
4. Merge ploeg#173. From the next Ploeg release the producer opens the Unfold PR.

Between steps 3 and 4 a release would get no bump at all (a gap, not a race); do them back to
back. To roll back, revert ploeg#173 first, then restore unfold#437, then remove the `release_consumers` field.

## The Renovate App

Renovate on `ploeg-hq/ploeg` authenticates as a second App, `ploeg-hq-renovate`, not as
`ploeg-hq-gitops`. Renovate needs to push branches, edit workflow files and merge pull requests.
`ploeg-hq-gitops` holds Administration, which can edit or delete the rulesets that require
`verify`. On one App, whoever holds that key could both switch off the required check and merge
code past it. With two Apps they cannot: a leaked Renovate key can only open and merge pull
requests that still need a green `verify`, and a leaked config key cannot push code. The PRs also
show a bot name of their own (`<app name>[bot]`), apart from the config bot.

Renovate for `ploeg-hq/ploeg` runs in that repository's own GitHub Actions since 2026-12-17:
[`.github/workflows/renovate.yml`](https://github.com/ploeg-hq/ploeg/blob/development/.github/workflows/renovate.yml)
runs every 30 minutes, mints an installation token of `ploeg-hq-renovate` scoped to `ploeg` from
the repository secrets `RENOVATE_APP_ID` and `RENOVATE_APP_PRIVATE_KEY`, and reads its runner
settings from `.github/renovate-runner.json`. This cluster no longer runs a token minter, a
RenovateJob or a global config for it.

The App's key stays in OpenBao at `secret/github/ploeg-hq-renovate-app`, so the owner can copy
it to GitHub. Run this from a shell logged in to both OpenBao and `gh`; the values go from one to
the other without being printed:

```bash
mise exec -- just bao-login
export BAO_ADDR="$(mise exec -- just bao-addr)"
mise exec -- bao kv get -field=app_id secret/github/ploeg-hq-renovate-app \
  | gh secret set RENOVATE_APP_ID --repo ploeg-hq/ploeg
mise exec -- bao kv get -field=private_key secret/github/ploeg-hq-renovate-app \
  | gh secret set RENOVATE_APP_PRIVATE_KEY --repo ploeg-hq/ploeg
```

To rotate it, generate a new private key on the App's settings page, pipe the `.pem` into
`gh secret set RENOVATE_APP_PRIVATE_KEY --repo ploeg-hq/ploeg`, check that the next Renovate run
is green, then delete the old key on the App's page and the `.pem` from your machine.

The App needs these repository permissions and nothing else: Contents, Pull requests, Issues
(the Dependency Dashboard issue) and Workflows (pinned Actions bumps in `.github/workflows/`) read
and write; Checks, Commit statuses, Dependabot alerts and Metadata read-only. No webhook,
installed on `ploeg-hq/ploeg` only.

## Rotate the App key

1. On the App's settings page, **Generate a private key** (the old one keeps working).
2. `mise exec -- bao kv patch secret/github/ploeg-hq-app private_key=@<new .pem>`
3. Check that the next module plan succeeds; it reads the new key.
4. Delete the old key on the App's settings page, and the `.pem` from your machine.

## Actions secrets

These Actions secrets on `ploeg-hq/ploeg` are set by the owner with `gh secret set`. This
cluster writes none of them.

| Secret | Value | Read by |
| --- | --- | --- |
| `RENOVATE_APP_ID`, `RENOVATE_APP_PRIVATE_KEY` | the `ploeg-hq-renovate` App, OpenBao `secret/github/ploeg-hq-renovate-app` | the Renovate and agent image pins workflows |
| `RELEASE_CONSUMER_GITHUB_APP_ID`, `RELEASE_CONSUMER_GITHUB_APP_PRIVATE_KEY` | the `unfold-hq-bot` App, OpenBao `secret/github/unfold-hq-bot-app` ([unfold-hq runbook](github-app-unfold-hq.md#actions-secrets)) | the release-consumers workflow |

Until 2026-12-17 the GitHub secrets bridge (`kubernetes/apps/github-secrets-bridge/`) published
the `RELEASE_CONSUMER_GITHUB_APP_*` pair hourly. It was removed with the cluster's Renovate for
this organisation; the values it published stay on GitHub. Its first target,
`RELEASE_CONSUMER_TOKEN_FORGEJO`, was removed on 2026-11-16 when Ploeg's release consumer became
GitHub-only.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `GitHubConfigPloegHqNotReady` | no `secret/github/ploeg-hq-app`, one of its three keys empty, or the App lost its installation | owner steps above |
| the tf-runner cannot read `secret/github/ploeg-hq-app` | policy or role `github-config-ploeg-hq` missing | check `config.sh` in `security/openbao/bootstrap` ran (`openbao-config` CronJob) |
| GitHub answers the tf-runner with 401 | App key revoked or wrong `app_id` | rotate the key, check the App ID |
| GitHub answers the tf-runner with 404 on the repository | App uninstalled, or `ploeg` not in the installation | reinstall on `ploeg-hq/ploeg` |
| plan shows changes on a ruleset | someone edited it in the GitHub UI | decide which is right; change the model or let apply restore it |
| runner cannot download providers | FQDN egress policy misses a GitHub download host | add it to `github-config-ploeg-hq-runner-egress` |
| the Renovate workflow fails at minting the token | `RENOVATE_APP_ID` or `RENOVATE_APP_PRIVATE_KEY` missing on the repository, or the App lacks a permission | [Renovate App](#the-renovate-app) |
