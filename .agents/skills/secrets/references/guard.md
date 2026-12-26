# The guard: install, run, repair

Contents: [ways to run it](#ways-to-run-it) · [exit status](#exit-status) · [Claude Code and Codex](#claude-code-and-codex) · [opencode](#opencode) · [commit hook and CI](#commit-hook-and-ci) · [when it breaks](#when-it-breaks)

One program, `scripts/guard_secrets.py`, needs Python 3.8 or later and nothing else. Rule 3 also needs
`gitleaks` 8.19 or later, on `PATH` or pinned in the repository's mise config.

## Ways to run it

```bash
python3 scripts/guard_secrets.py --staged       # what the next commit adds or changes
python3 scripts/guard_secrets.py FILE...        # files on disk
python3 scripts/guard_secrets.py < event.json   # one tool call of an agent client
```

`gitleaks` sees each file at its path from the repository root, so path allowlists in `.gitleaks.toml` and
fingerprints in `.gitleaksignore` count. In a tool call the guard sees only the new text, so a fingerprint
with a line number does not match there; use a path allowlist.

## Exit status

| Status | Meaning | Tool call | Commit hook and CI |
| --- | --- | --- | --- |
| 0 | nothing to refuse | the write goes on | pass |
| 2 | refused, reason on standard error | the write is stopped | fail |
| 3 | not everything could be checked | does not occur: the guard warns and allows | **fail** |

## Claude Code and Codex

The APM package that ships this skill wires the hook for both. By hand, register the program for
`PreToolUse` with matcher `Edit|Write|MultiEdit|NotebookEdit`, in `.claude/settings.json` or
`.codex/hooks.json`:

```json
{"hooks": {"PreToolUse": [{"matcher": "Edit|Write|MultiEdit|NotebookEdit",
  "hooks": [{"type": "command", "command": "python3 \"/path/to/guard_secrets.py\""}]}]}}
```

In Codex:

- A project hook is skipped until the project is trusted and a person has approved the hook with `/hooks`,
  and again after every change to it.
- Start Codex in the repository root. APM writes a relative path, so from a subfolder Python cannot open
  the guard, exits 2, and every edit is refused with `can't open file`.

## opencode

APM installs no hooks for opencode. Point the project's `opencode.json` at the adapter, which only calls
the Python program:

```json
{"plugin": ["./.agents/skills/secrets/assets/opencode_guard.js"]}
```

It works with the plugin interface of opencode 1.x (tried with 1.19.6, December 2026).

## Commit hook and CI

These protect against every client, also one without hooks and against files written from a shell. Use the
installed path, such as `.agents/skills/secrets/scripts/guard_secrets.py`.

- **Commit hook:** let the repository's hook manager run `python3 <path> --staged`. The commit must stop on
  any status other than 0.
- **CI,** for the files a pull request changes:

```bash
set -o pipefail
git diff --name-only -z --diff-filter=d "origin/$BASE"...HEAD | xargs -0 -r python3 <path> --
```

CI reads only the final state of each file. A secret that was added and removed within the branch is still
in its history: run `gitleaks git` over the range for that.

## When it breaks

| Message | Cause and fix |
| --- | --- |
| `gitleaks is not on PATH or in mise` | pin it in the repository's mise config |
| `gitleaks exited 1 without a finding` | run `gitleaks version`. Often a mise shim without a version for this repository, or a `.gitleaks.toml` that does not parse |
| `can't open file` in Codex | start Codex in the repository root |
| nothing happens on a bad write | the hook is not registered, or not approved in Codex. Test with the event below |

```bash
echo '{"tool_input":{"file_path":"a.sops.yaml","content":"password: x"}}' | python3 scripts/guard_secrets.py; echo $?
```

This must print 2. Rules 1 and 2 work without `gitleaks`.
