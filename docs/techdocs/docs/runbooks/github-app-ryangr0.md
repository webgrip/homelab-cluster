# The ryangr0 GitHub App: Cloudflare deploy secrets for dusk-vesper

`ryangr0/dusk-vesper` is a private repository on a personal GitHub account. Its workflow deploys
Workers to the same Cloudflare account as twente.dev and webgrip.nl. The
[GitHub secrets bridge](github-app-unfold-hq.md#the-secrets-bridge) publishes the credentials
there, as it does for `unfold-hq/unfold`. The token roller replaces the deploy token every month,
so a secret set by hand on GitHub would stop working.

| Secret on `ryangr0/dusk-vesper` | Source in OpenBao |
| --- | --- |
| `CLOUDFLARE_API_TOKEN` | `cloudflare/deploy` `CLOUDFLARE_API_TOKEN` |
| `CLOUDFLARE_ACCOUNT_ID` | `cloudflare/deploy` `CLOUDFLARE_ACCOUNT_ID` |
| `SITE_PASSWORD` | `cloudflare/dusk-vesper-site` `SITE_PASSWORD` |

An App created for an organisation can only be installed on that organisation, so the personal
account needs an App of its own. It may write Actions secrets and nothing else. The repository's
rulesets and settings are not managed from here.

Until the App exists the bridge logs `app credentials absent`, exits 0 and touches nothing on
GitHub. The alert `GitHubAppRyangr0Pending` (info, no receiver) shows the same.

## Owner steps

1. Open <https://github.com/settings/apps/new>.
2. Fill in:
   - **GitHub App name:** `ryangr0-gitops` (any free name works; nothing reads it)
   - **Homepage URL:** `https://github.com/Ryangr0`
   - **Webhook:** untick **Active**. Leave the URL empty.
   - **Repository permissions:** **Secrets:** Read and write. GitHub sets **Metadata:** Read-only
     itself. Every other permission: No access.
   - **Where can this GitHub App be installed?** Only on this account.
3. **Create GitHub App** and note the **App ID**. Under **Private keys**, **Generate a private
   key**. A `.pem` file downloads.
4. **Install App**, **Install**, **Only select repositories**, pick `dusk-vesper`, **Install**. The
   browser lands on `https://github.com/settings/installations/<number>`. That number is the
   **installation ID**.
5. Store the values, and a password for the site:

   ```bash
   mise exec -- just bao-login
   export BAO_ADDR="$(mise exec -- just bao-addr)"
   mise exec -- bao kv put secret/github/ryangr0-app \
     app_id=<App ID> installation_id=<installation ID> private_key=@<path to the .pem>
   mise exec -- bao kv put secret/cloudflare/dusk-vesper-site SITE_PASSWORD="$(openssl rand -hex 16)"
   mise exec -- bao kv get -field=SITE_PASSWORD secret/cloudflare/dusk-vesper-site
   ```

   The last command shows the password once, to put in a password manager. The site refuses to
   serve anything with a password shorter than 20 characters.
6. Delete the `.pem` from your machine.

The bridge publishes at the next :41. To run it now:

```bash
mise exec -- kubectl -n github-secrets-bridge create job --from=cronjob/github-secrets-bridge github-secrets-bridge-dusk-vesper
mise exec -- kubectl -n github-secrets-bridge logs job/github-secrets-bridge-dusk-vesper
```

Expect three lines `ryangr0/dusk-vesper/<NAME> written (absent on GitHub)`.

## Rotate

- **Site password:** `bao kv put secret/cloudflare/dusk-vesper-site SITE_PASSWORD=<new>`, wait for
  the bridge, then deploy each stage again. Everyone has to sign in again, OBS included.
- **App key:** as in [the ploeg-hq runbook](github-app-ploeg-hq.md#rotate-the-app-key), with
  `secret/github/ryangr0-app`.
