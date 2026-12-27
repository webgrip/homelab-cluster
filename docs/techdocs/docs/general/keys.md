# Keys

Made with `wellhead inventory -o markdown`. To change an entry, change the annotations of its ExternalSecret.

## Entered by a person

### `alertmanager/healthchecks`

- Fields: `ping_url`
- Where to get it: Two fields from two paths: alertmanager_token from secret/ntfy/auth (written by just ntfy-auth-cred) and ping_url from secret/alertmanager/healthchecks, the push URL of the homelab's dead-man monitor on uptime.webgrip.dev (uptime-kuma, a Push monitor).
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/general/observability.md
- Renew: `wellhead seed --rotate NAMESPACE/vmalertmanager-config`
- Store: `SecretStore/openbao`
- ExternalSecret: `vmalertmanager-config` in `kubernetes/apps/observability/victoria-metrics/app/vmalertmanager-config.externalsecret.yaml`

### `anthropic/claude-runner`

- Fields: `SELF_HOSTED_RUNNER_ENVIRONMENT_SECRET`
- Where to get it: The self-hosted Claude environment key for the environment unfold-spike in the WebGrip Team org, from the claude.ai admin page (shown once, valid 365 days).
- Lifetime: 365d
- Renew: `wellhead seed --rotate NAMESPACE/claude-runner-environment`
- Store: `SecretStore/openbao`
- ExternalSecret: `claude-runner-environment` in `kubernetes/apps/ploeg/ploeg/app/claude-runner/externalsecret.yaml`

### `backup/homelab-etcd`

- Fields: `AGE_X25519_PUBLIC_KEY`, `AGE_DRILL_IDENTITY`
- Where to get it: The write-only key homelab-etcd-writer on the off-site Garage (s3/homelab-etcd-writer, made by a person with garage key create on garage-fsn1) and the age public key from secret/backup/homelab-etcd, which the homelab-etcd-age-keygen Job writes.
- Where to get it: The read-only key backup-verify on the off-site Garage (s3/backup-verify-offsite, made by a person with garage key create on garage-fsn1) and the drill age identity from secret/backup/homelab-etcd, which the homelab-etcd-age-keygen Job writes.
- Renew: `wellhead seed --rotate NAMESPACE/etcd-backup-writer`
- Renew: `wellhead seed --rotate NAMESPACE/etcd-restore-drill`
- Store: `SecretStore/openbao`
- ExternalSecret: `etcd-backup-writer` in `kubernetes/apps/backup/etcd/app/externalsecrets.yaml`
- ExternalSecret: `etcd-restore-drill` in `kubernetes/apps/backup/etcd/app/externalsecrets.yaml`

### `clickup/unfold-oauth`

- Fields: `client_id`, `client_secret`
- Where to get it: Unfold's ClickUp OAuth app (ClickUp, Settings, Integrations, ClickUp API, Create an App), seeded with just secret-set clickup/unfold-oauth client_id and client_secret.
- Renew: `wellhead seed --rotate NAMESPACE/unfold-clickup-oauth`
- Store: `SecretStore/openbao`
- ExternalSecret: `unfold-clickup-oauth` in `kubernetes/apps/ploeg/unfold/app/unfold-clickup-oauth.externalsecret.yaml`

### `forgejo/ci-exporter`

- Fields: `token`
- Where to get it: A Forgejo access token for the CI exporter, made by a person in Forgejo (Settings, Applications) with read access to repositories and organisations only.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/general/forgejo-ci-telemetry.md
- Renew: `wellhead seed --rotate NAMESPACE/forgejo-ci-exporter-token`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo-ci-exporter-token` in `kubernetes/apps/observability/forgejo-ci-exporter/app/forgejo-ci-exporter-token.externalsecret.yaml`

### `geldzaken/actual`

- Fields: `sync_id`, `api_key`
- Where to get it: In Actual: Settings, API keys, a key with Allow bank sync using shared connections is api_key; the budget's Sync ID is sync_id. The optional fields budget_password, toegang_id, toegang_sleutel and koppelcode are added with bao kv patch, see the runbook geldzaken.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/geldzaken.md
- Renew: `wellhead seed --rotate NAMESPACE/geldzaken-actual`
- Store: `SecretStore/openbao`
- ExternalSecret: `geldzaken-actual` in `kubernetes/apps/geldzaken/geldzaken/app/actual.externalsecret.yaml`

### `google/litellm`

- Fields: `GEMINI_API_KEY`
- Where to get it: A Gemini API key from Google AI Studio (Get API key), in the project whose billing LiteLLM meters.
- Renew: `wellhead seed --rotate NAMESPACE/litellm-google`
- Store: `SecretStore/openbao`
- ExternalSecret: `litellm-google` in `kubernetes/apps/ai/litellm/app/litellm-google.externalsecret.yaml`

### `hetzner/litellm`

- Fields: `HETZNER_INFERENCE_API_KEY`
- Where to get it: A Hetzner inference API token, made by a person in the Hetzner Console (the inference project, Security, API tokens).
- Renew: `wellhead seed --rotate NAMESPACE/litellm-hetzner`
- Store: `SecretStore/openbao`
- ExternalSecret: `litellm-hetzner` in `kubernetes/apps/ai/litellm/app/litellm-hetzner.externalsecret.yaml`

### `hetzner/unfold-readonly`

- Fields: `HCLOUD_TOKEN`
- Where to get it: A read-only Hetzner Cloud API token of the Unfold project: Hetzner Console, the project, Security, API tokens, Read.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/hetzner-cloud-costs.md
- Renew: `wellhead seed --rotate NAMESPACE/hcloud-unfold-readonly`
- Store: `SecretStore/openbao`
- ExternalSecret: `hcloud-unfold-readonly` in `kubernetes/apps/observability/hcloud-cost-exporter/app/externalsecret.yaml`

### `litellm`

- Fields: `LITELLM_MASTER_KEY`, `ANTHROPIC_API_KEY`, `FIREWORKS_AI_API_KEY`
- Where to get it: LiteLLM's master key (an sk- value of your choice; it mints the virtual keys, so the key-register Jobs need the same one) and the upstream provider keys: ANTHROPIC_API_KEY from console.anthropic.com (API keys) and FIREWORKS_AI_API_KEY from the Fireworks AI console (API Keys). Real billing.
- Renew: `wellhead seed --rotate NAMESPACE/litellm-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `litellm-secret` in `kubernetes/apps/ai/litellm/app/litellm-secret.externalsecret.yaml`

