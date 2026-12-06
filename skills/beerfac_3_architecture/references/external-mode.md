# External handoff mode

Applies when the PROJ contains `external-handoff.json`. Read by `beerfac_architecture` before Workflow § 1; everything else in `SKILL.md` still holds.

Read [the receiving input contract](../../beerfac_2e_handoff-refinement/references/input-contract.md). Its resolved product baseline, approved responses, and engineering requirements replace local `2_PRDs/` while retaining structure gates; a malformed marker blocks instead of falling back to local PRDs.

In external mode, replace local PRD globs in cross-review with the manifest and all referenced scoped baseline, response, and engineering inputs per `beerfac_cross-review`'s external-ground-truth rules—never run an absent `2_PRDs/` glob. Keep received files and source AC text unchanged (including verbatim source language), returning product changes to `beerfac_handoff-refinement`. Cover standalone engineering stories per [output-template.md](output-template.md) (`Engineering Stories Covered`, `Affects: ENG-US-<N>`).

Check each implementation repo's accepted baseline before designing scope. In shared architecture, name repo owners, versioned interfaces, cross-repo dependencies, compatible revisions, and required integration evidence. Derive repo architecture from that shared revision; one repo's readiness does not clear another's blockers. A coordination-only repo needs no application intake. Hand off only applicable unblocked scope in a new user-started session.
