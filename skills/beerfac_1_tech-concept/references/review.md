# Combined concept and requirements review

Run from the workspace with the dispatcher variable from the main skill. Substitute the selected project and round. Add only safe, verified baseline files to the evidence array. Stop on failed checks. Concept line targets are advisory.

```bash
P="$(bash "$F" projects)/PROJ-<X>-<theme>"
C="$P/1_concept/PROJ-<X>-concept.md"
bash "$F" check concept "$C" --profile proj --strict-template
bash "$F" check prds "$P/2_PRDs" --strict
```

Review the concept and every PRD together in one independent session. Confirm the selected files match the approved scope and omit decision records. Include the current model so the adapter can determine reviewer independence.

```bash
prds=()
for file in "$P/2_PRDs/PROJ-<X>"-PRD-*.md; do
  case "$file" in *-review-decisions.md) continue ;; esac
  if [ -f "$file" ]; then prds+=("$file"); fi
done
evidence=()
for file in "$P/0_context/seed.md" docs/PRODUCT.md docs/ARCHITECTURE.md docs/GUIDELINES.md; do
  if [ -f "$file" ]; then evidence+=("$file"); fi
done
args=()
if [ "${#evidence[@]}" -gt 0 ]; then args=(--ground-truth "${evidence[@]}"); fi
bash "$F" review requirements <X> <theme> --artifacts "$C" "${prds[@]}" "${args[@]}" \
  --also-focus concept --author-provider @PROVIDER@ --author-model "<session-model>" --persist --round 1
```

Check project-wide blockers as well as the current stage. Follow [cross-review](../../beerfac_cross-review/SKILL.md). Inspect `factory findings list <X> <theme> --stage requirements` even on exit 0. Reconcile all severities across both outputs through `factory findings set-status`. Exit 3 blocks handoff even if the new round is clean. Check earlier findings with `factory findings list <X> <theme>`. Repeat both checks before rounds 2 and 3. Repeat review only after blocking fixes or material changes. Report remaining lower-severity items and their disposition. Infrastructure failures, self-review, missing evidence or unresolved Critical/High findings block approval.