### `ntfy/auth`

- Fields: `users`, `tokens`, `alertmanager_token`
- Where to get it: Written by just ntfy-auth-cred, which asks for the phone user's password and generates the rest (bcrypt hashes, the alertmanager token). Use that recipe rather than typing these fields.
- Where to get it: The alertmanager_token field of secret/ntfy/auth, written by just ntfy-auth-cred together with ntfy's users and tokens. Use that recipe.
- Where to get it: Two fields from two paths: alertmanager_token from secret/ntfy/auth (written by just ntfy-auth-cred) and ping_url from secret/alertmanager/healthchecks, the push URL of the homelab's dead-man monitor on uptime.webgrip.dev (uptime-kuma, a Push monitor).
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/general/observability.md
- Renew: `wellhead seed --rotate NAMESPACE/ntfy-auth`
- Renew: `wellhead seed --rotate NAMESPACE/unfold-alertmanager-ntfy`
- Store: `SecretStore/openbao`
- ExternalSecret: `ntfy-auth` in `kubernetes/apps/observability/ntfy/app/ntfy-auth.externalsecret.yaml`
- ExternalSecret: `unfold-alertmanager-ntfy` in `kubernetes/apps/observability/unfold/app/notifications/ntfy-token.externalsecret.yaml`
- ExternalSecret: `vmalertmanager-config` in `kubernetes/apps/observability/victoria-metrics/app/vmalertmanager-config.externalsecret.yaml`

### `openai/litellm`

- Fields: `OPENAI_API_KEY`
- Where to get it: An OpenAI API key from platform.openai.com (API keys), in the project whose usage LiteLLM meters.
- Renew: `wellhead seed --rotate NAMESPACE/litellm-openai`
- Store: `SecretStore/openbao`
- ExternalSecret: `litellm-openai` in `kubernetes/apps/ai/litellm/app/litellm-openai.externalsecret.yaml`

### `opnsense/wireguard-reconciler`

- Fields: `key`, `secret`
- Where to get it: An OPNsense API key and secret for the WireGuard reconciler (OPNsense, System, Access, Users, the reconciler user, API keys), written with bao kv put -mount=secret opnsense/wireguard-reconciler.
- Renew: `wellhead seed --rotate NAMESPACE/opnsense-wireguard-api`
- Store: `SecretStore/openbao`
- ExternalSecret: `opnsense-wireguard-api` in `kubernetes/apps/security/access-plane/app/wireguard/externalsecret.yaml`

### `ploeg/mcp-reader`

- Fields: `PLOEG_MCP_TOKEN`
- Where to get it: The bearer token of ploeg-mcp's read-only operator consumer: any long random value, typed or left empty to generate. ploegd and ploeg-mcp both read it.
- Renew: `wellhead seed --rotate NAMESPACE/ploeg-mcp-reader`
- Store: `SecretStore/openbao`
- ExternalSecret: `ploeg-mcp-reader` in `kubernetes/apps/ploeg/ploeg/app/mcp-reader.externalsecret.yaml`

### `ploeg/unfold-publisher`

- Fields: `token`
- Where to get it: A Forgejo access token of the user unfold-publisher (write on twente.dev only), made in Forgejo as that user (Settings, Applications).
- Renew: `wellhead seed --rotate NAMESPACE/unfold-publisher`
- Store: `SecretStore/openbao`
- ExternalSecret: `unfold-publisher` in `kubernetes/apps/ploeg/unfold/app/unfold-publisher.externalsecret.yaml`

### `s3/backup-verify-offsite`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`
- Where to get it: The read-only key backup-verify on the off-site Garage (s3/backup-verify-offsite, made by a person with garage key create on garage-fsn1) and the drill age identity from secret/backup/homelab-etcd, which the homelab-etcd-age-keygen Job writes.
- Renew: `wellhead seed --rotate NAMESPACE/etcd-restore-drill`
- Store: `SecretStore/openbao`
- ExternalSecret: `etcd-restore-drill` in `kubernetes/apps/backup/etcd/app/externalsecrets.yaml`

### `s3/cnpg-backup`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`, `S3_BUCKET`
- Where to get it: CloudNativePG's backup key on the in-cluster Garage, rotated by a person with bao kv put secret/s3/cnpg-backup (runbook: backup-restore-drills).
- Renew: `wellhead seed --rotate NAMESPACE/cnpg-backup-s3`
- Store: `SecretStore/openbao`
- ExternalSecret: `cnpg-backup-s3` in `kubernetes/components/cnpg-backup/cnpg-backup-s3.externalsecret.yaml`

