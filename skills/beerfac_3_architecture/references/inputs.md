# Architecture evidence

Read the following in order. Apply the same scope to all delegated searches.

1. **System docs:** Locate the system checkout with `factory config FACTORY_DOCS_DIR`. Read `AGENTS.md` and referenced pages, `ARCHITECTURE.md` (repo map, cross-repo contracts, system invariants such as tenancy or sync where applicable), `GUIDELINES.md`, `GLOSSARY.md`, and relevant ADRs/detail pages. If unconfigured, fall back to this repo's `docs/` and note fit is limited to this repo.
2. **Prior-step specs:** List `<projects>/PROJ-<X>-<theme>/` and read Steps 0–2 outputs:
   - `0_context/`: seed and supplied briefs
   - `<projects>/_clarification/`: stakeholder brief named as the concept's source
   - `1_concept/PROJ-<X>-concept.md` (including its Concept Sync Log). For technical work, verify protected behavior, dependencies and joint approval. If a promoted project lacks a concept, stop and hand off its existing ID and evidence to `beerfac_tech-concept`.
   - `1b_visual-companion/`: `layout-decision.md` and chosen layout
   - `1c_design/design-language.md` (or another PROJ's canonical shared design language) and any project-specific `design-delta.md`
   - `1d_prototypes/`: `implementation-handoff.md`, `iteration-log.md`, sitemap; delegate them to one subagent that resolves screens via handoff source/preview references (HTML fallback; component imports show UI reuse, not business logic) and returns per screen: the PRD stories it serves, reused components, new component candidates, and the data it shows or changes
   - `2_PRDs/`: **all** PRDs, `*-review-decisions.md`, and `review-changelog.md`
3. **Touched repo baselines & blocking siblings:** Each touched repo's `docs/ARCHITECTURE.md` (§ Stack, load-bearing architecture) and `docs/GUIDELINES.md`, plus approved concept/PRD/architecture of blocking sibling PROJs as dependency context only.

PRDs are authoritative (shared entities, auth, data flows, backend needs); earlier specs supply intent, boundaries, and assumed UI. Flag contradictions for a user decision before drafting. Never silently reinterpret a requirement. Before System Fit, report in one line which prior steps had specs and which had none.

**Never read:** Skip `PROJ-<X>-direction-log.md`, `2b_handoff/` (generated copy), `1d_prototypes/_dropped/`, and all development artifacts (wave plans, `wave-gate-config.json`, `5_progress/`, `6_qa/`, `7_documentation/`, `8_delivery/`, `context/`, `decisions.md`, `ground-file.md`)—drop them if loaded. Step 3's prior outputs (`PROJ-<X>-architecture.md`, `PROJ-<X>-migration-design.md`, review findings) are under revision, not context. Note stale downstream artifacts in the handoff.
