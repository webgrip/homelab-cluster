# Which CI event sees a secret

A pipeline that runs a branch's code also runs that branch's workflow file and scripts. Whoever can push
the branch, agents included, can read every secret the job gets. Masking hides a value in the log only.

So give a secret only to a job on a push to a protected branch, on a schedule, or started by a webhook
service. A manual start runs the workflow file of the chosen ref, so it is as safe as that ref.

| Event in Forgejo Actions | What the job gets |
| --- | --- |
| `pull_request` from a fork | no secrets, a read-only token, no OIDC; the run waits for approval when the author has only read access |
| `pull_request` from a branch in the same repository | **the repository's secrets** |
| `pull_request_target` | the default branch's workflow with secrets and a write token. Checking out or running the pull request's code hands over both |
| push to a protected branch, `schedule` | secrets; only people who may push there can change what runs |

- **GitHub:** who can write can read every repository secret. Forks get none. `pull_request_target` with a
  checkout of the pull request is the classic leak.
- **GitLab:** an unprotected variable reaches every merge request pipeline from the same project. Only
  "Protect variable" or an environment scope keeps it out.

A job that needs both the pull request and a token becomes two: one without secrets that runs the code,
and one on the protected branch that uses the token on the result, treated as data.

Check again when a forge gets a major upgrade:
[Forgejo Actions](https://forgejo.org/docs/latest/user/actions/reference/) ·
[Forgejo pull requests](https://forgejo.org/docs/latest/user/actions/security-pull-request/) ·
[GitHub](https://docs.github.com/en/actions/reference/security/secure-use) ·
[GitLab](https://docs.gitlab.com/ci/variables/)
