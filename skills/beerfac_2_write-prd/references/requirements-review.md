# Review the entire PRD set

In a PROJ, save review findings to `2_PRDs/findings.json` through
`factory findings`; status updates stay in that file. For a free-standing review
outside a PROJ structure, report findings without saving a file.

Before presenting the PRDs to the user or starting provider review, run:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict
```

Re-run after every PRD change, including review reconciliation. A non-zero exit
blocks review and handoff; fix structure in this skill. The gate checks the
complete PRD set without architecture, waves or runtime state. It checks format,
not completeness or quality of the requirements.

Immediately after saving the complete PRD set and passing the structure gate,
start the required independent cross-review in the same turn, before
presenting the PRDs for user review or handoff. Do not ask whether to start it,
wait for user approval, or end the turn with an offer to run it later. Do not ask
the user to copy PRDs into another model manually. Review the complete PRD set;
omitting one PRD makes dependency and consistency findings unreliable.

Replace placeholders before running. Confirm the list includes every PRD and excludes decision records. Always include the concept. Add the shared design path to `GROUND_TRUTH` when a sibling owns the design.
For UI work, add the compact UI contracts (`implementation-handoff.md`,
layout decision, and design language) rather than every mockup
source file unless a disputed detail requires it:

```bash
BASE="<projects>/PROJ-<X>-<theme>"
GROUND_TRUTH=("$BASE/1_concept/PROJ-<X>-concept.md")
for candidate in \
  "$BASE/1d_prototypes/implementation-handoff.md" \
  "$BASE/1b_visual-companion/layout-decision.md" \
  "$BASE/1c_design/design-language.md" \
  "$BASE/1c_design/design-delta.md"; do
  [ ! -f "$candidate" ] || GROUND_TRUTH+=("$candidate")
done
PRDS=()
for file in "$BASE"/2_PRDs/PROJ-<X>-PRD-*.md; do
  case "$file" in *-review-decisions.md) continue ;; esac
  [ ! -f "$file" ] || PRDS+=("$file")
done
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review requirements <X> <theme> \
  --artifacts "${PRDS[@]}" --ground-truth "${GROUND_TRUTH[@]}" \
  --author-provider @PROVIDER@ --author-model "<session-model>" --persist --round 1
```

The review must test concept/UI traceability, missing or contradictory stories,
acceptance-criteria testability, edge and permission behavior, cross-PRD
consistency, scope drift, and premature architecture.

Follow `beerfac_cross-review`'s automatic loop: reconcile findings of any severity
within approved scope and run `--round 2`, then `--round 3` after blocking fixes or material changes. Stop early for advice alone; exit `0` may still contain Medium/Low.
Ask the user only for unresolved product decisions. After round 3, remaining
Critical/High findings block handoff; report or defer remaining Medium/Low.
Exit `1` means the review did not run: fix infrastructure before handoff.

Allow up to three automatic rounds and additional rounds on request. Present the result. Obtain explicit approval for discovery, external packages, changes in scope or behavior and revisions to sealed inputs. Revalidate requested changes and repeat review for material revisions before presenting them again.
