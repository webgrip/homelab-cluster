# Webgrip baseline

These rules hold in every Webgrip repository. The repository's own rules win where they disagree.

- Never put a secret's value in a file, a log or a chat, and never handle the value: write the manifests and give the person the command that stores it. OpenBao holds the only original ([homelab-cluster ADR-0055](https://forgejo.webgrip.dev/webgrip/homelab-cluster/src/branch/main/docs/techdocs/docs/adr/adr-0055-one-secrets-model-six-levels.md)); the `secrets` skill picks the place and its guard blocks plaintext.
- Deliver through a pull request: branch from the default branch, push, open it. Push to the default branch only where the repository's own rules say to. After a push, check that the commit is on the remote. Never force a shared branch.
- Several sessions can share one working tree. Commit only the paths you wrote (`git commit -- <paths>`), never `git add -A`, `git add .` or `git commit -a`. Expect another session to push any local commit at any moment, and never stash or switch branches there.
- Write Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `refactor:`), one change per commit.
- Run tools through mise (`mise exec -- <cmd>`), and run the repository's documented gate before you commit.
- Renovate owns dependency versions: review its pull requests instead of bumping what it manages.
- Reuse before building: generate, then reference (a pinned `uses:` or an `@webgrip` package), then a sync pull request, then a one-off copy.
- Write no comments in code. Names, types, small functions and tests carry intent; reasoning goes to `docs/` or an ADR. Directives and doc comments that a tool reads stay.
- Change `docs/` together with the behaviour. Durable knowledge goes into the repository, skill or command that owns it, never into an agent's memory.
- Check the primary source before you say that something works or never worked. Say what you checked, what you skipped and what failed.
- Keep organisations apart: no names, hosts, ids or people of an employer or client in a Webgrip repository.
- Open files with your file-reading tool instead of `cat` or `sed` in a shell: rules for a path load only when that tool reads a matching file.
- The shell may be zsh: quote variables, `set -o pipefail` before you trust a pipeline, and close stdin (`< /dev/null`) for programs that may read it.