### `s3/cnpg-backup-offsite`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`, `S3_BUCKET`
- Where to get it: An access key of the off-site Garage at s3-offsite.webgrip.dev, made by a person with garage key create on garage-fsn1 and granted only on its bucket.
- Renew: `wellhead seed --rotate NAMESPACE/cnpg-backup-s3-offsite`
- Store: `SecretStore/openbao`
- ExternalSecret: `cnpg-backup-s3-offsite` in `kubernetes/components/cnpg-backup/cnpg-backup-s3-offsite.externalsecret.yaml`

### `s3/homelab-etcd-writer`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`, `S3_BUCKET`
- Where to get it: The write-only key homelab-etcd-writer on the off-site Garage (s3/homelab-etcd-writer, made by a person with garage key create on garage-fsn1) and the age public key from secret/backup/homelab-etcd, which the homelab-etcd-age-keygen Job writes.
- Renew: `wellhead seed --rotate NAMESPACE/etcd-backup-writer`
- Store: `SecretStore/openbao`
- ExternalSecret: `etcd-backup-writer` in `kubernetes/apps/backup/etcd/app/externalsecrets.yaml`

### `s3/ovh-unfold-audit`

- Fields: `S3_ENDPOINT`, `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`
- Where to get it: OVH Object Storage credentials for Unfold's audit checkpoint bucket: OVHcloud Control Panel, Public Cloud, Object Storage, S3 users, with the bucket's endpoint, name and region.
- Renew: `wellhead seed --rotate NAMESPACE/unfold-audit-checkpoints`
- Store: `SecretStore/openbao`
- ExternalSecret: `unfold-audit-checkpoints` in `kubernetes/apps/ploeg/unfold/app/unfold-audit-checkpoints.externalsecret.yaml`

### `secret/authentik/app`

- Fields: `AUTHENTIK_SECRET_KEY`, `AUTHENTIK_BOOTSTRAP_PASSWORD_HASH`, `AUTHENTIK_BOOTSTRAP_TOKEN`, `AUTHENTIK_BOOTSTRAP_EMAIL`
- Where to get it: Authentik's at-rest secret key and bootstrap login, written once and copied to OpenBao by the PushSecret authentik-secret. AUTHENTIK_SECRET_KEY encrypts Authentik's stored data and the bootstrap token feeds the openbao-config job: restore the values from OpenBao's history, never new ones.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/general/authentik.md
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `authentik/authentik-secret` in `kubernetes/apps/authentik/app/authentik-secret.externalsecret.yaml`

### `secret/backstage/app`

- Fields: `AUTH_GITHUB_CLIENT_ID`, `AUTH_GITHUB_CLIENT_SECRET`, `BACKEND_SECRET`, `GA_MEASUREMENT_ID`, `GITHUB_APP_CLIENT_ID`, `GITHUB_APP_CLIENT_SECRET`, `GITHUB_APP_ID`, `GITHUB_APP_PRIVATE_KEY`, `GITHUB_APP_WEBHOOK_SECRET`, `GITHUB_TOKEN`, `NEW_RELIC_REST_API_KEY`, `NEW_RELIC_USER_KEY`, `OPENAPI_AI_KEY`, `POSTGRES_DB`, `SENTRY_TOKEN`
- Where to get it: App secrets written once and copied to OpenBao by their PushSecret; they include an at-rest key the app encrypts its data with. Restore the values from OpenBao's history, never new ones. BACKEND_SECRET signs Backstage's tokens; the GitHub client id and secret belong to its GitHub OAuth app.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `backstage/backstage-secrets` in `kubernetes/apps/backstage/backstage/app/backstage-secrets.externalsecret.yaml`

### `secret/backstage/db`

- Fields: `username`, `password`
- Where to get it: A database login created by CloudNativePG at initdb and copied to OpenBao by its PushSecret; the database keeps the password, so restore the value from OpenBao's history rather than typing a new one.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `backstage/backstage-db-secret` in `kubernetes/apps/backstage/backstage/app/backstage-db-secret.externalsecret.yaml`

### `secret/backstage/oidc`

- Fields: `AUTH_OIDC_CLIENT_ID`, `AUTH_OIDC_CLIENT_SECRET`
- Where to get it: The OIDC client of Backstage in Authentik: the client id the access-plane broker registers and a client secret of your choice (leave it empty to generate). The broker reads both from here and configures Authentik with them, so a new value takes effect on its next run.
- Renew: `wellhead seed --rotate backstage/backstage-oidc-secrets`
- Store: `SecretStore/openbao`
- ExternalSecret: `backstage/backstage-oidc-secrets` in `kubernetes/apps/backstage/backstage/app/backstage-oidc-secrets.externalsecret.yaml`

### `secret/brevo/twente-dev`

- Fields: `BREVO_API_KEY`
- Where to get it: A Brevo API key for twente.dev's mail, made by a person in Brevo (SMTP and API, API keys).
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/adr/adr-0055-one-secrets-model-six-levels.md
- Renew: `wellhead seed --rotate forgejo/forgejo-brevo`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-brevo` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/forgejo-brevo.externalsecret.yaml`

### `secret/cert-manager/cloudflare`

