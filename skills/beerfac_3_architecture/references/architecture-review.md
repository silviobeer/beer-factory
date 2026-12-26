# Validate and review architecture

Replace the project placeholders and run from the code checkout. After writing and after every revision, run the structure check. Stop on failure.

```bash
F=@SKILLS_HOME@/beerfac_factory/scripts/factory
P="$(bash "$F" projects)/PROJ-<X>-<theme>"
A="$P/3-4_plan/PROJ-<X>-architecture.md"
bash "$F" check architecture "$A" "$P/2_PRDs"
```

After the check passes, start independent review immediately. Include the migration design if applicable. Verify the list covers every PRD, excluding review decisions. Add any shared design language, blocking sibling evidence, touched repository baselines and relevant system pages to `truth` before invoking review.

```bash
artifacts=("$A")
migration="$P/3-4_plan/PROJ-<X>-migration-design.md"
if [ -f "$migration" ]; then artifacts+=("$migration"); fi
truth=()
artifacts+=("$P/1_concept/PROJ-<X>-concept.md")
for file in "$P"/2_PRDs/PROJ-<X>-PRD-*.md; do
  case "$file" in *-review-decisions.md) continue ;; esac
  if [ -f "$file" ]; then artifacts+=("$file"); fi
done
for file in docs/ARCHITECTURE.md docs/GUIDELINES.md \
  "$P/1d_prototypes/implementation-handoff.md" \
  "$P/1c_design/design-language.md" "$P/1c_design/design-delta.md"; do
  if [ -f "$file" ]; then truth+=("$file"); fi
done
args=()
if [ "${#truth[@]}" -gt 0 ]; then args=(--ground-truth "${truth[@]}"); fi
bash "$F" review architecture <X> <theme> --also-focus concept,requirements \
  --artifacts "${artifacts[@]}" "${args[@]}" \
  --author-provider @PROVIDER@ --author-model "<session-model>" --persist --round 1
```

- Keep `--persist` for checkpoint evidence. On context overflow, report which supporting inputs you omit before retrying. Never omit a PRD.
- Inspect findings even on exit 0. Check technical soundness, baseline changes, quality lens decisions and release steps. Keep revised `**Summary:**` lines in sync.
- Reconcile and repeat validation and review after blocking fixes or material changes, advancing `--round` through 3. Further rounds require a user request. A failed review, unresolved product question or remaining Critical/High finding blocks handoff.
