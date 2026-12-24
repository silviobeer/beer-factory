# Document the verified changes

Start after independent QA clears every affected repository. Read [the documentation procedure](../references/documentation.md) for the required curation checks, evidence and approval rules.

1. Compare each verified base and head against the current documentation. Record behavior, operational changes, release steps, rollback limits and any deliberate omissions. Update project documentation, README, technical references and system docs as applicable.
2. Obtain approval for individual durable-context candidates. Keep `AGENTS.md` curated and `CLAUDE.md` pointer-only. Run `factory check caps` in each affected checkout and verify the final wording against behavior. Line counts are warnings. Require independent documentation review for operational, interface, architecture or other substantive changes. The supervisor can reuse QA for routine README edits. Stop on missing checks or unresolved findings.
3. Commit approved changes and report the new heads. Refresh affected gates, QA and independent review whenever their inputs changed. Delivery requires evidence for every final revision.