- Fields: `api-token`
- Where to get it: A Cloudflare API token with Zone Read and DNS Edit on the zones cert-manager solves DNS-01 for, made by a person in the Cloudflare dashboard (My Profile, API Tokens).
- Renew: `wellhead seed --rotate cert-manager/cert-manager-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `cert-manager/cert-manager-secret` in `kubernetes/apps/cert-manager/cert-manager/app/cert-manager-secret.externalsecret.yaml`

### `secret/clickup/ploeg`

- Fields: `api_token`, `webhook_secret`
- Where to get it: api_token is a ClickUp personal API token of the Ploeg bot (ClickUp, Settings, Apps), written by just clickup-token; webhook_secret is written by just clickup-webhook, which registers the Workspace webhook and stores the secret ClickUp generates.
- Renew: `wellhead seed --rotate ploeg/ploeg-clickup`
- Store: `SecretStore/openbao`
- ExternalSecret: `ploeg/ploeg-clickup` in `kubernetes/apps/ploeg/ploeg/app/ploeg-clickup.externalsecret.yaml`

### `secret/cloudflare/deploy`

- Fields: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_DEPLOY_TOKEN_ID`
- Where to get it: Seeded once by just cloudflare-deploy-cred (a Cloudflare API token that may deploy Workers and Pages, its account id and token id); after that the token roller rotates it and the PushSecret cloudflare-deploy-rolled writes each new value here.
- Where to get it: CF_BEARER_TOKEN and CF_PASSWORD_HASH for the Counterscale Worker, written by a person with bao kv put secret/counterscale/worker (the forgejo-actions-secrets CronJob logs the exact command while they are missing); CLOUDFLARE_ACCOUNT_ID comes from secret/cloudflare/deploy.
- Renew: a controller does this after the first value
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-cloudflare-deploy` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-deploy.externalsecret.yaml`
- ExternalSecret: `forgejo/counterscale-worker` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/counterscale-worker.externalsecret.yaml`

### `secret/cloudflare/dns`

- Fields: `api-token`
- Where to get it: A Cloudflare API token with Zone Read and DNS Edit for external-dns, made by a person in the Cloudflare dashboard (My Profile, API Tokens) and written with bao kv patch secret/cloudflare/dns api-token=-.
- Renew: `wellhead seed --rotate network/cloudflare-dns-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `network/cloudflare-dns-secret` in `kubernetes/apps/network/cloudflare-dns/app/cloudflare-dns-secret.externalsecret.yaml`

### `secret/cloudflare/tofu`

- Fields: `CLOUDFLARE_TOFU_TOKEN`, `CLOUDFLARE_TOFU_TOKEN_ID`, `TOFU_STATE_ACCESS_KEY_ID`, `TOFU_STATE_SECRET_ACCESS_KEY`, `TOFU_ENCRYPTION_PASSPHRASE`
- Where to get it: Written by just cloudflare-tofu-cred: the Cloudflare API token and its id that OpenTofu manages the zones with, the S3 keys of its state bucket on the off-site Garage, and the state encryption passphrase.
- Renew: `wellhead seed --rotate forgejo/forgejo-cloudflare-tofu`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-cloudflare-tofu` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-tofu.externalsecret.yaml`

### `secret/cloudflare/token-manager`

- Fields: `CLOUDFLARE_MANAGER_TOKEN`
- Where to get it: A Cloudflare API token that may create and roll other API tokens (API Tokens Write), made by a person in the Cloudflare dashboard (My Profile, API Tokens) and written with just cloudflare-deploy-cred.
- Renew: `wellhead seed --rotate forgejo/forgejo-cloudflare-manager`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-cloudflare-manager` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/cloudflare-manager.externalsecret.yaml`

### `secret/cloudflare/tunnel`

- Fields: `TUNNEL_TOKEN`
- Where to get it: The connector token of the homelab's Cloudflare Tunnel: Cloudflare Zero Trust, Networks, Tunnels, the tunnel, Configure.
- Renew: `wellhead seed --rotate network/cloudflare-tunnel-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `network/cloudflare-tunnel-secret` in `kubernetes/apps/network/cloudflare-tunnel/app/cloudflare-tunnel-secret.externalsecret.yaml`

### `secret/codeberg/pages`

- Fields: `token`
- Where to get it: A Codeberg access token for publishing Pages, made by a person on codeberg.org (Settings, Applications) with write access to the pages repository.
- Renew: `wellhead seed --rotate forgejo/forgejo-codeberg`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-codeberg` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/codeberg-pages.externalsecret.yaml`

### `secret/counterscale/worker`

- Fields: `CF_BEARER_TOKEN`, `CF_PASSWORD_HASH`
- Where to get it: CF_BEARER_TOKEN and CF_PASSWORD_HASH for the Counterscale Worker, written by a person with bao kv put secret/counterscale/worker (the forgejo-actions-secrets CronJob logs the exact command while they are missing); CLOUDFLARE_ACCOUNT_ID comes from secret/cloudflare/deploy.
- Renew: `wellhead seed --rotate forgejo/counterscale-worker`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/counterscale-worker` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/counterscale-worker.externalsecret.yaml`

### `secret/dependency-track/api-key`

- Fields: `api-key`
- Where to get it: A Dependency-Track API key of the team the SBOM uploader acts as: Dependency-Track, Administration, Access Management, Teams, the team, API Keys. Seeded once from SOPS.
- Renew: `wellhead seed --rotate security/dependency-track-api-key`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/dependency-track-api-key` in `kubernetes/apps/security/dependency-track/app/sbom-uploader/dependency-track-api-key.externalsecret.yaml`

