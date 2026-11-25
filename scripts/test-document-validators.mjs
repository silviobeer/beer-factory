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
// Prototype-hub gates: chain check concept, chain check proto, chain proto sitemap|dev|build.
// Fixtures: scripts/fixtures/prototype-hub/{valid,invalid}/<case>/ (PROJ folder + EXPECTED.md).
// ---------------------------------------------------------------------------------------------
const hubRoot = path.join(root, "scripts/fixtures/prototype-hub");
const expectedOf = (dir) => {
  const out = {};
  for (const line of fs.readFileSync(path.join(dir, "EXPECTED.md"), "utf8").match(/^---\n([\s\S]*?)\n---/)[1].split("\n")) {
    const kv = line.match(/^([a-z]+):\s*(.*)$/); if (kv) out[kv[1]] = kv[2].trim();
  }
  return out;
};
const listOf = (value) => (value ?? "[]").replace(/[\[\]]/g, "").split(",").map((v) => v.trim()).filter(Boolean).sort();

async function prototypeHubTests({ provider, skills, chains, temp }) {
  const synced = chains[chains.length - 1];
  const run = (chain, args, env = {}) => spawnSync("bash", [chain, ...args], { encoding: "utf8", env: { ...process.env, ...env } });
  const gate = (chain, kind, args, env) => {
    const result = run(chain, ["check", kind, ...args, "--json"], env);
    let json = null; try { json = JSON.parse(result.stdout); } catch { /* usage or input error */ }
    return { status: result.status, json, stderr: result.stderr, stdout: result.stdout };
  };
  const codes = (list) => [...new Set(list.map((f) => f.code))].sort();
  const work = path.join(temp, `${provider}-hub`); fs.mkdirSync(work);
  let counter = 0;
  const fresh = (kind, name) => {
    const dest = path.join(work, String(counter++));
    fs.cpSync(path.join(hubRoot, kind, name), dest, { recursive: true });
    return path.join(dest, fs.readdirSync(dest).find((d) => d.startsWith("PROJ-")));
  };
  const projNumber = (proj) => Number(path.basename(proj).match(/^PROJ-(\d+)/)[1]);
  const conceptOf = (proj) => path.join(proj, `1_concept/PROJ-${projNumber(proj)}-concept.md`);
  const edit = (file, fn) => fs.writeFileSync(file, fn(fs.readFileSync(file, "utf8")));
  const { renderSitemapHtml } = await import(pathToFileURL(path.join(skills, "beer_1d_fac_prototyping/scripts/proto-sitemap.mjs")));
  const sitemapOf = (proj, fn, { regen = true, minify = false } = {}) => {
    const file = path.join(proj, "1d_prototypes/sitemap.json");
    const json = JSON.parse(fs.readFileSync(file, "utf8")); fn(json);
    fs.writeFileSync(file, JSON.stringify(json, null, minify ? 0 : 2));
    if (regen) fs.writeFileSync(path.join(proj, "1d_prototypes/sitemap.html"), renderSitemapHtml(json));
  };

  // 0. the shared parser: pure, and the same module in every copy
  for (const relative of ["beer_1_concept/scripts/document-parser.mjs", "beer_1d_fac_prototyping/scripts/document-parser.mjs", "beer_2_requirements-engineer/scripts/document-parser.mjs"]) {
    assert.doesNotMatch(fs.readFileSync(path.join(skills, relative), "utf8"), /node:(?:fs|child_process)|process\.|console\./, `${relative} must stay a pure reader`);
  }
  const parser = await import(pathToFileURL(path.join(skills, "beer_4_writing-plans/scripts/document-parser.mjs")));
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

  // 1. every example, through every chain layout: the union of both gates' error codes is EXPECTED.md's set
  for (const kind of ["valid", "invalid"]) {
    for (const name of fs.readdirSync(path.join(hubRoot, kind)).sort()) {
      const meta = expectedOf(path.join(hubRoot, kind, name));
      const proj = fresh(kind, name);
      for (const chain of chains) {
        const found = [];
        const c = fs.existsSync(conceptOf(proj)) ? gate(chain, "concept", [conceptOf(proj), "--profile", meta.profile ?? "hub"]) : null;
        if (c) { assert.ok(c.json, `${kind}/${name}: ${c.stderr}`); found.push(...c.json.errors); assert.equal(c.status, c.json.ok ? 0 : 1); }
        const p = gate(chain, "proto", [proj, "--skip-drift"]);
        assert.ok(p.json, `${kind}/${name}: ${p.stderr}`); found.push(...p.json.errors); assert.equal(p.status, p.json.ok ? 0 : 1);
        assert.deepEqual(codes(found), listOf(meta.errors), `${provider} ${kind}/${name}: ${JSON.stringify(found)}`);
        assert.equal(p.json.meta.stage, meta.stage, `${kind}/${name}: stage`);
        assert.equal(kind === "valid", found.length === 0);
      }
    }
  }

  // 2. chain check concept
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
  const compactBullets = (t) => t.replace(/## Handoff Readiness\n- Delivery track: full chain \(in-repo build\)/, "## Handoff Readiness\n- Delivery track: full chain (in-repo build)\n- Authored via: concept compact track").replace("- UI feature: beer_visual-companion", "- Hand off to beer_writing-plans in a new session.");
  concept("valid concept, default profile", null, { warnings: [] });
  concept("valid concept, hub profile", null, { profile: "hub", warnings: [] });
  concept("valid concept, strict template", null, { strict: true, warnings: [] });
  concept("CRLF line endings", (f) => edit(f, (t) => t.replaceAll("\n", "\r\n")), { profile: "hub" });
  concept("v2 heading missing: warning by default", (f) => edit(f, drop("Root Cause")), { warnings: ["CONCEPT-MISSING-HEADING"] });
  concept("v2 heading missing: error with --strict-template", (f) => edit(f, drop("Rabbit Holes")), { strict: true, errors: ["CONCEPT-MISSING-HEADING"] });
  concept("all three v2 headings missing", (f) => edit(f, (t) => drop("Rabbit Holes")(drop("Experience Per UI")(drop("Root Cause")(t)))), { warnings: ["CONCEPT-MISSING-HEADING"] });
  concept("core heading missing", (f) => edit(f, drop("Success Criteria")), { errors: ["CONCEPT-MISSING-HEADING"] });
  concept("Scope subsection missing", (f) => edit(f, (t) => t.replace("### Later\n- Reports.\n", "")), { errors: ["CONCEPT-MISSING-HEADING"] });
  concept("Scope subsection empty", (f) => edit(f, (t) => t.replace("### Later\n- Reports.", "### Later\n<!-- later -->")), { errors: ["CONCEPT-EMPTY-SECTION"] });
  concept("empty section", (f) => edit(f, (t) => t.replace("## Success Criteria\n- No order is entered twice.", "## Success Criteria\n")), { errors: ["CONCEPT-EMPTY-SECTION"] });
  concept("duplicate heading", (f) => edit(f, (t) => t + "\n## Testing Focus\nAgain.\n"), { errors: ["CONCEPT-DUPLICATE-HEADING"] });
  concept("heading order", (f) => edit(f, (t) => t.replace("## Success Criteria\n- No order is entered twice.\n", "").replace("## Testing Focus", "## Success Criteria\n- Late.\n\n## Testing Focus")), { errors: ["CONCEPT-HEADING-ORDER"] });
  concept("extra H2 sections are allowed anywhere", (f) => edit(f, (t) => t.replace("## Risks And Trade-Offs", "## Decisions And Open Points For Developers\nNone yet.\n\n## Risks And Trade-Offs") + "\n## Concept Sync Log\n- none\n"), { profile: "hub", warnings: [] });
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
  concept("Candidate Directions while the layout is open (Carried Forward)", null, { fixture: ["valid", "concept-candidates"], profile: "hub", warnings: [] });
  concept("Candidate Directions, layout already decided: warning only", (f, proj) => edit(path.join(proj, "1b_visual-companion/layout-decision.md"), (t) => t.replace("## Carried Forward", "## Selected Direction")), { fixture: ["valid", "concept-candidates"], warnings: ["CONCEPT-SYNC-PENDING"] });
  concept("compact track", (f) => edit(f, compactBullets), { profile: "hub", warnings: [] });
  concept("compact track: extra bullet", (f) => edit(f, (t) => compactBullets(t).replace("- Authored via: concept compact track", "- Authored via: concept compact track\n- Reviewed: yes")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("compact track: wrong delivery track", (f) => edit(f, (t) => compactBullets(t).replace("full chain (in-repo build)", "discovery (Linear handoff)")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("compact track: Next Step is not beer_writing-plans", (f) => edit(f, (t) => compactBullets(t).replace("Hand off to beer_writing-plans in a new session.", "UI feature: beer_visual-companion")), { errors: ["CONCEPT-COMPACT-SHAPE"] });
  concept("without the marker the compact rules do not apply", (f) => edit(f, (t) => t.replace("- Delivery track: full chain (in-repo build)", "- Delivery track: discovery (Linear handoff)\n- Concept reconciled with mockups: yes")), { warnings: [] });

  // profile hub: Open Questions
  const oqBlock = (lines) => (f) => edit(f, (t) => t.replace(/## Open Questions\n[\s\S]*?(?=\n## Risks)/, `## Open Questions\n${lines}\n`));
  concept("default profile ignores a missing Open Questions block", (f) => edit(f, drop("Open Questions")), { warnings: [] });
  concept("default profile ignores a broken Open Questions block", oqBlock("- [ ] nonsense"), { warnings: [] });
  concept("hub: block missing", (f) => edit(f, drop("Open Questions")), { profile: "hub", errors: ["OQ-BLOCK-MISSING"] });
  concept("hub: 'About The Existing State' is not the block", (f) => edit(f, (t) => drop("Open Questions")(t).replace("## Risks", "## Open Questions About The Existing State\n- anything\n\n## Risks")), { profile: "hub", errors: ["OQ-BLOCK-MISSING"] });
  concept("hub: None.", oqBlock("None."), { profile: "hub", warnings: [] });
  concept("hub: empty block", oqBlock(""), { profile: "hub", errors: ["OQ-BLOCK-EMPTY"] });
  concept("hub: None. mixed with questions", oqBlock("None.\n- [ ] Q-902-02 · ask: ux · Mixed?"), { profile: "hub", errors: ["OQ-MALFORMED-LINE"] });
  concept("hub: two blocks", (f) => edit(f, (t) => t.replace("## Risks", "## Open Questions\nNone.\n\n## Risks")), { profile: "hub", errors: ["OQ-BLOCK-DUPLICATE"] });
  concept("hub: stray line", oqBlock("- [ ] Q-902-02 · ask: ux · Fine?\nSome prose."), { profile: "hub", errors: ["OQ-STRAY-LINE"] });
  concept("hub: ### groups, comments and continuation lines", oqBlock("<!-- grouped -->\n### Layout\n- [ ] Q-902-02 · ask: ux · A long question\n  with a second line?\n### Data\n<!--\nmulti line comment\n-->\n- [ ] Q-902-03 · ask: developer · Which table?"), { profile: "hub", warnings: [] });
  concept("hub: a fenced block does not count", (f) => edit(f, (t) => drop("Open Questions")(t).replace("## Risks", "```md\n## Open Questions\n```\n\n## Risks")), { profile: "hub", errors: ["OQ-BLOCK-MISSING"] });
  concept("hub: bad IDs", oqBlock("- [ ] Q-902-1 · ask: ux · Short?\n- [ ] Q-902-007 · ask: ux · Long?\n- [ ] Q-902-00 · ask: ux · Zero?\n- [ ] Q-0902-05 · ask: ux · Leading zero?\n- [ ] X-902-05 · ask: ux · Prefix?"), { profile: "hub", errors: ["OQ-BAD-ID"] });
  concept("hub: three-digit numbers are canonical", oqBlock("- [ ] Q-902-100 · ask: ux · Big?\n- [ ] Q-902-99 · ask: ux · Small?"), { profile: "hub", warnings: [] });
  concept("hub: wrong PROJ", oqBlock("- [ ] Q-903-02 · ask: ux · Whose?"), { profile: "hub", errors: ["OQ-PROJ-MISMATCH"] });
  concept("hub: missing ask", oqBlock("- [ ] Q-902-02 · Who decides?"), { profile: "hub", errors: ["OQ-MISSING-ASK"] });
  concept("hub: empty ask", oqBlock("- [ ] Q-902-02 · ask:  · Who decides?"), { profile: "hub", errors: ["OQ-MISSING-ASK"] });
  concept("hub: unknown role", oqBlock("- [ ] Q-902-02 · ask: manager · Who decides?"), { profile: "hub", errors: ["OQ-UNKNOWN-ROLE"] });
  concept("hub: missing text", oqBlock("- [ ] Q-902-02 · ask: ux"), { profile: "hub", errors: ["OQ-MISSING-TEXT"] });
  concept("hub: malformed lines", oqBlock("- [X] Q-902-02 · ask: ux · Capital X?\n- [] Q-902-03 · ask: ux · No box?\n- Q-902-04 · ask: ux · No checkbox?\n- [ ] Q-902-05 - ask: ux - Hyphens?\n- [ ] Q-902-06 · ask: ux · Open · answered: 2026-11-14 · ref: withdrawn"), { profile: "hub", errors: ["OQ-MALFORMED-LINE"] });
  concept("hub: answered without ref or with a bad date", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-13-45 · ref: withdrawn\n- [x] Q-902-04 · ask: ux · C?"), { profile: "hub", errors: ["OQ-ANSWERED-INCOMPLETE"] });
  concept("hub: answered question: refs", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14 · ref: 1_concept/PROJ-902-concept.md#scope\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-11-14 · ref: Q-902-02\n- [x] Q-902-04 · ask: ux · C? · answered: 2026-11-14 · ref: https://example.com/decision\n- [x] Q-902-05 · ask: ux · D? · answered: 2026-11-14 · ref: withdrawn\n- [x] Q-902-06 · ask: ux · E? · answered: 2026-11-14 · ref: 0_context/seed.md"), { profile: "hub", warnings: [] });
  concept("hub: unresolved refs", oqBlock("- [x] Q-902-02 · ask: ux · A? · answered: 2026-11-14 · ref: 1_concept/PROJ-902-concept.md#no-such-heading\n- [x] Q-902-03 · ask: ux · B? · answered: 2026-11-14 · ref: nofile.md\n- [x] Q-902-04 · ask: ux · C? · answered: 2026-11-14 · ref: Q-902-99\n- [x] Q-902-05 · ask: ux · D? · answered: 2026-11-14 · ref: ../../outside.md"), { profile: "hub", errors: ["OQ-REF-UNRESOLVED"] });
  concept("hub: duplicate ID inside the file", oqBlock("- [ ] Q-902-02 · ask: ux · A?\n- [ ] Q-902-02 · ask: ux · B?"), { profile: "hub", errors: ["OQ-DUPLICATE-ID"] });
  concept("hub: duplicate ID across seed and concept", oqBlock("- [ ] Q-902-01 · ask: ux · Again?"), { profile: "hub", errors: ["OQ-DUPLICATE-ID"] });
  concept("hub needs the PROJ layout", null, { profile: "hub", warnings: [] });
  // meta
  const meta = concept("meta of a concept", null, { profile: "hub" }).meta;
  assert.deepEqual({ ...meta }, { title: "PROJ-902 Concept - demo-concept", displayTitle: "demo-concept", proj: 902, status: "approved", statusText: "Approved concept", summary: "Technicians re-enter orders that office staff already created, which costs time and introduces typos.", job: "When an order comes in, a technician wants to see it on site without typing it again, so that the work starts with the right data.", deliveryTrack: "full chain (in-repo build)", compactTrack: false, direction: "selected" });
  assert.equal(concept("meta: a prose Problem And Goal still gives a summary", (f) => edit(f, (t) => t.replace(/## Problem And Goal\n(?:- [^\n]*\n)+/, "## Problem And Goal\nOld prose problem.\n")), { warnings: ["CONCEPT-PROBLEM-SHAPE"] }).meta.summary, "Old prose problem.");
  const compactMeta = concept("meta of a compact concept", (f) => edit(f, compactBullets)).meta;
  assert.equal(compactMeta.compactTrack, true); assert.equal(compactMeta.deliveryTrack, "full chain (in-repo build)");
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
  assert.equal(run(synced, ["check", "concept", loose, "--profile", "hub"]).status, 64, "hub needs the PROJ layout");

  // 3. chain check proto
  const proto = (label, mutate, { errors = [], warnings, fixture = ["valid", "full-web-mobile"], env, notes, drift = false } = {}) => {
    const proj = fresh(...fixture);
    const result = mutate?.(proj);
    const target = typeof result === "string" ? result : proj;
    const g = gate(synced, "proto", drift ? [target] : [target, "--skip-drift"], env);
    assert.ok(g.json, `${label}: ${g.stderr}`);
    assert.deepEqual(codes(g.json.errors), errors.slice().sort(), `${label}: ${JSON.stringify(g.json.errors)}`);
    if (warnings) assert.deepEqual(codes(g.json.warnings), warnings.slice().sort(), `${label}: warnings ${JSON.stringify(g.json.warnings)}`);
    assert.equal(g.status, errors.length ? 1 : 0, label);
    if (notes) for (const pattern of notes) assert.match(g.json.notes.join("\n"), pattern, label);
    if (errors.length) assert.match(run(synced, ["check", "proto", target]).stderr, /:\d+: error [A-Z0-9-]+: /, `${label}: text output names a line`);
    return g.json;
  };
  const flowWarning = ["HANDOFF-FLOW-NOT-DESCRIBED"];
  proto("valid prototype", null, { warnings: flowWarning });
  proto("flows described in the handoff", (proj) => edit(path.join(proj, "1d_prototypes/implementation-handoff.md"), (t) => t.replace("## Interaction Contract", "### Create an order on the web, see it on the device\nSee above.\n\n## Interaction Contract")), { warnings: [] });
  const json = proto("meta of a prototype", null, { warnings: flowWarning }).meta;
  assert.deepEqual(json, { proj: 903, theme: "demo-full", stage: "prototype", platforms: ["web", "mobile"], nodeCount: 5, screenCount: 4, crossPlatform: true, iterationCount: 2, drift: { compared: 0, skipped: 2 } });
  proto("no prototype folder: nothing to check", null, { fixture: ["valid", "concept-only"], notes: [/no 1d_prototypes/] });
  proto("folder name", (proj) => { const to = path.join(path.dirname(proj), "PROJ-0903-Demo"); fs.renameSync(proj, to); return to; }, { errors: ["LAYOUT-FOLDER-NAME"] });
  proto("no stage", (proj) => { const to = path.join(path.dirname(proj), "PROJ-950-empty"); fs.mkdirSync(to); return to; }, { errors: ["LAYOUT-NO-STAGE"] });
  proto("stage without concept: warning", (proj) => { fs.rmSync(path.join(proj, "1_concept"), { recursive: true }); sitemapOf(proj, (j) => { delete j.nodes[1].conceptRef; }); }, { warnings: ["LAYOUT-STAGE-GAP", ...flowWarning] });
  proto("machine files and ignored folders do not disturb", (proj) => { fs.mkdirSync(path.join(proj, "1d_prototypes/_dropped/old"), { recursive: true }); fs.writeFileSync(path.join(proj, "1d_prototypes/_dropped/old/Junk.tsx"), "x"); fs.writeFileSync(path.join(proj, ".state.lock"), ""); }, { warnings: flowWarning });
  // sitemap: stale / drifting from the JSON
  proto("sitemap.html stale after a change of sitemap.json", (proj) => sitemapOf(proj, (j) => { j.nodes[1].title = "Orders overview"; }, { regen: false }), { errors: ["SITEMAP-HTML-STALE"] });
  proto("sitemap.html without the hash tag", (proj) => edit(path.join(proj, "1d_prototypes/sitemap.html"), (t) => t.replace(/<meta name="sitemap-source-sha256"[^>]*>/, "")), { errors: ["SITEMAP-HTML-STALE"] });
  proto("sitemap.html missing", (proj) => fs.rmSync(path.join(proj, "1d_prototypes/sitemap.html")), { errors: ["SITEMAP-HTML-MISSING"] });
  proto("reformatted sitemap.json keeps the same hash", (proj) => sitemapOf(proj, () => {}, { regen: false, minify: true }), { warnings: flowWarning });
  proto("sitemap.json missing", (proj) => fs.rmSync(path.join(proj, "1d_prototypes/sitemap.json")), { errors: ["SITEMAP-MISSING"], warnings: ["LAYOUT-STAGE-GAP"].slice(0, 0) });
  proto("sitemap.json is not JSON", (proj) => fs.writeFileSync(path.join(proj, "1d_prototypes/sitemap.json"), "{ nope"), { errors: ["SITEMAP-SCHEMA"] });
  proto("schema: missing title, extra property, bad id", (proj) => sitemapOf(proj, (j) => { delete j.nodes[1].title; j.nodes[2].colour = "red"; j.nodes[3].id = "Bad_ID"; }), { errors: ["SITEMAP-SCHEMA"] });
  proto("schema: a screen needs the state normal and a role", (proj) => sitemapOf(proj, (j) => { j.nodes[2].states = ["error"]; j.nodes[1].roles = []; }), { errors: ["SITEMAP-SCHEMA"] });
  proto("schema: a group must not have a source", (proj) => sitemapOf(proj, (j) => { j.nodes[0].source = "web/OrdersList.tsx"; j.nodes[0].route = "/x"; }), { errors: ["SITEMAP-SCHEMA"] });
  proto("schema: source outside the platform folder", (proj) => sitemapOf(proj, (j) => { j.nodes[1].source = "mobile/OrdersList.tsx"; }), { errors: ["SITEMAP-SCHEMA"] });
  proto("invalid platform short-circuits the rest", (proj) => sitemapOf(proj, (j) => { j.nodes[1].platform = "tablet"; j.edges[0].to = "nowhere"; }), { errors: ["SITEMAP-INVALID-PLATFORM"] });
  proto("proj and theme must match the folder", (proj) => sitemapOf(proj, (j) => { j.proj = 77; j.theme = "other"; }), { errors: ["SITEMAP-PROJ-MISMATCH"] });
  proto("duplicate node id", (proj) => sitemapOf(proj, (j) => { j.nodes.push({ ...j.nodes[2], route: "/orders/other" }); }), { errors: ["SITEMAP-DUPLICATE-ID"] });
  proto("duplicate flow id", (proj) => sitemapOf(proj, (j) => { j.flows.push({ ...j.flows[0] }); }), { errors: ["SITEMAP-DUPLICATE-ID"] });
  proto("unknown parent", (proj) => sitemapOf(proj, (j) => { j.nodes[2].parent = "web-nowhere"; }), { errors: ["SITEMAP-PARENT-UNKNOWN"] });
  proto("parent on another platform", (proj) => sitemapOf(proj, (j) => { j.nodes[4].parent = "web-orders-list"; }), { errors: ["SITEMAP-PARENT-PLATFORM"] });
  proto("parent cycle is reported once", (proj) => sitemapOf(proj, (j) => { j.nodes[1].parent = "web-order-dialog"; }), { errors: ["SITEMAP-PARENT-CYCLE"] });
  proto("same route twice on a platform", (proj) => sitemapOf(proj, (j) => { j.nodes[2].route = "/orders"; }), { errors: ["SITEMAP-ROUTE-DUPLICATE"] });
  proto("same route on two platforms is fine", null, { warnings: flowWarning });
  proto("source file missing", (proj) => fs.rmSync(path.join(proj, "1d_prototypes/web/OrderDialog.tsx")), { errors: ["SITEMAP-SOURCE-MISSING"] });
  proto("conceptRef that does not resolve", (proj) => sitemapOf(proj, (j) => { j.nodes[1].conceptRef = "no-such-heading"; }), { errors: ["SITEMAP-CONCEPTREF-UNRESOLVED"] });
  proto("conceptRef without a concept", (proj) => fs.rmSync(path.join(proj, "1_concept"), { recursive: true }), { errors: ["SITEMAP-CONCEPTREF-UNRESOLVED"], warnings: ["LAYOUT-STAGE-GAP", ...flowWarning] });
  proto("edge to an unknown node", (proj) => sitemapOf(proj, (j) => { j.edges[0].to = "mobile-settings"; }), { errors: ["SITEMAP-EDGE-UNKNOWN-NODE"] });
  proto("edge self loop", (proj) => sitemapOf(proj, (j) => { j.edges.push({ from: "web-orders-list", to: "web-orders-list", label: "reloads" }); }), { errors: ["SITEMAP-EDGE-SELF-LOOP"] });
  proto("duplicate edge", (proj) => sitemapOf(proj, (j) => { j.edges.push({ ...j.edges[2] }); }), { errors: ["SITEMAP-EDGE-DUPLICATE"] });
  proto("edge state that the node does not have", (proj) => sitemapOf(proj, (j) => { j.edges[1].toState = "locked"; j.edges[1].fromState = "locked"; }), { errors: ["SITEMAP-EDGE-UNKNOWN-STATE"] });
  proto("edge flow that is not declared", (proj) => sitemapOf(proj, (j) => { j.edges[0].flow = "nope"; }), { errors: ["SITEMAP-EDGE-UNKNOWN-FLOW"] });
  proto("platform folder missing", (proj) => fs.rmSync(path.join(proj, "1d_prototypes/mobile"), { recursive: true }), { errors: ["LAYOUT-MISSING-DIR", "SITEMAP-SOURCE-MISSING"] });
  proto("two platforms need shared/", (proj) => fs.rmSync(path.join(proj, "1d_prototypes/shared"), { recursive: true }), { errors: ["LAYOUT-MISSING-DIR"] });
  // handoff
  const handoff = (proj) => path.join(proj, "1d_prototypes/implementation-handoff.md");
  proto("handoff missing", (proj) => fs.rmSync(handoff(proj)), { errors: ["HANDOFF-MISSING"] });
  proto("handoff H1", (proj) => edit(handoff(proj), (t) => t.replace("UI Implementation Handoff", "Handoff")), { errors: ["HANDOFF-H1"] });
  proto("handoff heading missing", (proj) => edit(handoff(proj), (t) => t.replace("## Demo-Only In Mockup\n", "## Demo Only\n")), { errors: ["HANDOFF-MISSING-HEADING"] });
  proto("handoff heading order", (proj) => edit(handoff(proj), (t) => t.replace("## Project Mode\nbrownfield\n\n", "").replace("## Open UI Risks", "## Project Mode\nbrownfield\n\n## Open UI Risks")), { errors: ["HANDOFF-HEADING-ORDER"] });
  proto("handoff section empty", (proj) => edit(handoff(proj), (t) => t.replace("## Project Mode\nbrownfield", "## Project Mode\n")), { errors: ["HANDOFF-EMPTY-SECTION"] });
  proto("None. counts as content", (proj) => edit(handoff(proj), (t) => t.replace("## Project Mode\nbrownfield", "## Project Mode\nNone.")), { warnings: flowWarning });
  proto("handoff screen that is not in the sitemap", (proj) => edit(handoff(proj), (t) => t.replace("| Sitemap |", "| `web-reports` — reports | `web/Reports.tsx` | `/reports` | not required |\n| Sitemap |")), { errors: ["HANDOFF-SCREEN-NOT-IN-SITEMAP"] });
  proto("a group node is not a handoff screen", (proj) => edit(handoff(proj), (t) => t.replace("| Sitemap |", "| `web-area-orders` — group | `web/OrdersList.tsx` | `/` | not required |\n| Sitemap |")), { errors: ["HANDOFF-SCREEN-NOT-IN-SITEMAP"] });
  proto("screen node without a handoff row", (proj) => edit(handoff(proj), (t) => t.replace(/\| `mobile-order-detail`[^\n]*\n/, "")), { errors: ["SITEMAP-NODE-NOT-IN-HANDOFF"] });
  proto("several rows for one node (one per state)", (proj) => edit(handoff(proj), (t) => t.replace("| Sitemap |", "| `web-orders-list` — empty state | `web/OrdersList.tsx` | `/orders` | not required |\n| Sitemap |")), { warnings: flowWarning });
  proto("handoff row without a node id", (proj) => edit(handoff(proj), (t) => t.replace("| Sitemap |", "| Orders list again | `web/OrdersList.tsx` | `/orders` | not required |\n| Sitemap |")), { errors: ["HANDOFF-ROW-NO-NODE-ID"] });
  proto("handoff source differs from the sitemap", (proj) => edit(handoff(proj), (t) => t.replace("| `web/OrderDialog.tsx` |", "| `web/Other.tsx` |")), { errors: ["HANDOFF-SOURCE-MISMATCH"] });
  proto("Kit: line without a source reference", (proj) => edit(handoff(proj), (t) => t.replace(" — `source: app-worker/src/components/buttons/FloatingButton.tsx@c6c6d7f`", "")), { errors: ["KIT-SOURCE-FORMAT"] });
  proto("Reuse: line without a source reference", (proj) => edit(handoff(proj), (t) => t.replace("`source: web-app/src/components/OrdersTable.tsx@3f2a9c1`", "`source: web-app/src/components/OrdersTable.tsx`")), { errors: ["KIT-SOURCE-FORMAT"] });
  proto("Kit: may not cite web-app", (proj) => edit(handoff(proj), (t) => t.replace("source: app-worker/src/components/buttons/FloatingButton.tsx@c6c6d7f", "source: web-app/src/components/buttons/FloatingButton.tsx@c6c6d7f")), { errors: ["KIT-SOURCE-FORMAT"] });
  proto("original bullet form stays valid", (proj) => edit(handoff(proj), (t) => t.replace("## New Component Candidates", "- Component: `src/components/Table.tsx` — the list\n\n## New Component Candidates")), { warnings: flowWarning });
  // iteration log
  const log = (proj) => path.join(proj, "1d_prototypes/iteration-log.md");
  proto("iteration log missing", (proj) => fs.rmSync(log(proj)), { errors: ["ITERATION-LOG-MISSING-FILE", "OQ-REF-UNRESOLVED"] });
  proto("iteration log H1", (proj) => edit(log(proj), (t) => t.replace("# Mockup Iteration Log — PROJ-903 demo-full", "# Iterations")), { errors: ["ITERATION-LOG-H1"] });
  proto("iteration log without an entry", (proj) => fs.writeFileSync(log(proj), "# Mockup Iteration Log — PROJ-903 demo-full\n"), { errors: ["ITERATION-LOG-NO-ENTRY", "OQ-REF-UNRESOLVED"] });
  proto("iteration heading format", (proj) => edit(log(proj), (t) => t.replace("## Iteration 2 — 2026-11-06", "## Iteration 2 - 6 Nov")), { errors: ["ITERATION-LOG-HEADING", "OQ-REF-UNRESOLVED"] });
  proto("iteration numbering", (proj) => edit(log(proj), (t) => t.replace("## Iteration 2 —", "## Iteration 3 —")), { errors: ["ITERATION-LOG-NUMBERING", "OQ-REF-UNRESOLVED"] });
  proto("iteration field missing", (proj) => edit(log(proj), (t) => t.replace("- Driver: own decision\n", "")), { errors: ["ITERATION-LOG-MISSING-FIELD"] });
  proto("iteration field empty", (proj) => edit(log(proj), (t) => t.replace("- Change: First build: list, dialog (normal, error, success), device list and detail.", "- Change:")), { errors: ["ITERATION-LOG-MISSING-FIELD"] });
  proto("iteration Driver value", (proj) => edit(log(proj), (t) => t.replace("- Driver: own decision", "- Driver: whim")), { errors: ["ITERATION-LOG-BAD-VALUE"] });
  proto("iteration Affects concept value", (proj) => edit(log(proj), (t) => t.replace("- Affects concept: no (presentation-only)", "- Affects concept: maybe")), { errors: ["ITERATION-LOG-BAD-VALUE"] });
  proto("a field value may continue on the next lines", (proj) => edit(log(proj), (t) => t.replace("- Finding: Yes, the list stays visible behind the dialog at desktop width.", "- Finding:\n  1. Yes, the list stays visible.\n  2. At desktop width.")), { warnings: flowWarning });
  // Open Questions are checked by the proto gate as well, in the handoff too
  proto("Open Questions block in the handoff", (proj) => edit(handoff(proj), (t) => t + "\n## Open Questions\n- [ ] Q-903-05 · ask: ux · Which icon?\n"), { warnings: flowWarning });
  proto("duplicate question ID between concept and handoff", (proj) => edit(handoff(proj), (t) => t + "\n## Open Questions\n- [ ] Q-903-02 · ask: ux · Again?\n"), { errors: ["OQ-DUPLICATE-ID"] });
  proto("bad question in the seed", (proj) => edit(path.join(proj, "0_context/seed.md"), (t) => t + "- [ ] Q-903-09 · ask: wizard · Who?\n"), { errors: ["OQ-UNKNOWN-ROLE"] });
  proto("a question refers to a missing iteration anchor", (proj) => edit(path.join(proj, "0_context/seed.md"), (t) => t.replace("iteration-2--2026-11-06", "iteration-9--2026-11-06")), { errors: ["OQ-REF-UNRESOLVED"] });
  proto("a PRD may carry questions", (proj) => { fs.mkdirSync(path.join(proj, "2_PRDs")); fs.writeFileSync(path.join(proj, "2_PRDs/PROJ-903-PRD-1-orders.md"), "# PROJ-903-PRD-1: Orders\n\n## Open Questions\n- [ ] Q-903-07 · ask: qa · Which devices?\n"); }, { warnings: flowWarning });
  // drift against upstream.lock
  const upstream = path.join(work, "app-worker"); fs.mkdirSync(path.join(upstream, "src/components/buttons"), { recursive: true });
  const git = (...args) => spawnSync("git", ["-C", upstream, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...args], { encoding: "utf8" });
  git("init", "-q");
  const component = path.join(upstream, "src/components/buttons/FloatingButton.tsx");
  fs.writeFileSync(component, "v1\n"); git("add", "."); git("commit", "-q", "-m", "v1");
  const sha1 = git("rev-parse", "HEAD").stdout.trim();
  fs.writeFileSync(component, "v2\n"); git("commit", "-q", "-am", "v2");
  const sha2 = git("rev-parse", "HEAD").stdout.trim();
  const screen = (proj, f) => path.join(proj, "1d_prototypes", f);
  const pinKit = (proj, sha) => { for (const f of [handoff(proj), screen(proj, "mobile/OrderListScreen.tsx")]) edit(f, (t) => t.replace(/(FloatingButton\.tsx)@[0-9a-f]{7}/, `$1@${sha.slice(0, 7)}`)); };
  const lockAt = (proj, text) => fs.writeFileSync(path.join(path.dirname(proj), "upstream.lock"), text);
  // a web-app checkout for the web screen's source line (OrdersTable.tsx@3f2a9c1)
  const webUpstream = path.join(work, "web-app"); fs.mkdirSync(path.join(webUpstream, "src/components"), { recursive: true });
  const wgit = (...args) => spawnSync("git", ["-C", webUpstream, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...args], { encoding: "utf8" });
  wgit("init", "-q"); fs.writeFileSync(path.join(webUpstream, "src/components/OrdersTable.tsx"), "t\n"); wgit("add", "."); wgit("commit", "-q", "-m", "t");
  const webSha = wgit("rev-parse", "HEAD").stdout.trim();
  const pinWeb = (proj) => { for (const f of ["implementation-handoff.md", "web/OrdersList.tsx"]) edit(path.join(proj, "1d_prototypes", f), (t) => t.replace("@3f2a9c1", `@${webSha.slice(0, 7)}`)); };
  const lock = (wk, wp = webSha) => JSON.stringify({ "web-app": { sha: wp, path: webUpstream }, "app-worker": { sha: wk, path: upstream } });
  const D = { drift: true };
  const sourceOf = (proj, repoSha) => { pinWeb(proj); pinKit(proj, repoSha); };
  proto("drift: compared against the lock paths, nothing skipped", (proj) => { sourceOf(proj, sha2); lockAt(proj, lock(sha2)); }, { ...D, env: { APP_WORKER_DIR: "", WEB_APP_DIR: "" }, warnings: flowWarning, notes: [/compared 2 of 2/] });
  assert.deepEqual(proto("drift: meta counts what was compared", (proj) => { sourceOf(proj, sha2); lockAt(proj, lock(sha2)); }, { ...D, env: { APP_WORKER_DIR: "", WEB_APP_DIR: "" }, warnings: flowWarning }).meta.drift, { compared: 2, skipped: 0 });
  proto("drift: no upstream.lock is an error, not a note", (proj) => { sourceOf(proj, sha2); }, { ...D, errors: ["ANCHOR-UPSTREAM-UNPINNED"], warnings: flowWarning });
  proto("drift: --skip-drift is explicit and noted", null, { warnings: flowWarning, notes: [/skipped by --skip-drift/] });
  proto("drift: a changed template is a warning", (proj) => { sourceOf(proj, sha1); lockAt(proj, lock(sha2)); }, { ...D, warnings: ["DRIFT-KIT-COMPONENT", ...flowWarning] });
  proto("drift: a path-less lock entry falls back to the sibling checkout, like the hub", (proj) => { sourceOf(proj, sha1); lockAt(proj, `app-worker ${sha2}\nweb-app ${webSha}\n`); }, { ...D, warnings: ["DRIFT-KIT-COMPONENT", ...flowWarning] });
  proto("drift: a checkout that is not there is an error", (proj) => { sourceOf(proj, sha1); lockAt(proj, JSON.stringify({ "web-app": { sha: webSha, path: webUpstream }, "app-worker": { sha: sha2, path: path.join(work, "nowhere") } })); }, { ...D, errors: ["ANCHOR-UPSTREAM-MISSING"], warnings: flowWarning });
  proto("drift: web-app-library is a fourth upstream, cited and pinned like the others", (proj) => { sourceOf(proj, sha2); lockAt(proj, lock(sha2)); edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace(/^\/\/ source:/m, "// source: web-app-library/src/Modal.tsx@" + webSha.slice(0, 7) + "\n// source:")); }, { ...D, errors: ["ANCHOR-UPSTREAM-UNPINNED"], warnings: flowWarning });
  proto("drift: text lock with the variables set", (proj) => { sourceOf(proj, sha1); lockAt(proj, `app-worker ${sha2}\nweb-app ${webSha}\n`); }, { ...D, env: { APP_WORKER_DIR: upstream, WEB_APP_DIR: webUpstream }, warnings: ["DRIFT-KIT-COMPONENT", ...flowWarning] });
  proto("drift: component built at the pin: no drift", (proj) => { sourceOf(proj, sha2); lockAt(proj, lock(sha2)); }, { ...D, warnings: flowWarning });
  proto("drift: pin equals the component sha", (proj) => { sourceOf(proj, sha1); lockAt(proj, lock(sha1)); }, { ...D, warnings: flowWarning });
  proto("drift: lock without a pin for a cited repo is an error", (proj) => { sourceOf(proj, sha1); lockAt(proj, JSON.stringify({ "web-app": { sha: webSha, path: webUpstream } })); }, { ...D, errors: ["ANCHOR-UPSTREAM-UNPINNED"], warnings: flowWarning });
  proto("drift: unknown sha is an error", (proj) => { sourceOf(proj, sha2); lockAt(proj, lock(sha2)); for (const f of [handoff(proj), screen(proj, "mobile/OrderListScreen.tsx")]) edit(f, (t) => t.replace(/FloatingButton\.tsx@[0-9a-f]{7}/, "FloatingButton.tsx@deadbee")); }, { ...D, errors: ["ANCHOR-SHA-UNKNOWN"], warnings: flowWarning });
  // screen headers and reference images
  proto("header: web screen without source, covers, deviation", (proj) => edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace(/^(\/\/[^\n]*\n)+/, "")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: covers missing", (proj) => edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace(/^\/\/ covers:[^\n]*\n/m, "")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: deviation missing", (proj) => edit(screen(proj, "web/OrderDialog.tsx"), (t) => t.replace(/^\/\/ deviation:[^\n]*\n/m, "")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: neither source nor source: none (New candidate)", (proj) => edit(screen(proj, "web/OrderDialog.tsx"), (t) => t.replace(/^\/\/ source:[^\n]*\n/m, "")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: a block comment counts", (proj) => edit(screen(proj, "web/OrderDialog.tsx"), (t) => "/*\n * source: none (New candidate: OrderDialog)\n * covers: title field and save\n * deviation: none\n */\n" + t.replace(/^(\/\/[^\n]*\n)+/, "")), { warnings: flowWarning });
  proto("header: a mid-file comment does not count", (proj) => edit(screen(proj, "web/OrderDialog.tsx"), (t) => t.replace(/^(\/\/[^\n]*\n)+/, "") .replace("<dialog", "{/* source: none (New candidate: x) covers: y deviation: z */}<dialog")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: a mobile screen without header is an error as well", (proj) => edit(screen(proj, "mobile/OrderDetailScreen.tsx"), (t) => t.replace(/^(\/\/[^\n]*\n)+/, "")), { errors: ["ANCHOR-HEADER-MISSING"], warnings: flowWarning });
  proto("header: reference file that does not exist", (proj) => edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace("web-orders-list.png", "nope.png")), { errors: ["ANCHOR-REFERENCE-FILE-MISSING"], warnings: flowWarning });
  proto("references: no image of the existing state", (proj) => { fs.rmSync(path.join(proj, "0_context/references"), { recursive: true }); edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace(/^\/\/ reference:[^\n]*\n/m, "")); }, { errors: ["ANCHOR-REFERENCES-MISSING"], warnings: flowWarning });
  proto("references: a folder without images is missing", (proj) => { fs.rmSync(path.join(proj, "0_context/references/web-orders-list.png")); fs.writeFileSync(path.join(proj, "0_context/references/notes.md"), "x"); }, { errors: ["ANCHOR-REFERENCES-MISSING", "ANCHOR-REFERENCE-FILE-MISSING"], warnings: flowWarning });
  proto("references: all screens New candidate need none", (proj) => { fs.rmSync(path.join(proj, "0_context/references"), { recursive: true }); edit(screen(proj, "web/OrdersList.tsx"), (t) => t.replace(/^\/\/ source:[^\n]*\n\/\/ covers/m, "// source: none (New candidate: OrdersList)\n// covers").replace(/^\/\/ reference:[^\n]*\n/m, "")); edit(screen(proj, "mobile/OrderListScreen.tsx"), (t) => t.replace(/^\/\/ source:[^\n]*\n/m, "// source: none (New candidate: FloatingButton)\n")); }, { warnings: flowWarning });
  assert.equal(run(synced, ["check", "proto"]).status, 64);
  assert.equal(run(synced, ["check", "proto", path.join(work, "absent")]).status, 2);

  // 4. chain proto sitemap: deterministic, validates first, makes the stale fixture current
  const stale = fresh("invalid", "sitemap-html-stale");
  assert.equal(gate(synced, "proto", [stale]).json.ok, false);
  const generated = run(synced, ["proto", "sitemap", stale]); assert.equal(generated.status, 0, generated.stderr);
  const gHtml = path.join(stale, "1d_prototypes/sitemap.html");
  const first = fs.readFileSync(gHtml, "utf8");
  assert.equal(gate(synced, "proto", [stale]).json.ok, true, "the generated sitemap.html is current");
  assert.match(first, /<meta name="sitemap-source-sha256" content="[0-9a-f]{64}">/);
  assert.match(first, /<meta name="generator" content="chain proto sitemap 1">/);
  assert.match(first, /GENERATED from sitemap\.json/);
  assert.doesNotMatch(first, /<script|https?:\/\/|\b20\d\d-\d\d-\d\dT/);
  const again = run(synced, ["proto", "sitemap", stale]); assert.equal(again.status, 0); assert.match(again.stdout, /already current/);
  assert.equal(fs.readFileSync(gHtml, "utf8"), first, "same JSON, same bytes");
  const full = fresh("valid", "full-web-mobile");
  assert.equal(run(synced, ["proto", "sitemap", full]).status, 0);
  const fullHtml = fs.readFileSync(path.join(full, "1d_prototypes/sitemap.html"), "utf8");
  for (const needle of ['data-platform="web"', 'data-platform="mobile"', 'data-node-id="mobile-order-detail"', 'data-edge-from="web-order-dialog" data-edge-to="mobile-order-detail"', "cross-platform", "Create an order on the web, see it on the device"]) assert.ok(fullHtml.includes(needle), `sitemap.html lacks ${needle}`);
  sitemapOf(full, (j) => { j.nodes[1].title = "Orders <b>&</b>"; }, { regen: false });
  assert.equal(run(synced, ["proto", "sitemap", full]).status, 0);
  assert.match(fs.readFileSync(path.join(full, "1d_prototypes/sitemap.html"), "utf8"), /Orders &lt;b&gt;&amp;&lt;\/b&gt;/, "titles are escaped");
  const broken = fresh("valid", "full-web-mobile");
  sitemapOf(broken, (j) => { j.edges[0].to = "nowhere"; }, { regen: false });
  const refused = run(synced, ["proto", "sitemap", broken]); assert.equal(refused.status, 1); assert.match(refused.stderr, /unknown nodes/);
  sitemapOf(broken, (j) => { j.nodes[1].platform = "tablet"; }, { regen: false });
  assert.equal(run(synced, ["proto", "sitemap", broken]).status, 1);
  assert.equal(run(synced, ["proto", "sitemap"]).status, 64);
  assert.equal(run(synced, ["proto", "sitemap", path.join(work, "absent")]).status, 2);

  // 5. chain proto dev|build forward to the npm scripts of <projects>/app
  const projects = path.join(work, "projects"); fs.mkdirSync(path.join(projects, "app"), { recursive: true });
  fs.writeFileSync(path.join(projects, "app/probe.js"), 'console.log("PROBE", process.argv.slice(2).join(" "), require("path").basename(process.cwd()))\n');
  fs.writeFileSync(path.join(projects, "app/package.json"), JSON.stringify({ name: "host", version: "0.0.0", scripts: { dev: "node probe.js dev", build: "node probe.js build" } }));
  const env = { FACTORY_PROJECTS_DIR: projects };
  for (const chain of chains) {
    const dev = run(chain, ["proto", "dev", "--port", "1234"], env); assert.equal(dev.status, 0, dev.stderr); assert.match(dev.stdout, /PROBE dev --port 1234 app/);
    const build = run(chain, ["proto", "build"], env); assert.equal(build.status, 0, build.stderr); assert.match(build.stdout, /PROBE build app/);
  }
  fs.writeFileSync(path.join(projects, "app/package.json"), JSON.stringify({ name: "host", scripts: { dev: "node probe.js dev" } }));
  const noBuild = run(synced, ["proto", "build"], env); assert.equal(noBuild.status, 2); assert.match(noBuild.stderr, /no npm script 'build'/);
  const noApp = run(synced, ["proto", "dev"], { FACTORY_PROJECTS_DIR: path.join(work, "no-projects") }); assert.equal(noApp.status, 2); assert.match(noApp.stderr, /no host app at .*no-projects\/app/);
  assert.equal(run(synced, ["proto"], env).status, 64);

  // 6. real lab concepts, read only (opt-in: FACTORY_LAB_SPECS=<frontend-lab>/specs)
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

try {
  for (const provider of ["codex", "claude"]) {
    const skills = path.join(renderedRoot(), provider, "skills");
    const project = path.join(temp, provider); fs.mkdirSync(project);
    assert.equal(spawnSync("git", ["init", "-q", project]).status, 0);
    const installed = path.join(temp, `${provider}-installed`, "skills");
    fs.cpSync(skills, installed, { recursive: true });
    const sync = spawnSync(process.execPath, [path.join(installed, "beer_5_executing/scripts/sync-framework.mjs"), "--target", project], { encoding: "utf8" });
    assert.equal(sync.status, 0, sync.stderr);
    const directory = path.join(project, "2_PRDs"); fs.mkdirSync(directory);
    const file = path.join(directory, "PROJ-1-PRD-1-profile.md");
    const second = path.join(directory, "PROJ-1-PRD-2-other.md");
    const arch = path.join(project, "PROJ-1-architecture.md");
    const reset = () => { fs.writeFileSync(file, prd); fs.writeFileSync(second, prd.replaceAll("PRD-1", "PRD-2")); fs.writeFileSync(arch, architecture); };
    reset();
    for (const record of ["PROJ-1-PRD-1-profile-review-decisions.md", "PROJ-1-round-01-review-decisions.md", "review-changelog.md"]) fs.writeFileSync(path.join(directory, record), "not a PRD"); // 2c's records
    for (const chain of [path.join(skills, "beer_chain/scripts/chain"), path.join(installed, "beer_chain/scripts/chain"), path.join(project, "scripts/chain")]) {
      const run = (kind, args, status, pattern) => {
        const result = spawnSync("bash", [chain, "check", kind, ...args], { encoding: "utf8" });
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
        const result = spawnSync("bash", [chain, ...args], { cwd: project, encoding: "utf8" }); assert.equal(result.status, status, result.stderr);
      }
    }
    await prototypeHubTests({ provider, skills, chains: [path.join(skills, "beer_chain/scripts/chain"), path.join(installed, "beer_chain/scripts/chain"), path.join(project, "scripts/chain")], temp });
    // Pure modules expose only readers: no filesystem, process, child process or CLI side effects.
    for (const relative of ["beer_4_writing-plans/scripts/document-parser.mjs", "beer_3_architecture/scripts/architecture-parser.mjs"]) {
      const source = fs.readFileSync(path.join(skills, relative), "utf8");
      assert.doesNotMatch(source, /node:(?:fs|child_process)|process\.|console\./);
      const module = await import(pathToFileURL(path.join(skills, relative)));
      assert.ok(Object.values(module).some(value => typeof value === "function"));
      if (module.parseStories) {
        const id = 'PROJ-1-PRD-1-US-1', ac = `${id}-AC-1`;
        for (const payload of ['AC-1: Exact text.  \r', 'AC-1: First\r\n**Details:**\r\n## Heading\r\n```js\r\nvalue\r\n```\r\n---\r', 'AC-1: Trailing blank lines.\n\n']) {
          const text = `## ${id}: Example\n- [ ] ${ac}:\n~~~~external-ac\n${payload}\n~~~~\n\n### Task\nDone.\n`;
          assert.equal(module.parseStories(text)[0].acs[0].text, payload);
          assert.ok(module.slice(text, id).includes(payload));
        }
        const nextId = 'PROJ-1-PRD-1-US-2';
        for (const indent of [' ', '  ', '   ']) {
          const text = `## ${id}: Example\n- [ ] ${ac}:\n~~~~external-ac\nAC-1: Exact text.\n${indent}~~~~\n\n## ${nextId}: Next\n- [ ] ${nextId}-AC-1: Second criterion.\n`;
          const parsed = module.parseStories(text);
          assert.deepEqual(parsed.map(story => story.id), [id, nextId]);
          assert.equal(parsed[0].acs[0].text, 'AC-1: Exact text.');
          assert.ok(module.slice(text, nextId).includes('Second criterion.'));
        }
        // A source line capable of closing the fence requires a longer delimiter.
        const embeddedCloser = 'AC-1: First\n  ~~~~\nRemaining source.';
        const collision = `## ${id}: Example\n- [ ] ${ac}:\n~~~~external-ac\n${embeddedCloser}\n~~~~\n\n## ${nextId}: Next\n- [ ] ${nextId}-AC-1: Second criterion.\n`;
        assert.notEqual(module.parseStories(collision)[0].acs[0].text, embeddedCloser);
        const { checkExternalStories } = await import(pathToFileURL(path.join(skills, 'beer_2e_handoff-refinement/scripts/resolve-inputs.mjs')));
        const pinned = { acs: [{ id: ac, story: id, text: embeddedCloser, kind: 'product', source: 'source' }], questions: [], responses: [], engineeringStories: [], team: {}, dependencies: [], prototype: {}, repository: 'ui' };
        assert.throws(() => checkExternalStories(pinned, module.parseStories(collision)), /differs from pinned wording/);
        const safe = collision.replace('~~~~external-ac', '~~~~~external-ac').replace('\n~~~~\n\n##', '\n~~~~~\n\n##');
        assert.equal(module.parseStories(safe)[0].acs[0].text, embeddedCloser);
        assert.deepEqual(module.parseStories(safe).map(story => story.id), [id, nextId]);
        const ordinary = `## ${id}: Example\n- [ ] ${ac}: Ordinary inline text.\n\n~~~text\n- [ ] ${ac}:\n\`\`\`external-ac\nExample only\n\`\`\`\n~~~\n`;
        assert.equal(module.parseStories(ordinary)[0].acs.length, 1);
        assert.equal(module.parseStories(ordinary)[0].acs[0].externalLiteral, undefined);
        assert.throws(() => module.parseStories(`## ${id}: Example\n- [ ] ${ac}:\n~~~external-ac\nmissing close`), /unterminated external-ac/);
      }
    }
    console.log(`${provider}: document validation, exit codes, pure imports and all distribution layouts passed`);
  }
} finally { fs.rmSync(temp, { recursive: true, force: true }); }
