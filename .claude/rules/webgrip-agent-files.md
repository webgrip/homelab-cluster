---
paths:
  - ".apm/**"
  - "apm.yml"
  - "apm.lock.yaml"
  - ".claude/rules/*.md"
  - ".claude/skills/**"
  - ".agents/skills/**"
---

# Agent files

- Edit `.apm/` and run `mise run agents-install`. `.claude/`, `.agents/`, `.codex/` and `AGENTS.md` are generated, and the next install overwrites a hand edit.
- Change a file that starts with `webgrip-` at its source, webgrip/agent-instructions, not here.
- In a repository outsiders can read, pin only the collections that agent-instructions marks as shared: APM commits what it installs, so a pin publishes it.
- A `collections/profile-*` pin decides what agents may merge and deploy here. Add, change or remove it only when the owner asks for that.
- Give a repository's own rule or skill a name that no package uses: two sources with one name overwrite each other without a warning.
- Add a rule after the same mistake happened twice, and only when no test, lint or hook can catch it.