### `secret/dependency-track/db`

- Fields: `username`, `password`, `secret.key`
- Where to get it: A database login created by CloudNativePG at initdb and copied to OpenBao by its PushSecret; the database keeps the password, so restore the value from OpenBao's history rather than typing a new one. The app's secret.key encrypts stored data too.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `security/dependency-track-secret` in `kubernetes/apps/security/dependency-track/app/database/dependency-track-secret.externalsecret.yaml`

### `secret/flux/github-webhook`

- Fields: `token`
- Where to get it: The shared secret of the GitHub webhook that tells Flux to reconcile: any long random value, typed or left empty to generate, then set as the webhook's secret on GitHub.
- Renew: `wellhead seed --rotate flux-system/github-webhook-token-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `flux-system/github-webhook-token-secret` in `kubernetes/apps/flux-system/flux-instance/app/github-webhook-token-secret.externalsecret.yaml`

### `secret/flux/grafana-annotations`

- Fields: `token`
- Where to get it: A Grafana service account token with Annotations Write that Flux's notifications use, made in Grafana (Administration, Service accounts).
- Renew: `wellhead seed --rotate flux-system/grafana-annotations-token`
- Store: `SecretStore/openbao`
- ExternalSecret: `flux-system/grafana-annotations-token` in `kubernetes/apps/flux-system/flux-instance/app/grafana-annotations-token.externalsecret.yaml`

### `secret/forgejo/admin`

- Fields: `username`, `password`, `email`
- Where to get it: Forgejo's admin login, set at install and copied to OpenBao by the PushSecret forgejo-admin-secret. Forgejo keeps the password in its database: restore the value from OpenBao's history rather than typing a new one.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-admin-secret` in `kubernetes/apps/forgejo/forgejo/app/forgejo-admin-secret.externalsecret.yaml`

### `secret/forgejo/oidc`

- Fields: `key`, `secret`
- Where to get it: The OIDC client of Forgejo in Authentik: the client id the access-plane broker registers and a client secret of your choice (leave it empty to generate). The broker reads both from here and configures Authentik with them, so a new value takes effect on its next run.
- Renew: `wellhead seed --rotate forgejo/forgejo-oidc-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-oidc-secret` in `kubernetes/apps/forgejo/forgejo/app/forgejo-oidc-secret.externalsecret.yaml`

### `secret/forgejo/runner-scaler`

- Fields: `token`
- Where to get it: A Forgejo access token that KEDA uses to read pending Actions jobs, made by a person in Forgejo (Settings, Applications) with read access only.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/forgejo-runner.md
- Renew: `wellhead seed --rotate forgejo/forgejo-runner-scaler-token`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-runner-scaler-token` in `kubernetes/apps/forgejo/forgejo-runner/app/forgejo-runner-scaler-token.externalsecret.yaml`

### `secret/forgejo/s3-offsite`

- Fields: `MINIO_ACCESS_KEY_ID`, `MINIO_SECRET_ACCESS_KEY`
- Where to get it: An access key of the off-site Garage at s3-offsite.webgrip.dev with read and write on Forgejo's bucket, made by a person with garage key create on garage-fsn1.
- Renew: `wellhead seed --rotate forgejo/forgejo-s3-secret`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-s3-secret` in `kubernetes/apps/forgejo/forgejo/app/forgejo-s3-secret.externalsecret.yaml`

### `secret/freshrss/app`

- Fields: `FRESHRSS_ADMIN_EMAIL`, `FRESHRSS_ADMIN_PASSWORD`, `FRESHRSS_BASE_URL`, `FRESHRSS_DEFAULT_USER`, `FRESHRSS_EXTENSIONS_ARCHIVE_URL`, `FRESHRSS_EXTENSIONS_VERSION`, `POSTGRES_DB`, `POSTGRES_HOST`, `POSTGRES_PASSWORD`, `POSTGRES_SUPERUSER_PASSWORD`, `POSTGRES_USER`
- Where to get it: App secrets written once and copied to OpenBao by their PushSecret; they include an at-rest key the app encrypts its data with. Restore the values from OpenBao's history, never new ones. FreshRSS keeps its admin login in its own database.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `freshrss/freshrss-secrets` in `kubernetes/apps/freshrss/freshrss/app/freshrss-secrets.externalsecret.yaml`

### `secret/freshrss/db`

- Fields: `username`, `password`
- Where to get it: A database login created by CloudNativePG at initdb and copied to OpenBao by its PushSecret; the database keeps the password, so restore the value from OpenBao's history rather than typing a new one.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `freshrss/freshrss-db-secret` in `kubernetes/apps/freshrss/freshrss/app/freshrss-db-secret.externalsecret.yaml`

### `secret/gitea-mirror/app`

- Fields: `BETTER_AUTH_SECRET`, `ENCRYPTION_SECRET`
- Where to get it: gitea-mirror's secrets, written once and copied to OpenBao by the PushSecret gitea-mirror-secret: ENCRYPTION_SECRET encrypts the tokens it stores, BETTER_AUTH_SECRET signs its sessions. Restore the values from OpenBao's history, never new ones.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/gitea-mirror-secret` in `kubernetes/apps/forgejo/gitea-mirror/app/gitea-mirror-secret.externalsecret.yaml`

### `secret/github/ci-pat`

- Fields: `username`, `token`
- Where to get it: A GitHub personal access token of the CI account, made by a person on GitHub (Settings, Developer settings, Personal access tokens) with the scopes the mirrors and releases need.
- Renew: `wellhead seed --rotate forgejo/forgejo-github-pat`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-github-pat` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/github-pat.externalsecret.yaml`

### `secret/github/ploeg-hq-app`

- Purpose: The GitHub module and the GitHub secrets bridge sign in with it. Without it nothing in git reaches the rulesets, settings and Actions secrets of ploeg-hq/ploeg.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App ploeg-hq-gitops, installed on ploeg-hq/ploeg only: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-ploeg-hq.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/ploeg-hq-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/ploeg-hq-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/github/ploeg-hq-renovate-app`

