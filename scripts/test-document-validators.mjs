#!/usr/bin/env node
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
// rendered per provider, as installed
import { renderedRoot } from "./lib-rendered.mjs";
const temp = fs.mkdtempSync(path.join(os.tmpdir(), "document-gates-"));
const prd = `# PROJ-1-PRD-1: Example

## Status: In Progress

## User Stories

### US-1: Save preferences
**Given** a profile
**When** saving
**Then** preferences persist

**Acceptance Criteria:**
- [ ] AC-7: Settings persist.

## Edge Cases
None

## Dependencies
Not applicable

## Technical Requirements
Use the existing API.
`;
const { validatePrd } = await import("../skills/beerfac_2_write-prd/scripts/validate-prds.mjs");
const { validateArchitecture } = await import("../skills/beerfac_3_architecture/scripts/validate-architecture.mjs");
assert.throws(() => validateArchitecture("- Blocking: unresolved", "architecture", []), /Resolve prerequisite/);
const strictPrd = text => validatePrd(text, "PROJ-1-PRD-1-example.md", true);
const positive = prd.replace("Settings persist.", "Positive — Settings persist.");
assert.throws(() => strictPrd(positive), /Negative/);
strictPrd(positive.replace("Settings persist.", "Settings persist.\n- [ ] AC-8: Negative — Invalid input rejected."));
const architecture = `# PROJ-1 Architecture — demo

## Overview
Save preferences through the existing service.

## PRDs Covered
- PROJ-1-PRD-1: Profile
- PROJ-1-PRD-2: Other

## Cross-Cutting Tech Decisions
### Decision 4: Reuse the service
**Affects:** PRD-1, PRD-2
**Summary:** Keep the current transaction boundary.
**Changes baseline:** docs/ARCHITECTURE.md § Storage

## Key Flows
### Flow 8: Save
**Affects:** all
**Summary:** Validate before writing.
`;
const quality = `
## Quality Attributes
| Lens | Applies | Risks | Answer |
|---|---|---|---|
| Security | yes | profile data exposed to other roles | Decision 4; existing: api/src/Security/Voter.php |
| Scalability | no | - | n/a: one row per user |
| Performance | no | - | n/a: no new read path |
| Reliability | yes | partial save | Flow 8 |
| Observability | no | - | n/a: existing request logging |
| Operational Excellence | no | - | n/a: single repository |
| Data Migration | yes | new column on live table | question: default for existing users? |
| Cost | no | - | n/a: no new resource |
`;
// ---------------------------------------------------------------------------------------------
// Concept gate: factory check concept, and the shared Open Questions parser.
// Fixtures: scripts/fixtures/concept/{valid,invalid}/<case>/ (PROJ folder + EXPECTED.md).
// ---------------------------------------------------------------------------------------------
const fixtureRoot = path.join(root, "scripts/fixtures/concept");
const expectedOf = (dir) => {
  const out = {};
  for (const line of fs.readFileSync(path.join(dir, "EXPECTED.md"), "utf8").match(/^---\n([\s\S]*?)\n---/)[1].split("\n")) {
    const kv = line.match(/^([a-z]+):\s*(.*)$/); if (kv) out[kv[1]] = kv[2].trim();
  }
  return out;
};
const listOf = (value) => (value ?? "[]").replace(/[\[\]]/g, "").split(",").map((v) => v.trim()).filter(Boolean).sort();

