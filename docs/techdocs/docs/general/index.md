# General documentation

Architecture and reference docs — what the platform *is*. Procedures live in
[runbooks](../runbooks/index.md), decisions in [ADRs](../adr/index.md), designs in
[RFCs](../rfc/index.md).

- **Cluster foundation** — [Talos cluster reference](talos-cluster.md) (nodes, hardware, wiring),
  [add a workstation node](talos-add-workstation-node.md), [worktrees & concurrent-writer
  discipline](worktrees.md).
- **Apps & inventory** — [applications](applications.md) (canonical endpoint/app inventory),
  [adding applications](adding-applications.md) (pointer to the skills that own the recipe).
- **Observability** — [platform overview](observability.md), [alerting
  principles](alerting-principles.md), [engineering-experience program](engineering-experience-program.md).
- **Security & supply chain** — [security platform](security-platform.md),
  [supply-chain overview](supply-chain-overview.md) / [pipeline](supply-chain-pipeline.md)
  (canonical) / [CVE triage ledger](supply-chain-cve-triage.md), [keys](keys.md) (every value a
  person enters and how to replace it, generated).
- **Data** — [database backup tiers](database-backup-tiers.md), [dynamic DB credentials
  explained](dynamic-db-credentials-explained.md).
- **Knowledge** — [knowledge system](knowledge-system.md) (the second brain, agent memory and company graphs: how things get in, how to use them, review and safety).
- **Forge & automation** — [Forgejo](forgejo.md), [Forgejo Actions engine
  quirks](forgejo-actions-engine.md), [Renovate](renovate.md), [delivery chain state that git does
  not hold](delivery-chain-external-state.md) (inventory and plan to make it declarative).
- **Planning** — the roadmap lives on the **Vikunja board** (`Homelab Roadmap` project, via the `vikunja` MCP; [ADR-0043](../adr/adr-0043-vikunja-roadmap-system-of-record.md)).
- **Games** — [Project Zomboid](zomboid.md) (currently disabled).