- Purpose: The token minter for Renovate reads it. Without it ploeg-hq/ploeg gets no dependency or security updates.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App ploeg-hq-renovate, installed on ploeg-hq/ploeg only: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-ploeg-hq.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/ploeg-hq-renovate-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/ploeg-hq-renovate-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/github/ryangr0-app`

- Purpose: The GitHub secrets bridge writes the deploy secrets of ryangr0/dusk-vesper with it. Without it that site cannot deploy after the monthly token rotation.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App ryangr0-gitops, installed on ryangr0/dusk-vesper only: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-ryangr0.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/ryangr0-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/ryangr0-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/github/unfold-hq-app`

- Purpose: The GitHub module and the GitHub secrets bridge sign in with it. Without it nothing in git reaches the rulesets, settings and Cloudflare secrets of unfold-hq/unfold.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App unfold-hq-gitops, installed on unfold-hq/unfold only: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-unfold-hq.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/unfold-hq-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/unfold-hq-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/github/unfold-hq-bot-app`

- Purpose: Renovate on unfold-hq/unfold and the release job of ploeg-hq/ploeg sign in with it. Without it neither can open a pull request there.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App unfold-hq-bot, installed on unfold-hq/unfold only: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-unfold-hq.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/unfold-hq-bot-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/unfold-hq-bot-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/github/unfold-hq-ploeg-app`

- Fields: `app_id`, `private_key`, `webhook_secret`
- Where to get it: The GitHub App unfold-hq-ploeg on the unfold-hq organisation, installed on unfold-hq/unfold only: app_id and installation_id from its settings and installation pages, private_key a key generated on its settings page, webhook_secret the value entered as its webhook secret. Stored by the owner with bao kv put, see the runbook github-app-unfold-hq.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-unfold-hq.md
- Renew: `wellhead seed --rotate ploeg/unfold-hq-ploeg-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `ploeg/unfold-hq-ploeg-app` in `kubernetes/apps/ploeg/ploeg/app/unfold-hq-ploeg-app.externalsecret.yaml`

### `secret/github/webgrip-app`

- Purpose: The GitHub module archives repositories with it and the mirror job copies releases and registers deploy keys. Without it the GitHub mirrors go stale.
- Fields: `app_id`, `installation_id`, `private_key`
- Where to get it: GitHub, settings of the App webgrip-gitops, installed on the mirror repositories the runbook lists: app_id is the App ID, installation_id the number at the end of the installation's URL, private_key a key generated under Private keys.
- Docs: https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/runbooks/github-app-webgrip.md
- Renew: `wellhead seed --rotate -f kubernetes/apps/security/openbao/keys/github-apps.yaml --mount openbao=secret security/webgrip-app`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/webgrip-app` in `kubernetes/apps/security/openbao/keys/github-apps.yaml`, not applied to a cluster

### `secret/grafana/admin`

- Fields: `admin-user`, `admin-password`
- Where to get it: Grafana's admin login, kept in Grafana's own database since its first start and copied to OpenBao by the PushSecret grafana-admin. A new value here does not change Grafana's password: restore the value from OpenBao's history instead.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `observability/grafana-admin` in `kubernetes/apps/observability/grafana/app/grafana-admin.externalsecret.yaml`

### `secret/grafana/db`

- Fields: `username`, `password`
- Where to get it: Grafana's database login, created by CloudNativePG at initdb and copied to OpenBao by the PushSecret grafana-db-secret. Restore the value from OpenBao's history; a new one locks Grafana out of its database.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `observability/grafana-db-secret` in `kubernetes/apps/observability/grafana/app/grafana-db-secret.externalsecret.yaml`

### `secret/grafana/github-api`

- Fields: `token`
- Where to get it: A GitHub token for Grafana's GitHub data source, made by a person on GitHub (Settings, Developer settings, Personal access tokens) with read-only access to the repositories the dashboards show.
- Renew: `wellhead seed --rotate observability/grafana-github-api`
- Store: `SecretStore/openbao`
- ExternalSecret: `observability/grafana-github-api` in `kubernetes/apps/observability/grafana/app/grafana-github-api.externalsecret.yaml`

### `secret/grafana/oauth`

- Fields: `GF_AUTH_GENERIC_OAUTH_CLIENT_ID`, `GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET`
- Where to get it: The OIDC client of Grafana in Authentik: the client id the access-plane broker registers and a client secret of your choice (leave it empty to generate). The broker reads both from here and configures Authentik with them, so a new value takes effect on its next run.
- Renew: `wellhead seed --rotate observability/grafana-oauth`
- Store: `SecretStore/openbao`
- ExternalSecret: `observability/grafana-oauth` in `kubernetes/apps/observability/grafana/app/grafana-oauth.externalsecret.yaml`

### `secret/harbor/registry-proxy`

