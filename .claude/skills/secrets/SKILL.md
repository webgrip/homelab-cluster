---
name: secrets
description: 'Picks where a secret lives at Webgrip, writes the manifests that bring it there without anyone pasting the value, and explains or installs the guard that blocks plaintext. Use when you add, wire, rotate or look for an API key, token, password, credential, PAT or client secret; a pod, workflow, CI job, Worker or laptop needs one; someone proposes a sops.yaml, org secret, .env file, Keychain entry or bao kv put; a token-holding job runs on pull requests; a generated password does not change; a value was printed or committed; a write is refused with a BLOCKED message; the guard warns that gitleaks did not run; or you want the guard in Claude Code, Codex, opencode, a commit hook or CI. Not for judging a vulnerability, scanner alert or RBAC finding (security-review). Dutch - waar zet ik dit secret, hoe krijgt de pipeline dit token, wachtwoord roteren, er staat een sleutel in git, mijn wijziging is geblokkeerd.'
metadata:
  webgrip-runs: "true"
  ploeg-tags: "secret, api key, token, credential, password, sops, openbao, external secrets, gitleaks, rotation"
  ploeg-paths: "**/*.sops.yaml, **/*externalsecret*.yaml, **/*pushsecret*.yaml, .sops.yaml, .gitleaks.toml, .env.example"
---

# Secrets

A secret has one original. Everything else is a copy that can be made again. Write the wiring
yourself and leave the value to a person.

The model is Webgrip's
[ADR-0055](https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/adr/adr-0055-one-secrets-model-six-levels.md).
In a repository that documents its own secrets convention, follow that one; the rules below still hold.

## Always

- **No value in a file, commit, log, ticket or chat**, also not for a moment and also not when asked.
  Transcripts are kept. Read a value into a variable, or name the path where it lives.
- **Never ask a person to send you a value.** Give them the command that stores it.
- **A value that showed up in a transcript, log or commit is spent: rotate it.** Removing the text is
  not enough.
- **No new `*.sops.yaml`.** SOPS is only for what must exist before the vault does.

## 1. Where does it come from?

| Origin | Original lives in | What you write |
| --- | --- | --- |
| Random, and no person needs to know it (session key, admin password) | the cluster (L2) | an `ExternalSecret` with a password generator. It never enters the vault |
| Given by someone else (API token, client secret, webhook secret) | the vault (L1), `secret/<provider>/<purpose>` | the manifests, and the command for a person |
| Can be minted per request (database login, signature, forge token for a run) | nowhere at rest (L4) | a role in the vault, no stored value |
| Needed before the vault runs (age key, Talos secrets, unseal key) | the floor (L0), in SOPS | an ADR first; the list is closed |

Before you add a given value, look whether it can be avoided: the workload signs in with its own identity, a job that already
holds the right makes it, or the value is in the vault under another name. Every given value is one a person has to renew.

One exception: a random value that already encrypts data. Seed it once from its current value. A new
random value makes every row the old key touched unreadable.

The command for a person, from a `homelab-cluster` checkout. It asks for the value without showing it:

```bash
mise exec -- just secret-set <provider>/<purpose> <KEY>
```

Prefer it to `bao kv put secret/<provider>/<purpose> KEY=<value>`, which leaves the value in the shell
history and drops the other keys at that path.

## 2. Who needs it?

| Consumer | How it gets there |
| --- | --- |
| A pod | an `ExternalSecret` next to the app, used through `existingSecret` or `envFrom` |
| A Forgejo workflow | the bridge copies the vault value into that one repository's Actions secrets (L3) |
| A Cloudflare Worker | a bridge CronJob (L3) |
| A signing job, database client or agent run | a short-lived credential bound to the repository and event (L4) |
| A person's shell | `eval "$(mise exec -- just secret-env <provider>/<purpose>)"` from a `homelab-cluster` checkout (L5). A Keychain entry `<provider>-<purpose>` is a cache, refreshed after rotation. No `.env` file |

Fields, store names, example manifests by path and the runbook of each level:
[references/wiring.md](references/wiring.md). Read it before you write a manifest, rotate a value or
find out why a generated password stays the same.
A secret that does not arrive, or an app that says the value is wrong:
[references/does-not-arrive.md](references/does-not-arrive.md).

**A CI job that holds a secret gives it to everyone who can change the code it runs.** Run such a job on
a push to a protected branch or on a schedule, not on `pull_request`, and never check out pull request
code under `pull_request_target`. Which event sees which secret, per forge:
[references/ci-events.md](references/ci-events.md).

## 3. The guard

`scripts/guard_secrets.py` refuses three things, before a write or a commit:

1. a file whose name says it is decrypted (`x.decrypted.yaml`, `decrypted~x`);
2. a SOPS file (`*.sops.yaml`, `.yml`, `.json`, `.env`, `.ini`) without ciphertext;
3. content in which `gitleaks` finds a secret, with the repository's own `.gitleaks.toml`.

**When you see `BLOCKED:`**, the message names the rule and the place. Fix the cause:

- Replace the value with a reference (step 2), or leave storing it to a person.
- For a SOPS file at the floor: a person edits it with `sops <file>`, which encrypts on save.
- To look at an encrypted value: `sops decrypt <file>` in a person's own terminal, never to a file.
- For a false alarm, such as a published test vector: allowlist its path in `.gitleaks.toml` and say so
  in the pull request. Do not split the value, rename the file or add `gitleaks:allow` to get past it.

**A write that went through proves nothing.** The hook lets a write pass when the scanner fails, it does
not see files written by a shell command, and agents can run without hooks. The check on staged changes
and in CI closes that gap. A warning that starts with `guard-secrets:` means the scan did not run.

Installing it for a client, commit hook or CI, its exit codes and what to do when it breaks:
[references/guard.md](references/guard.md).

## Unattended run

Write the manifests, run `python3 scripts/guard_secrets.py --staged` before the commit, and stop at the
value. Report as blocked: the vault path, the key names and the exact command a person must run. Do the
same for a new L0 entry, a rotation, and a value you found in the repository. Name the file and line of
that value, never the value.

## Without a shell

Do steps 1 and 2 in the chat: name the level, the path, the manifests and the command. If the person
pastes a value, do not repeat it; say that it must be rotated and why.