async function conceptGateTests({ provider, skills, dispatchers, temp }) {
  const synced = dispatchers[dispatchers.length - 1];
  const run = (dispatcher, args, env = {}) => spawnSync("bash", [dispatcher, ...args], { encoding: "utf8", env: { ...process.env, ...env } });
  const gate = (dispatcher, kind, args, env) => {
    const result = run(dispatcher, ["check", kind, ...args, "--json"], env);
    let json = null; try { json = JSON.parse(result.stdout); } catch { /* usage or input error */ }
    return { status: result.status, json, stderr: result.stderr, stdout: result.stdout };
  };
  const codes = (list) => [...new Set(list.map((f) => f.code))].sort();
  const work = path.join(temp, `${provider}-concept`); fs.mkdirSync(work);
  let counter = 0;
  const fresh = (kind, name) => {
    const dest = path.join(work, String(counter++));
    fs.cpSync(path.join(fixtureRoot, kind, name), dest, { recursive: true });
    return path.join(dest, fs.readdirSync(dest).find((d) => d.startsWith("PROJ-")));
  };
  const projNumber = (proj) => Number(path.basename(proj).match(/^PROJ-(\d+)/)[1]);
  const conceptOf = (proj) => path.join(proj, `1_concept/PROJ-${projNumber(proj)}-concept.md`);
  const edit = (file, fn) => fs.writeFileSync(file, fn(fs.readFileSync(file, "utf8")));

  // 0. the shared parser: pure, and the same module in every copy
  for (const relative of ["beerfac_1_concept/scripts/document-parser.mjs", "beerfac_2_write-prd/scripts/document-parser.mjs"]) {
    assert.doesNotMatch(fs.readFileSync(path.join(skills, relative), "utf8"), /node:(?:fs|child_process)|process\.|console\./, `${relative} must stay a pure reader`);
  }
  const parser = await import(pathToFileURL(path.join(skills, "beerfac_4-dev/scripts/document-parser.mjs")));
  const oq = parser.parseOpenQuestions;
  assert.equal(oq("# T\n\n## Scope\nx\n").present, false);
  assert.equal(oq("## Open Questions About The Existing State\n- [ ] Q-1-01 · ask: ux · x?\n").present, false, "only the exact heading is the block");
  assert.equal(oq("## Open Questions   \r\n- [ ] Q-1-01 · ask: ux · x?\r\n").items.length, 1, "trailing spaces and CRLF");
  const block = oq("# T\n\n## Open Questions\n<!-- c -->\n### G\n- [ ] Q-17-01 · ask: ux · One\n  more text\n- [x] Q-17-02 · ask: qa · Two · answered: 2026-11-14 · ref: 1_concept/a.md#b\nstray\n\n## Next\n- [ ] Q-17-09 · ask: ux · not in the block\n");
  assert.equal(block.count, 1); assert.equal(block.items.length, 2); assert.equal(block.strayLines.length, 1); assert.equal(block.strayLines[0].line, 9);
  assert.deepEqual(block.items.map((i) => [i.id, i.line, i.role, i.answered, i.text, i.date, i.ref, i.anchor, i.problems.length]), [["Q-17-01", 6, "ux", false, "One more text", null, null, "q-17-01", 0], ["Q-17-02", 8, "qa", true, "Two", "2026-11-14", "1_concept/a.md#b", "q-17-02", 0]]);
  const via = oq("## Open Questions\n- [ ] Q-1-01 · ask: ux · via: prototype · Which?\n- [x] Q-1-02 · ask: qa · via: research · Fact? · answered: 2026-11-14 · ref: withdrawn\n- [ ] Q-1-03 · ask: ux · via: guess · x?\n- [ ] Q-1-04 · ask: ux · via: task\n").items;
  assert.deepEqual(via.map((i) => [i.via, i.text, i.ref, i.problems.map((p) => p.code)]), [["prototype", "Which?", null, []], ["research", "Fact?", "withdrawn", []], ["guess", "x?", null, ["OQ-UNKNOWN-VIA"]], ["task", "", null, ["OQ-MISSING-TEXT"]]], "optional via field");
  assert.equal(block.items[0].via, null, "via is optional");
  assert.equal(oq("## Open Questions\n```\n- [ ] Q-1-01 · ask: ux · fenced\n```\n").items.length, 0, "a fenced line is a stray line, not an item");
  assert.equal(oq("```\n## Open Questions\n```\n").present, false);
  assert.equal(oq("## Open Questions\nNone.\n").none, true);
  assert.equal(oq("## Open Questions\nNone.\n\n## Open Questions\nNone.\n").count, 2);
  assert.deepEqual(parser.headingAnchors("# A\n## Scope\n## Scope\n## Data, Permissions {#perm}\n## Iteration 2 — 2026-11-06\n```\n## Hidden\n```\n- [ ] Q-1-02 · ask: ux · x\n"), new Set(["a", "scope", "scope-1", "perm", "iteration-2--2026-11-06", "q-1-02"]));
  assert.equal(parser.slugify("Data, Permissions, And `Constraints`"), "data-permissions-and-constraints");

  // 1. every example, through every factory layout: the gate's error codes are EXPECTED.md's set
  for (const kind of ["valid", "invalid"]) {
    for (const name of fs.readdirSync(path.join(fixtureRoot, kind)).sort()) {
      const meta = expectedOf(path.join(fixtureRoot, kind, name));
      const proj = fresh(kind, name);
      for (const dispatcher of dispatchers) {
        const c = gate(dispatcher, "concept", [conceptOf(proj), "--profile", meta.profile ?? "proj"]);
        assert.ok(c.json, `${kind}/${name}: ${c.stderr}`); assert.equal(c.status, c.json.ok ? 0 : 1);
        assert.deepEqual(codes(c.json.errors), listOf(meta.errors), `${provider} ${kind}/${name}: ${JSON.stringify(c.json.errors)}`);
        assert.equal(kind === "valid", c.json.errors.length === 0);
      }
    }
  }

  // 2. factory check concept
  const concept = (label, mutate, { profile = "default", strict = false, errors = [], warnings, fixture = ["valid", "concept-only"], seedMutate } = {}) => {
    const proj = fresh(...fixture);
    mutate?.(conceptOf(proj), proj);
    const args = [conceptOf(proj), "--profile", profile, ...(strict ? ["--strict-template"] : [])];
    const g = gate(synced, "concept", args);
    assert.ok(g.json, `${label}: ${g.stderr}`);
    assert.deepEqual(codes(g.json.errors), errors.slice().sort(), `${label}: ${JSON.stringify(g.json.errors)}`);
    if (warnings) assert.deepEqual(codes(g.json.warnings), warnings.slice().sort(), `${label}: warnings ${JSON.stringify(g.json.warnings)}`);
    assert.equal(g.status, errors.length ? 1 : 0, label);
    if (errors.length) { const text = run(synced, ["check", "concept", ...args]); assert.match(text.stderr, /:\d+: error [A-Z0-9-]+: /, `${label}: text output names a line`); }
    return g.json;
  };
  const drop = (heading) => (t) => t.replace(new RegExp(`\n## ${heading}\n[\\s\\S]*?(?=\n## )`), "");
  const compactBullets = (t) => t.replace(/## Handoff Readiness\n- Delivery track: full pipeline \(in-repo build\)/, "## Handoff Readiness\n- Delivery track: full pipeline (in-repo build)\n- Authored via: concept compact track").replace("- UI feature: beerfac_wireframing", "- Hand off to beerfac_4-dev in a new session.");
  concept("valid concept, default profile", null, { warnings: [] });
  concept("valid concept, proj profile", null, { profile: "proj", warnings: [] });
  concept("valid concept, strict template", null, { strict: true, warnings: [] });
  concept("CRLF line endings", (f) => edit(f, (t) => t.replaceAll("\n", "\r\n")), { profile: "proj" });
  concept("v2 heading missing: warning by default", (f) => edit(f, drop("Root Cause")), { warnings: ["CONCEPT-MISSING-HEADING"] });
  concept("v2 heading missing: error with --strict-template", (f) => edit(f, drop("Rabbit Holes")), { strict: true, errors: ["CONCEPT-MISSING-HEADING"] });
  concept("all three v2 headings missing", (f) => edit(f, (t) => drop("Rabbit Holes")(drop("Experience Per UI")(drop("Root Cause")(t)))), { warnings: ["CONCEPT-MISSING-HEADING"] });
  concept("core heading missing", (f) => edit(f, drop("Success Criteria")), { errors: ["CONCEPT-MISSING-HEADING"] });
  concept("Scope subsection missing", (f) => edit(f, (t) => t.replace("### Later\n- Reports.\n", "")), { errors: ["CONCEPT-MISSING-HEADING"] });
  concept("Scope subsection empty", (f) => edit(f, (t) => t.replace("### Later\n- Reports.", "### Later\n<!-- later -->")), { errors: ["CONCEPT-EMPTY-SECTION"] });
  concept("empty section", (f) => edit(f, (t) => t.replace("## Success Criteria\n- No order is entered twice.", "## Success Criteria\n")), { errors: ["CONCEPT-EMPTY-SECTION"] });
  concept("duplicate heading", (f) => edit(f, (t) => t + "\n## Testing Focus\nAgain.\n"), { errors: ["CONCEPT-DUPLICATE-HEADING"] });
  concept("heading order", (f) => edit(f, (t) => t.replace("## Success Criteria\n- No order is entered twice.\n", "").replace("## Testing Focus", "## Success Criteria\n- Late.\n\n## Testing Focus")), { errors: ["CONCEPT-HEADING-ORDER"] });
  concept("extra H2 sections are allowed anywhere", (f) => edit(f, (t) => t.replace("## Risks And Trade-Offs", "## Decisions And Open Points For Developers\nNone yet.\n\n## Risks And Trade-Offs") + "\n## Concept Sync Log\n- none\n"), { profile: "proj", warnings: [] });
  concept("H1 of another PROJ", (f) => edit(f, (t) => t.replace("# PROJ-902 Concept", "# PROJ-77 Concept")), { errors: ["CONCEPT-H1"] });
  concept("no H1", (f) => edit(f, (t) => t.replace("# PROJ-902 Concept - demo-concept\n", "")), { errors: ["CONCEPT-H1"] });
  concept("a heading inside a code fence is not a heading", (f) => edit(f, (t) => t.replace("## Testing Focus", "```md\n## Testing Focus\n```\n\n## Testing Focus")), { warnings: [] });
  const job = /- \*\*Job to be done:\*\*.*\n/;
  concept("job to be done missing: warning", (f) => edit(f, (t) => t.replace(job, "")), { warnings: ["CONCEPT-PROBLEM-SHAPE"] });
  concept("job to be done missing: error with --strict-template", (f) => edit(f, (t) => t.replace(job, "")), { strict: true, errors: ["CONCEPT-PROBLEM-SHAPE"] });
  concept("two jobs to be done", (f) => edit(f, (t) => t.replace(job, (m) => m + m)), { warnings: ["CONCEPT-PROBLEM-SHAPE"] });
  concept("job not in the When/wants/so that form", (f) => edit(f, (t) => t.replace(job, "- **Job to be done:** Sync orders.\n")), { warnings: ["CONCEPT-PROBLEM-SHAPE"] });
  concept("problem missing", (f) => edit(f, (t) => t.replace(/- \*\*Problem:\*\*.*\n/, "")), { warnings: ["CONCEPT-PROBLEM-SHAPE"] });
  concept("status warning", (f) => edit(f, (t) => t.replace("## Status\nApproved concept", "## Status\nReady for review")), { warnings: ["CONCEPT-STATUS"] });
  concept("draft status", (f) => edit(f, (t) => t.replace("## Status\nApproved concept", "## Status\nDraft, waiting for the stakeholder")), { warnings: [] });
  concept("direction log file missing: warning", (f, proj) => fs.rmSync(path.join(proj, "1_concept/PROJ-902-direction-log.md")), { warnings: ["CONCEPT-DIRECTION-LOG-MISSING"] });
  concept("line cap: warning", (f) => edit(f, (t) => t.replace("## Testing Focus\n", "## Testing Focus\n" + "- more\n".repeat(150))), { warnings: ["CONCEPT-LINE-CAP"] });
  concept("both directions", (f) => edit(f, (t) => t.replace("## Experience Per UI", "## Candidate Directions\n- A\n- B\n\n## Experience Per UI")), { errors: ["CONCEPT-DIRECTION-CONFLICT"] });
  concept("neither direction", (f) => edit(f, drop("Selected Direction")), { errors: ["CONCEPT-MISSING-HEADING"] });
  concept("Candidate Directions while the layout is open (Carried Forward)", null, { fixture: ["valid", "concept-candidates"], profile: "proj", warnings: [] });
  concept("Candidate Directions, layout already decided: warning only", (f, proj) => edit(path.join(proj, "1b_visual-companion/layout-decision.md"), (t) => t.replace("## Carried Forward", "## Selected Direction")), { fixture: ["valid", "concept-candidates"], warnings: ["CONCEPT-SYNC-PENDING"] });
  concept("compact track", (f) => edit(f, compactBullets), { profile: "proj", warnings: [] });
  for (const n of [0, 1, 3, 4]) {
    concept("compact scope " + n, f => edit(f, t => compactBullets(t).replace("## Scope", "## Scope\nCompact scope: " + n + " stories, 1 PRD, existing modules, exclusions checked")), { strict: true, errors: n < 1 || n > 3 ? ["CONCEPT-COMPACT-SCOPE"] : [] });
  }
  const technical = text => text.replace("## Scope", "## Scope\nTechnical work: yes\nBehavior preserved: yes");
  concept("technical work", f => edit(f, t => technical(t).replace("beerfac_wireframing", "beerfac_architecture")), { strict: true, profile: "proj" });
  concept("wrong technical route", f => edit(f, technical), { strict: true, errors: ["CONCEPT-TECH-ROUTE"] });
  concept("conflicting technical scope", f => edit(f, t => technical(t) + "\nBehavior preserved: no"), { errors: ["CONCEPT-TECH-SCOPE"] });
  concept("technical scope drift", f => edit(f, t => t.replace("## Scope", "## Scope\nTechnical work: yes\nBehavior preserved: no")), { errors: ["CONCEPT-TECH-SCOPE"] });
  concept("compact track: extra bullet", (f) => edit(f, (t) => compactBullets(t).replace("- Authored via: concept compact track", "- Authored via: concept compact track\n- Reviewed: yes")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("compact track: wrong delivery track", (f) => edit(f, (t) => compactBullets(t).replace("full pipeline (in-repo build)", "discovery (Linear handoff)")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("compact track: Next Step is not beerfac_4-dev", (f) => edit(f, (t) => compactBullets(t).replace("Hand off to beerfac_4-dev in a new session.", "UI feature: beerfac_wireframing")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("without the marker the compact rules do not apply", (f) => edit(f, (t) => t.replace("- Delivery track: full pipeline (in-repo build)", "- Delivery track: discovery (Linear handoff)\n- Concept reconciled with mockups: yes")), { warnings: [] });

  // profile proj: Open Questions
  const oqBlock = (lines) => (f) => edit(f, (t) => t.replace(/## Open Questions\n[\s\S]*?(?=\n## Risks)/, `## Open Questions\n${lines}\n`));
  concept("default profile ignores a missing Open Questions block", (f) => edit(f, drop("Open Questions")), { warnings: [] });
  concept("default profile ignores a broken Open Questions block", oqBlock("- [ ] nonsense"), { warnings: [] });
  concept("proj: block missing", (f) => edit(f, drop("Open Questions")), { profile: "proj", errors: ["OQ-BLOCK-MISSING"] });
  concept("proj: 'About The Existing State' is not the block", (f) => edit(f, (t) => drop("Open Questions")(t).replace("## Risks", "## Open Questions About The Existing State\n- anything\n\n## Risks")), { profile: "proj", errors: ["OQ-BLOCK-MISSING"] });
  concept("proj: None.", oqBlock("None."), { profile: "proj", warnings: [] });
  concept("proj: empty block", oqBlock(""), { profile: "proj", errors: ["OQ-BLOCK-EMPTY"] });
  concept("proj: None. mixed with questions", oqBlock("None.\n- [ ] Q-902-02 · ask: ux · Mixed?"), { profile: "proj", errors: ["OQ-MALFORMED-LINE"] });
  concept("proj: two blocks", (f) => edit(f, (t) => t.replace("## Risks", "## Open Questions\nNone.\n\n## Risks")), { profile: "proj", errors: ["OQ-BLOCK-DUPLICATE"] });
  concept("proj: stray line", oqBlock("- [ ] Q-902-02 · ask: ux · Fine?\nSome prose."), { profile: "proj", errors: ["OQ-STRAY-LINE"] });
  concept("proj: ### groups, comments and continuation lines", oqBlock("<!-- grouped -->\n### Layout\n- [ ] Q-902-02 · ask: ux · A long question\n  with a second line?\n### Data\n<!--\nmulti line comment\n-->\n- [ ] Q-902-03 · ask: developer · Which table?"), { profile: "proj", warnings: [] });
  concept("proj: a fenced block does not count", (f) => edit(f, (t) => drop("Open Questions")(t).replace("## Risks", "```md\n## Open Questions\n```\n\n## Risks")), { profile: "proj", errors: ["OQ-BLOCK-MISSING"] });
  concept("proj: bad IDs", oqBlock("- [ ] Q-902-1 · ask: ux · Short?\n- [ ] Q-902-007 · ask: ux · Long?\n- [ ] Q-902-00 · ask: ux · Zero?\n- [ ] Q-0902-05 · ask: ux · Leading zero?\n- [ ] X-902-05 · ask: ux · Prefix?"), { profile: "proj", errors: ["OQ-BAD-ID"] });
  concept("proj: three-digit numbers are canonical", oqBlock("- [ ] Q-902-100 · ask: ux · Big?\n- [ ] Q-902-99 · ask: ux · Small?"), { profile: "proj", warnings: [] });
  concept("proj: wrong PROJ", oqBlock("- [ ] Q-903-02 · ask: ux · Whose?"), { profile: "proj", errors: ["OQ-PROJ-MISMATCH"] });
  concept("proj: missing ask", oqBlock("- [ ] Q-902-02 · Who decides?"), { profile: "proj", errors: ["OQ-MISSING-ASK"] });
  concept("proj: empty ask", oqBlock("- [ ] Q-902-02 · ask:  · Who decides?"), { profile: "proj", errors: ["OQ-MISSING-ASK"] });
  concept("proj: unknown role", oqBlock("- [ ] Q-902-02 · ask: manager · Who decides?"), { profile: "proj", errors: ["OQ-UNKNOWN-ROLE"] });
  concept("proj: missing text", oqBlock("- [ ] Q-902-02 · ask: ux"), { profile: "proj", errors: ["OQ-MISSING-TEXT"] });
  concept("proj: malformed lines", oqBlock("- [X] Q-902-02 · ask: ux · Capital X?\n- [] Q-902-03 · ask: ux · No box?\n- Q-902-04 · ask: ux · No checkbox?\n- [ ] Q-902-05 - ask: ux - Hyphens?\n- [ ] Q-902-06 · ask: ux · Open · answered: 2026-11-14 · ref: withdrawn"), { profile: "proj", errors: ["OQ-MALFORMED-LINE"] });
  concept("proj: answered without ref or with a bad date", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-13-45 · ref: withdrawn\n- [x] Q-902-04 · ask: ux · C?"), { profile: "proj", errors: ["OQ-ANSWERED-INCOMPLETE"] });
  concept("proj: answered question: refs", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14 · ref: 1_concept/PROJ-902-concept.md#scope\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-11-14 · ref: Q-902-02\n- [x] Q-902-04 · ask: ux · C? · answered: 2026-11-14 · ref: https://example.com/decision\n- [x] Q-902-05 · ask: ux · D? · answered: 2026-11-14 · ref: withdrawn\n- [x] Q-902-06 · ask: ux · E? · answered: 2026-11-14 · ref: 0_context/seed.md"), { profile: "proj", warnings: [] });
  concept("proj: unresolved refs", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14 · ref: 1_concept/PROJ-902-concept.md#no-such-heading\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-11-14 · ref: nofile.md\n- [x] Q-902-04 · ask: ux · C? · answered: 2026-11-14 · ref: Q-902-99\n- [x] Q-902-05 · ask: ux · D? · answered: 2026-11-14 · ref: ../../outside.md"), { profile: "proj", errors: ["OQ-REF-UNRESOLVED"] });
  concept("proj: duplicate ID inside the file", oqBlock("- [ ] Q-902-02 · ask: ux · A?\n- [ ] Q-902-02 · ask: ux · B?"), { profile: "proj", errors: ["OQ-DUPLICATE-ID"] });
  concept("proj: duplicate ID across seed and concept", oqBlock("- [ ] Q-902-01 · ask: ux · Again?"), { profile: "proj", errors: ["OQ-DUPLICATE-ID"] });
  concept("proj on a concept in its PROJ folder", null, { profile: "proj", warnings: [] });
  // meta
  const meta = concept("meta of a concept", null, { profile: "proj" }).meta;
  assert.deepEqual({ ...meta }, { title: "PROJ-902 Concept - demo-concept", displayTitle: "demo-concept", proj: 902, status: "approved", statusText: "Approved concept", summary: "Technicians re-enter orders that office staff already created, which costs time and introduces typos.", job: "When an order comes in, a technician wants to see it on site without typing it again, so that the work starts with the right data.", deliveryTrack: "full pipeline (in-repo build)", compactTrack: false, direction: "selected" });
  assert.equal(concept("meta: a prose Problem And Goal still gives a summary", (f) => edit(f, (t) => t.replace(/## Problem And Goal\n(?:- [^\n]*\n)+/, "## Problem And Goal\nOld prose problem.\n")), { warnings: ["CONCEPT-PROBLEM-SHAPE"] }).meta.summary, "Old prose problem.");
  const compactMeta = concept("meta of a compact concept", (f) => edit(f, compactBullets)).meta;
  assert.equal(compactMeta.compactTrack, true); assert.equal(compactMeta.deliveryTrack, "full pipeline (in-repo build)");
  assert.equal(concept("meta: candidates", null, { fixture: ["valid", "concept-candidates"] }).meta.direction, "candidates");
  assert.equal(concept("meta: draft", (f) => edit(f, (t) => t.replace("Approved concept", "Draft")), {}).meta.status, "draft");
  assert.equal(concept("meta: summary falls back to Feature Seed", (f) => edit(f, (t) => t.replace(/## Problem And Goal\n(?:- [^\n]*\n)+/, "## Problem And Goal\n<!-- later -->\n")), { errors: ["CONCEPT-EMPTY-SECTION"] }).meta.summary, "Work orders created on the web appear on the technician's device.");
  // usage and input errors keep their exit codes
  const badConcept = path.join(work, "no-such-concept.md");
  assert.equal(run(synced, ["check", "concept"]).status, 64);
  assert.equal(run(synced, ["check", "concept", badConcept]).status, 2);
  assert.match(run(synced, ["check", "concept", badConcept]).stderr, /:1: cannot read input/);
  assert.equal(run(synced, ["check", "concept", conceptOf(fresh("valid", "concept-only")), "--profile", "nope"]).status, 64);
  assert.equal(run(synced, ["check", "concept", conceptOf(fresh("valid", "concept-only")), "--bogus"]).status, 64);
  const loose = path.join(work, "loose-concept.md"); fs.copyFileSync(conceptOf(fresh("valid", "concept-only")), loose);
  assert.equal(run(synced, ["check", "concept", loose, "--profile", "default"]).status, 0, "default profile works on a loose file");
  assert.equal(run(synced, ["check", "concept", loose, "--profile", "proj"]).status, 64, "proj needs the PROJ layout");

  // 3. real lab concepts, read only (opt-in: FACTORY_LAB_SPECS=<frontend-lab>/specs)
  if (process.env.FACTORY_LAB_SPECS && provider === "codex") {
    const results = {};
    for (const dir of fs.readdirSync(process.env.FACTORY_LAB_SPECS).filter((d) => /^PROJ-(4|5|6|8|15|16)-/.test(d) && !d.endsWith("-refinement"))) {
      const x = dir.match(/^PROJ-(\d+)/)[1];
      const file = path.join(process.env.FACTORY_LAB_SPECS, dir, `1_concept/PROJ-${x}-concept.md`);
      if (fs.existsSync(file)) results[x] = gate(synced, "concept", [file, "--profile", "default"]).json.ok;
    }
    assert.deepEqual(results, { 4: false, 5: false, 6: true, 8: true, 15: true, 16: true }, "lab concepts under --profile default");
    console.log(`${provider}: lab concepts ${JSON.stringify(results)}`);
  }
}

// ---------------------------------------------------------------------------------------------
// check.completed: factory check concept|prds|architecture records one event in
// <projects>/PROJ-<X>-<theme>/logs/events.jsonl through every layout (log.mjs next to the validator in a synced
// repo, beerfac_4-dev's copy in the skill tree). Strict logging, so a lost event fails; stdout, stderr and
// the exit code equal a run with logging off. Usage errors, unreadable input, a path outside the projects folder
// and a validator without a reachable log.mjs record nothing, silently.
// ---------------------------------------------------------------------------------------------
function checkCompletedTests({ provider, skills, dispatchers, temp }) {
  const projects = path.join(temp, `${provider}-projects`);
  const proj = path.join(projects, "PROJ-902-demo-concept"), events = path.join(proj, "logs/events.jsonl");
  fs.cpSync(path.join(fixtureRoot, "valid/concept-only/PROJ-902-demo-concept"), proj, { recursive: true });
  const prds = path.join(proj, "2_PRDs"), arch = path.join(proj, "PROJ-902-architecture.md"), concept = path.join(proj, "1_concept/PROJ-902-concept.md");
  fs.mkdirSync(prds);
  const prdFile = path.join(prds, "PROJ-902-PRD-1-profile.md");
  const validPrd = prd.replaceAll("PROJ-1-", "PROJ-902-");
  fs.writeFileSync(arch, (architecture + quality).replaceAll("PROJ-1", "PROJ-902").replace("- PROJ-902-PRD-2: Other\n", "").replace("PRD-1, PRD-2", "PRD-1")
    .replace("| Data Migration | yes | new column on live table | question: default for existing users? |", "| Data Migration | no | - | n/a: no data change |"));
  const lines = () => fs.existsSync(events) ? fs.readFileSync(events, "utf8").trim().split("\n").filter(Boolean).map((l) => JSON.parse(l)) : [];
  const gate = (dispatcher, args, want) => {
    const env = (extra) => ({ ...process.env, FACTORY_PROJECTS_DIR: projects, ...extra });
    const off = spawnSync("bash", [dispatcher, "check", ...args], { encoding: "utf8", env: env({ FACTORY_LOG: "off" }) });
    const on = spawnSync("bash", [dispatcher, "check", ...args], { encoding: "utf8", env: env({ FACTORY_LOG_STRICT: "1" }) });
    assert.equal(on.status, want, `${args}: ${on.stderr}`);
    assert.deepEqual([on.status, on.stdout, on.stderr], [off.status, off.stdout, off.stderr], `${args}: logging changed the validator output`);
  };
  const expectEvent = (before, check, step, fields) => {
    const all = lines();
    assert.equal(all.length, before + 1, `one check.completed per ${check} run`);
    const event = all.at(-1);
    assert.equal(event.type, "check.completed"); assert.equal(event.proj, "PROJ-902"); assert.equal(event.theme, "demo-concept");
    assert.equal(event.step, step); assert.equal(event.actor.kind, "script");
    assert.equal(typeof event.duration_ms, "number");
    assert.deepEqual({ check: event.data.check, step: event.data.step, duration_ms: typeof event.data.duration_ms }, { check, step, duration_ms: "number" });
    for (const [key, value] of Object.entries(fields)) assert.deepEqual(key === "status" ? event.status : event.data[key], value, `${check}: ${key}`);
  };
  for (const dispatcher of dispatchers) {
    fs.writeFileSync(prdFile, validPrd);
    let n = lines().length;
    gate(dispatcher, ["prds", prds], 0); expectEvent(n++, "prds", "2", { status: "ok", ok: true, exit_code: 0, errors: 0, warnings: 0 });
    gate(dispatcher, ["architecture", arch, prds], 0); expectEvent(n++, "architecture", "3", { status: "ok", ok: true, errors: 0 });
    gate(dispatcher, ["concept", concept, "--profile", "proj", "--json"], 0); expectEvent(n++, "concept", "1", { status: "ok", ok: true, errors: 0 });
    fs.writeFileSync(concept.replace(".md", ".bak"), fs.readFileSync(concept));
    fs.writeFileSync(concept, fs.readFileSync(concept, "utf8").replace(/^## Scope$/m, "## Scoping"));
    gate(dispatcher, ["concept", concept], 1); expectEvent(n++, "concept", "1", { status: "failed", ok: false, exit_code: 1 });
    assert.ok(lines().at(-1).data.errors >= 1);
    fs.renameSync(concept.replace(".md", ".bak"), concept);
    fs.writeFileSync(prdFile, validPrd.replace("## Edge Cases\nNone", ""));
    gate(dispatcher, ["prds", prds], 1); expectEvent(n++, "prds", "2", { status: "failed", ok: false, exit_code: 1, errors: 1 });
    const archText = fs.readFileSync(arch, "utf8");
    fs.writeFileSync(arch, archText.replace("## Overview", "## Overviews"));
    gate(dispatcher, ["architecture", arch, prds], 1); expectEvent(n++, "architecture", "3", { status: "failed", ok: false, errors: 1 });
    fs.writeFileSync(arch, archText);
    // nothing recorded: usage errors, unreadable input, a PRD folder outside the projects folder
    gate(dispatcher, ["prds"], 64); gate(dispatcher, ["concept"], 64); gate(dispatcher, ["prds", path.join(proj, "absent")], 2);
    gate(dispatcher, ["prds", path.join(temp, provider, "2_PRDs")], 0);
    assert.equal(lines().length, n, "usage errors, unreadable input and paths outside the projects folder record nothing");
  }
  // a validator copied alone (no log.mjs next to it or in the skill tree): silent no-op, same output
  const lone = path.join(temp, `${provider}-lone`); fs.mkdirSync(lone);
  for (const name of ["validate-prds.mjs", "document-parser.mjs"]) fs.copyFileSync(path.join(skills, "beerfac_2_write-prd/scripts", name), path.join(lone, name));
  fs.writeFileSync(prdFile, validPrd);
  const before = lines().length;
  const run = (extra) => spawnSync(process.execPath, [path.join(lone, "validate-prds.mjs"), prds], { encoding: "utf8", env: { ...process.env, FACTORY_PROJECTS_DIR: projects, ...extra } });
  const [on, off] = [run({ FACTORY_LOG_STRICT: "1" }), run({ FACTORY_LOG: "off" })];
  assert.deepEqual([on.status, on.stdout, on.stderr], [0, off.stdout, off.stderr]);
  assert.equal(lines().length, before, "no reachable log.mjs records nothing");
}

try {
  // Scripts in renderedRoot() are byte-identical across providers (sync for all providers is covered by test-sync-framework.mjs).
  for (const provider of ["codex"]) {
    const skills = path.join(renderedRoot(), provider, "skills");
    const project = path.join(temp, provider); fs.mkdirSync(project);
    assert.equal(spawnSync("git", ["init", "-q", project]).status, 0);
    const installed = path.join(temp, `${provider}-installed`, "skills");
    fs.cpSync(skills, installed, { recursive: true });
    const sync = spawnSync(process.execPath, [path.join(installed, "beerfac_4-dev/scripts/sync-framework.mjs"), "--target", project], { encoding: "utf8" });
    assert.equal(sync.status, 0, sync.stderr);
    const directory = path.join(project, "2_PRDs"); fs.mkdirSync(directory);
    const file = path.join(directory, "PROJ-1-PRD-1-profile.md");
    const second = path.join(directory, "PROJ-1-PRD-2-other.md");
    const arch = path.join(project, "PROJ-1-architecture.md");
    const reset = () => { fs.writeFileSync(file, prd); fs.writeFileSync(second, prd.replaceAll("PRD-1", "PRD-2")); fs.writeFileSync(arch, architecture); };
    reset();
    for (const record of ["PROJ-1-PRD-1-profile-review-decisions.md", "PROJ-1-round-01-review-decisions.md", "review-changelog.md"]) fs.writeFileSync(path.join(directory, record), "not a PRD"); // 2c's records
    for (const dispatcher of [path.join(skills, "beerfac_factory/scripts/factory"), path.join(installed, "beerfac_factory/scripts/factory"), path.join(project, "scripts/factory")]) {
      const run = (kind, args, status, pattern) => {
        const result = spawnSync("bash", [dispatcher, "check", kind, ...args], { encoding: "utf8" });
        assert.equal(result.status, status, `${kind} ${args}: ${result.stderr}`);
        if (pattern) assert.match(result.stderr, pattern);
        if (status === 1) assert.match(result.stderr, /:\d+: /, "document errors must name a source line");
        return result;
      };
      run("prds", [directory], 0); run("architecture", [arch, directory], 0);
      for (const kind of ["prds", "architecture"]) {
        run(kind, [], 64); run(kind, [directory, arch, "extra"], 64);
        run(kind, kind === "prds" ? [path.join(temp, "absent")] : [path.join(temp, "absent"), directory], 2, /:1: cannot read input/);
      }
      const prdCases = [
        [prd.replace("## Dependencies\nNot applicable", ""), /Dependencies/],
        [prd.replace("## Status: In Progress", "## Status:"), /Status.*nonempty/],
        [prd.replace("## Edge Cases\nNone", "## Edge Cases\n"), /Edge Cases.*nonempty/],
        [prd.replace("**Given** a profile", "**Given**"), /Given/],
        [prd.replace("**When** saving", ""), /When/],
        [prd.replace("**Then** preferences persist", "**Then** "), /Then/],
        [prd.replace("### US-1: Save preferences", "### US-1:"), /title/],
        [prd.replace("- [ ] AC-7: Settings persist.", ""), /own acceptance/],
        [prd.replace("AC-7: Settings persist.", "AC-7: "), /AC-7.*nonempty/],
        [prd.replace("## Edge Cases", "### US-1: Again\n**Given** x\n**When** y\n**Then** z\n- [ ] AC-9: z\n\n## Edge Cases"), /duplicate story/],
        [prd.replace("## Edge Cases", "### US-2: Again\n**Given** x\n**When** y\n**Then** z\n- [ ] AC-7: z\n\n## Edge Cases"), /duplicate AC/],
        [prd + "\n- [ ] AC-8: Orphan\n", /outside a story/],
        [prd.replace("PRD-1:", "PRD-3:"), /filename.*title/],
        [prd + "\n## UI Implementation Notes\n", /UI Implementation Notes.*nonempty/],
        [prd + "\n## UI Implementation Notes\nx\n## UI Implementation Notes\ny\n", /exactly one.*UI/],
        [prd + "\n## Dependencies\nNone\n", /exactly one.*Dependencies/],
      ];
      for (const [text, pattern] of prdCases) { fs.writeFileSync(file, text); run("prds", [directory], 1, pattern); }
      reset();
      for (const text of [prd.replace("# PROJ-1-PRD-1:", "# PROJ-1 PRD-1:"), prd.replace("### US-1:", "## US-1 —"), prd.replaceAll("\n", "\r\n"), prd + "\n## UI Implementation Notes\nUse screen A.\n", prd + "\n````md\n## Dependencies\n- [ ] AC-7: example\n```\n### US-99: example\n````\n"]) {
        fs.writeFileSync(file, text); run("prds", [directory], 0);
      }
      reset();
      const duplicate = path.join(directory, "PROJ-1-PRD-1-copy.md"); fs.writeFileSync(duplicate, prd);
      run("prds", [directory], 1, /duplicate PRD/); fs.unlinkSync(duplicate);
      const foreign = path.join(directory, "PROJ-2-PRD-1-copy.md"); fs.writeFileSync(foreign, prd.replaceAll("PROJ-1", "PROJ-2"));
      run("prds", [directory], 1, /mixed PROJ/); fs.unlinkSync(foreign);
      const empty = path.join(project, "empty"); fs.mkdirSync(empty, { recursive: true }); run("prds", [empty], 1, /at least one PRD/);
      const archCases = [
        [architecture.replace("## Overview", "## Other"), /Overview/],
        [architecture.replace("PROJ-1 Architecture", "PROJ-2 Architecture"), /filename.*title/],
        [architecture.replace("- PROJ-1-PRD-2: Other", ""), /PRDs Covered/],
        [architecture.replace("- PROJ-1-PRD-2: Other", "- PROJ-1-PRD-1: Other"), /PRDs Covered/],
        [architecture.replace("PROJ-1-PRD-2: Other", "PROJ-9-PRD-2: Other"), /PRDs Covered/],
        [architecture.replace("**Affects:** PRD-1, PRD-2", "**Affects:** PRD-9"), /unknown PRD-9/],
        [architecture.replace("**Affects:** PRD-1, PRD-2", "**Affects:** PRD-1, all"), /all alone/],
        [architecture.replace("**Affects:** PRD-1, PRD-2", "**Affects:** PROJ-9-PRD-1"), /all alone/],
        [architecture.replace("### Decision 4:", "### Decision four:"), /must read/],
        [architecture.replace("### Decision 4: Reuse the service", "### Decision 4:"), /title/],
        [architecture.replace("**Summary:** Keep the current transaction boundary.", ""), /needs both/],
        [architecture.replace("**Summary:** Keep the current transaction boundary.", "**Summary:** Keep it.\n**Summary:** Again."), /two.*Summary/],
        [architecture.replace("**Changes baseline:** docs/ARCHITECTURE.md § Storage", "**Changes baseline:**"), /baseline.*nonempty/],
        [architecture + "\n## Overview\nAgain\n", /exactly one.*Overview/],
        [architecture + "\n## Data Model\nx\n## Data Model\ny\n", /exactly one.*Data Model/],
        [architecture + "\n### Flow 8: Again\n**Affects:** all\n**Summary:** Again.\n", /duplicate Flow/],
        [architecture.replace("## Key Flows", "### Decision 4: Again\n**Affects:** all\n**Summary:** Again.\n\n## Key Flows"), /duplicate Decision/],
        [architecture.replace("### Flow 8: Save\n**Affects:** all\n**Summary:** Validate before writing.", "Text without items."), /no.*items/],
      ];
      const release = `
## Release Plan
| Step | Phase | Where | Action | Owner | Verify | Rollback |
|---|---|---|---|---|---|---|
| R1 | code | api | Add the column, nullable | agent | migration test | drop the column |
| R2 | post-deploy | every tenant DB | Backfill the default | ops | count of null rows is 0 | irreversible: old value not kept |
`;
      const opsQuality = quality.replace("| Operational Excellence | no | - | n/a: single repository |", "| Operational Excellence | yes | backfill after deploy | R2 |");
      fs.writeFileSync(arch, architecture + opsQuality + release); run("architecture", [arch, directory], 0);
      // A file name like lib/R2.ts is no step reference, and an escaped pipe stays inside its cell.
      fs.writeFileSync(arch, architecture + quality.replace("Decision 4; existing: api/src/Security/Voter.php", "existing: lib/R2.ts")); run("architecture", [arch, directory], 1, /Data Migration applies/);
      fs.writeFileSync(arch, architecture + opsQuality.replace("| Reliability | yes | partial save | Flow 8 |", "| Reliability | yes | partial save | existing: lib/R7.ts |") + release.replace("Backfill the default", "Backfill: `psql \\| tee log`")); run("architecture", [arch, directory], 0);
      archCases.push(
        [architecture + quality, /Data Migration applies, so the architecture needs a ## Release Plan/],
        [architecture + opsQuality.replace("| R2 |", "| R7 |") + release, /names R7, which the Release Plan does not define/],
        [architecture + opsQuality + release.replace("| R2 | post-deploy", "| R1 | post-deploy"), /duplicate R1/],
        [architecture + opsQuality + release.replace("| R2 | post-deploy", "| R2 | later"), /R2 Phase must be one of/],
        [architecture + opsQuality + release.replace("| ops | count of null rows is 0 |", "| - | count of null rows is 0 |"), /R2 needs a Owner/],
        [architecture + opsQuality + release.replace("| R1 | code", "| Step1 | code"), /Step must read R<n>/],
        [architecture + opsQuality + release.replace(" drop the column |", ""), /needs 7 cells/],
        [architecture + quality.replace("| Cost | no | - | n/a: no new resource |\n", ""), /missing: Cost/],
        [architecture + quality.replace("| Cost |", "| Price |"), /unknown lens 'Price'/],
        [architecture + quality + "| Cost | no | - | n/a: again |\n", /Cost listed twice/],
        [architecture + quality.replace("Decision 4; existing", "Decision 9; existing"), /names Decision 9/],
        [architecture + quality.replace("| Scalability | no | - | n/a: one row per user |", "| Scalability | no | - | small |"), /n\/a: <reason>/],
        [architecture + quality.replace("| Reliability | yes | partial save | Flow 8 |", "| Reliability | yes | partial save | later |"), /needs a Decision N/],
        [architecture + quality.replace("| Performance | no |", "| Performance | maybe |"), /yes or no/],
        [architecture + quality.replace("| Scalability | no | - | n/a: one row per user |\n", "").replace("| Cost |", "| Scalability | no | - | n/a: one row per user |\n| Cost |"), /in this order/],
      );
      for (const [text, pattern] of archCases) { fs.writeFileSync(arch, text); run("architecture", [arch, directory], 1, pattern); }
      for (const text of [architecture.replace(/\n## Key Flows[\s\S]*/, "\n"), architecture.replaceAll("\n", "\r\n"), architecture + "\n````mermaid\n## Overview\n### Flow 8: fake\n```\n**Summary:** fake\n````\n"]) {
        fs.writeFileSync(arch, text); run("architecture", [arch, directory], 0);
      }
      reset();
      // Historical commands keep their distinct invocation/parse exit codes.
      for (const [args, status] of [[["check", "plan"], 2], [["check", "plan", "--stories"], 64], [["check", "plan", "--stories", arch], 2], [["render", "slice"], 2], [["render", "slice", arch, "US-404"], 1], [["render", "context"], 64], [["render", "context", "check", "missing", "demo"], 2]]) {
        const result = spawnSync("bash", [dispatcher, ...args], { cwd: project, encoding: "utf8" }); assert.equal(result.status, status, result.stderr);
      }
    }
    await conceptGateTests({ provider, skills, dispatchers: [path.join(skills, "beerfac_factory/scripts/factory"), path.join(installed, "beerfac_factory/scripts/factory"), path.join(project, "scripts/factory")], temp });
    checkCompletedTests({ provider, skills, dispatchers: [path.join(skills, "beerfac_factory/scripts/factory"), path.join(installed, "beerfac_factory/scripts/factory"), path.join(project, "scripts/factory")], temp });
    // Pure modules expose only readers: no filesystem, process, child process or CLI side effects.
    for (const relative of ["beerfac_4-dev/scripts/document-parser.mjs", "beerfac_3_architecture/scripts/architecture-parser.mjs"]) {
      const source = fs.readFileSync(path.join(skills, relative), "utf8");
      assert.doesNotMatch(source, /node:(?:fs|child_process)|process\.|console\./);
      const module = await import(pathToFileURL(path.join(skills, relative)));
      assert.ok(Object.values(module).some(value => typeof value === "function"));
      if (module.parseStories) {
        const id = 'PROJ-1-PRD-1-US-1', ac = `${id}-AC-1`;
        const ordinary = `## ${id}: Example\n- [ ] ${ac}: Ordinary inline text.\n\n~~~text\n- [ ] ${ac}:\n\`\`\`md\nExample only\n\`\`\`\n~~~\n`;
        assert.equal(module.parseStories(ordinary)[0].acs.length, 1);
        assert.equal(module.parseStories(ordinary)[0].acs[0].text, 'Ordinary inline text.');
      }
    }
    console.log(`${provider}: document validation, exit codes, pure imports and all distribution layouts passed`);
  }
} finally { fs.rmSync(temp, { recursive: true, force: true }); }