- Fields: `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`, `GHCR_USERNAME`, `GHCR_TOKEN`
- Where to get it: Credentials Harbor's proxy caches pull with: a Docker Hub access token (hub.docker.com, Account settings, Personal access tokens, read-only) and a GitHub token with read:packages for ghcr.io.
- Renew: `wellhead seed --rotate harbor/harbor-registry-proxy`
- Store: `SecretStore/openbao`
- ExternalSecret: `harbor/harbor-registry-proxy` in `kubernetes/apps/harbor/harbor/app/harbor-registry-proxy.externalsecret.yaml`

### `secret/harbor/s3`

- Fields: `REGISTRY_STORAGE_S3_ACCESSKEY`, `REGISTRY_STORAGE_S3_SECRETKEY`
- Where to get it: Harbor's key on the off-site Garage (s3-offsite.webgrip.dev), written with just the harbor-s3 recipe; made by a person with garage key create on garage-fsn1.
- Renew: `wellhead seed --rotate harbor/harbor-s3`
- Store: `SecretStore/openbao`
- ExternalSecret: `harbor/harbor-s3` in `kubernetes/apps/harbor/harbor/app/harbor-s3.externalsecret.yaml`

### `secret/invoiceninja/app`

- Fields: `APP_KEY`, `DB_PASSWORD`, `IN_USER_EMAIL`, `IN_USER_PASSWORD`, `MAIL_ENCRYPTION`, `MAIL_FROM_ADDRESS`, `MAIL_FROM_NAME`, `MAIL_HOST`, `MAIL_MAILER`, `MAIL_PASSWORD`, `MAIL_PORT`, `MAIL_USERNAME`, `MARIADB_DATABASE`, `MARIADB_PASSWORD`, `MARIADB_ROOT_PASSWORD`, `MARIADB_USER`
- Where to get it: App secrets written once and copied to OpenBao by their PushSecret; they include an at-rest key the app encrypts its data with. Restore the values from OpenBao's history, never new ones. APP_KEY encrypts Invoice Ninja's stored data.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `invoiceninja/invoiceninja-secrets` in `kubernetes/apps/invoiceninja/invoiceninja/app/invoiceninja-secrets.externalsecret.yaml`

### `secret/npmjs/publish`

- Fields: `NPMJS_TOKEN`
- Where to get it: An npm Automation token minted by the npmjs organisation owner (npmjs.com, Access Tokens, Generate New Token, Automation).
- Renew: `wellhead seed --rotate forgejo/forgejo-npmjs-publish`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-npmjs-publish` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/npmjs-publish.externalsecret.yaml`

### `secret/omnigraph/forge-import`

- Fields: `token`
- Where to get it: A Forgejo access token with read access to the repositories the forge import reads, made by a person in Forgejo (Settings, Applications).
- Renew: `wellhead seed --rotate ai/omnigraph-forge-import-forgejo`
- Store: `SecretStore/openbao`
- ExternalSecret: `ai/omnigraph-forge-import-forgejo` in `kubernetes/apps/ai/omnigraph/forge-import/app/forgejo-token.externalsecret.yaml`

### `secret/omnigraph/repo-tiers`

- Fields: `tiers`
- Where to get it: A JSON document that sorts repositories into tiers for the company view, written by a person with bao kv put secret/omnigraph/repo-tiers tiers=@tiers.json.
- Renew: `wellhead seed --rotate ai/omnigraph-repo-tiers`
- Store: `SecretStore/openbao`
- ExternalSecret: `ai/omnigraph-repo-tiers` in `kubernetes/apps/ai/omnigraph/company-view/app/repo-tiers.externalsecret.yaml`

### `secret/omnigraph/vault-client-terms`

- Fields: `terms`
- Where to get it: The client terms the vault import must not copy, written by a person with bao kv put secret/omnigraph/vault-client-terms terms=-.
- Renew: `wellhead seed --rotate ai/omnigraph-vault-client-terms`
- Store: `SecretStore/openbao`
- ExternalSecret: `ai/omnigraph-vault-client-terms` in `kubernetes/apps/ai/omnigraph/vault-import/app/client-terms.externalsecret.yaml`

### `secret/renovate/operator`

- Fields: `RENOVATE_DOCKERHUB_TOKEN`, `RENOVATE_DOCKERHUB_USERNAME`, `RENOVATE_GITHUB_APP_ID`, `RENOVATE_GITHUB_APP_INSTALLATION_ID`, `RENOVATE_GITHUB_APP_PRIVATE_KEY`
- Where to get it: Renovate's Docker Hub token (hub.docker.com, Personal access tokens, read-only) and its GitHub App: App ID, installation id and a private key from the App's settings page.
- Renew: `wellhead seed --rotate renovate/renovate-secrets`
- Store: `SecretStore/openbao`
- ExternalSecret: `renovate/renovate-secrets` in `kubernetes/apps/renovate/renovate-operator/jobs/renovate-secrets.externalsecret.yaml`

### `secret/renovate/webhook-auth`

- Fields: `token`
- Where to get it: The bearer token the Renovate operator's webhook receiver accepts: any long random value, typed or left empty to generate. Seeded once from SOPS; the forgejo-actions-secrets bridge publishes it to the repositories that call the webhook.
- Renew: `wellhead seed --rotate renovate/renovate-webhook-auth`
- Store: `SecretStore/openbao`
- ExternalSecret: `renovate/renovate-webhook-auth` in `kubernetes/apps/renovate/renovate-operator/jobs/renovate-webhook-auth.externalsecret.yaml`

### `secret/s3/backup-verify-offsite`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`, `S3_BUCKET`
- Where to get it: The read-only key backup-verify on the off-site Garage, made by a person with garage key create on garage-fsn1.
- Renew: `wellhead seed --rotate security/backup-verify-s3-offsite`
- Store: `SecretStore/openbao`
- ExternalSecret: `security/backup-verify-s3-offsite` in `kubernetes/apps/security/openbao/bootstrap/restore-drill-cronjob.yaml`

### `secret/s3/cnpg-backup-offsite`

- Fields: `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_REGION`, `S3_ENDPOINT`, `S3_BUCKET`
- Where to get it: An access key of the off-site Garage at s3-offsite.webgrip.dev, made by a person with garage key create on garage-fsn1 and granted only on its bucket.
- Renew: `wellhead seed --rotate invoiceninja/invoiceninja-backup-s3`
- Store: `SecretStore/openbao`
- ExternalSecret: `invoiceninja/invoiceninja-backup-s3` in `kubernetes/apps/invoiceninja/invoiceninja/app/mariadb-backup-s3.externalsecret.yaml`
- ExternalSecret: `longhorn-system/longhorn-backup-s3` in `kubernetes/apps/longhorn-system/longhorn/app/backup-s3.externalsecret.yaml`

### `secret/searxng/basic-auth`

- Fields: `htpasswd`
- Where to get it: An htpasswd line (user:bcrypt hash) for SearXNG's public route behind gateway basic auth, made with htpasswd -nB &lt;user>.
- Renew: `wellhead seed --rotate searxng/searxng-basic-auth`
- Store: `SecretStore/openbao`
- ExternalSecret: `searxng/searxng-basic-auth` in `kubernetes/apps/searxng/searxng/app/basic-auth.externalsecret.yaml`

### `secret/sparkyfitness/app`

- Fields: `JWT_SECRET`, `SPARKY_FITNESS_ADMIN_EMAIL`, `SPARKY_FITNESS_API_ENCRYPTION_KEY`, `SPARKY_FITNESS_APP_DB_PASSWORD`, `SPARKY_FITNESS_APP_DB_USER`, `SPARKY_FITNESS_EMAIL_PASS`, `SPARKY_FITNESS_EMAIL_USER`
- Where to get it: App secrets written once and copied to OpenBao by their PushSecret; they include an at-rest key the app encrypts its data with. Restore the values from OpenBao's history, never new ones. SPARKY_FITNESS_API_ENCRYPTION_KEY encrypts stored API keys.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `sparkyfitness/sparkyfitness-secrets` in `kubernetes/apps/sparkyfitness/sparkyfitness/app/sparkyfitness-secrets.externalsecret.yaml`

### `secret/sparkyfitness/db`

- Fields: `username`, `password`
- Where to get it: A database login created by CloudNativePG at initdb and copied to OpenBao by its PushSecret; the database keeps the password, so restore the value from OpenBao's history rather than typing a new one.
- Renew: never; it is entered or generated once and `wellhead seed` does not replace it
- Store: `SecretStore/openbao`
- ExternalSecret: `sparkyfitness/sparkyfitness-db-secret` in `kubernetes/apps/sparkyfitness/sparkyfitness/app/sparkyfitness-db-secret.externalsecret.yaml`

### `secret/unfold-cluster/vars`

- Fields: `STATE_BUCKET`, `STATE_ENDPOINT`, `STATE_REGION`, `ADMIN_CIDRS`, `ADMIN_SSH_PUBLIC_KEY`, `ETCD_BACKUP_AGE_RECIPIENT`, `ETCD_BACKUP_CHECK`
- Where to get it: Repository variables of webgrip/unfold-cluster, not secrets: the state bucket, admin CIDRs, the owner's SSH key, the etcd backup age recipient and check, and the staging edge switches. unfold-cluster's README lists each value.
- Docs: https://forgejo.webgrip.dev/webgrip/unfold-cluster/src/branch/main/README.md
- Renew: `wellhead seed --rotate forgejo/forgejo-unfold-cluster-vars`
- Store: `SecretStore/openbao`
- ExternalSecret: `forgejo/forgejo-unfold-cluster-vars` in `kubernetes/apps/forgejo/forgejo-actions-secrets/app/unfold-cluster.externalsecret.yaml`

### `secret/vikunja/bot-ploeg`

- Fields: `api_token`
- Where to get it: A Vikunja API token of bot-ploeg (user id 40) at vikunja.webgrip.dev (its Settings, API Tokens), written with bao kv put secret/vikunja/bot-ploeg api_token=-.
- Expires: 2027-10-17
- Renew: `wellhead seed --rotate ploeg/ploeg-vikunja-bot`
- Store: `SecretStore/openbao`
- ExternalSecret: `ploeg/ploeg-vikunja-bot` in `kubernetes/apps/ploeg/ploeg/app/ploeg-vikunja-bot.externalsecret.yaml`

### `secret/vikunja/mcp`

- Fields: `api_token`
- Where to get it: A Vikunja API token of the agent bot user at vikunja.webgrip.dev (its Settings, API Tokens), written with bao kv put secret/vikunja/mcp api_token=-.
- Renew: `wellhead seed --rotate ploeg/agent-vikunja-token`
- Store: `SecretStore/openbao`
- ExternalSecret: `ploeg/agent-vikunja-token` in `kubernetes/apps/ploeg/ploeg/app/agent-vikunja-token.externalsecret.yaml`
