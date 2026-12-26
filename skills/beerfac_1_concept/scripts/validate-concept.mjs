#!/usr/bin/env node
// factory check concept <concept-file> [--profile default|proj] [--strict-template] [--json]
//
// Checks the concept template of beerfac_1_concept/SKILL.md ("Concept Document"): required headings, their order,
// non-empty sections, the compact-track shape and the direction heading. Profile `proj` (a concept inside its
// PROJ folder) adds the `## Open Questions` block (and its rules across the whole PROJ folder). Exit 0: no error (warnings
// allowed), 1: at least one error, 2: unreadable input, 64: usage.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { fenceMask, parseHeadings } from "./document-parser.mjs";
import { checkOpenQuestions } from "./proj-questions.mjs";

// [title (alternatives separated by |), tier]. Tier core: error when missing; v2 (headings added to the
// template later): warning, an error with --strict-template.
export const CONCEPT_H2 = [
  ["Status", "core"], ["Feature Seed", "core"], ["Decomposition Context", "core"], ["Project Context", "core"],
  ["Problem And Goal", "core"], ["Root Cause", "v2"], ["Primary Users And Scenarios", "core"],
  ["Current Workflow Or Pain", "core"], ["Success Criteria", "core"], ["Scope", "core"],
  ["Selected Direction|Candidate Directions", "core"], ["Experience Per UI", "v2"],
  ["Key Behaviors And Flows", "core"], ["Data, Permissions, And Constraints", "core"],
  ["Key Terms And Disputed Scenarios", "core"], ["Error Handling And Edge Cases", "core"],
  ["High-Level Implementation Success", "core"], ["Handoff Readiness", "core"], ["Direction Log", "core"],
  ["Assumptions Confirmed", "core"], ["Risks And Trade-Offs", "core"], ["Rabbit Holes", "v2"],
  ["Testing Focus", "core"], ["Next Step", "core"],
];
export const SCOPE_H3 = ["In Scope", "Out Of Scope", "Later"];
const LINE_CAP = 150;

const sectionLines = (lines, heading) => lines.slice(heading.line, heading.end);
// a section has content when a line remains that is neither blank, an HTML comment nor a heading
const hasContent = (chunk) => chunk.join("\n").replace(/<!--[\s\S]*?-->/g, "").split("\n").some((l) => l.trim() && !/^#{1,6} /.test(l.trim()));
// first paragraph: consecutive non-blank lines that are not headings or comments
function firstParagraph(chunk) {
  const out = [];
  let comment = false;
  for (const raw of chunk) {
    const line = raw.trim();
    if (comment) { if (line.includes("-->")) comment = false; continue; }
    if (line.startsWith("<!--")) { if (!line.includes("-->")) comment = true; continue; }
    if (!line) { if (out.length) break; continue; }
    if (/^#{1,6} /.test(line)) { if (out.length) break; continue; }
    out.push(line);
  }
  return out.join(" ");
}

// text -> { findings: [{ code, severity: "error"|"warning", message, line }], meta }
// opts: proj (expected PROJ number or null), projDir (for the direction log lookup of the concept's own
// folder and the layout decision), profile, strict.
export function checkConcept(text, { proj = null, conceptDir = null, projDir = null, profile = "default", strict = false } = {}) {
  const findings = [];
  const add = (code, severity, message, line = 1) => findings.push({ code, severity, message, line });
  const lines = text.split("\n").map((l) => l.replace(/\r$/, ""));
  const fenced = fenceMask(lines);
  const live = lines.map((line, i) => fenced[i] ? "" : line);
  const hs = parseHeadings(text);
  const h1 = hs.filter((h) => h.level === 1);
  const h1m = h1[0]?.title.match(/^PROJ-(\d+) Concept - (.+)$/);
  if (h1.length !== 1 || !h1m) add("CONCEPT-H1", "error", "need exactly one H1 `# PROJ-<X> Concept - <theme>`", h1[1]?.line ?? h1[0]?.line ?? 1);
  else if (proj != null && Number(h1m[1]) !== proj) add("CONCEPT-H1", "error", `H1 names PROJ-${h1m[1]}, the folder is PROJ-${proj}`, h1[0].line);

  const h2 = hs.filter((h) => h.level === 2);
  let lastPos = -1;
  for (const [title, tier] of CONCEPT_H2) {
    const alts = title.split("|");
    const found = h2.filter((h) => alts.includes(h.title));
    if (!found.length) {
      add("CONCEPT-MISSING-HEADING", tier === "core" || strict ? "error" : "warning", `missing heading \`## ${alts.join("` or `## ")}\`${tier === "v2" ? " (newer template heading; an error with --strict-template)" : ""}`);
      continue;
    }
    for (const alt of alts) {
      const same = found.filter((h) => h.title === alt);
      if (same.length > 1) add("CONCEPT-DUPLICATE-HEADING", "error", `heading \`## ${alt}\` appears ${same.length} times`, same[1].line);
    }
    const pos = found[0].line;
    if (pos < lastPos) add("CONCEPT-HEADING-ORDER", "error", `\`## ${found[0].title}\` is out of template order`, pos);
    lastPos = Math.max(lastPos, pos);
    if (!hasContent(sectionLines(lines, found[0]))) add("CONCEPT-EMPTY-SECTION", "error", `section \`## ${found[0].title}\` is empty`, pos);
  }
  const selected = h2.find((h) => h.title === "Selected Direction");
  const candidates = h2.find((h) => h.title === "Candidate Directions");
  if (selected && candidates) add("CONCEPT-DIRECTION-CONFLICT", "error", "both `Selected Direction` and `Candidate Directions` are present (use exactly one)", candidates.line);
  if (candidates && !selected && projDir) {
    const layout = path.join(projDir, "1b_visual-companion", "layout-decision.md");
    if (fs.existsSync(layout)) {
      const lh = parseHeadings(fs.readFileSync(layout, "utf8")).filter((h) => h.level === 2).map((h) => h.title);
      if (lh.includes("Selected Direction") && !lh.includes("Carried Forward")) add("CONCEPT-SYNC-PENDING", "warning", "layout-decision.md already has `## Selected Direction`, the concept still says `Candidate Directions`: run beerfac_concept-sync", candidates.line);
    }
  }

  const scope = h2.find((h) => h.title === "Scope");
  if (scope) {
    for (const t of SCOPE_H3) {
      const h = hs.find((x) => x.level === 3 && x.title === t && x.line > scope.line && x.line <= scope.end);
      if (!h) add("CONCEPT-MISSING-HEADING", "error", `missing heading \`### ${t}\` under Scope`, scope.line);
      else if (!hasContent(sectionLines(lines, h))) add("CONCEPT-EMPTY-SECTION", "error", `section \`### ${t}\` is empty`, h.line);
    }
  }

  // Problem And Goal opens with the job to be done and the problem (newer template rule: warning, an error
  // with --strict-template).
  const problemH = h2.find((h) => h.title === "Problem And Goal");
  const problemLines = problemH ? sectionLines(lines, problemH) : [];
  const jobs = problemLines.filter((l) => /^- \*\*Job to be done:\*\*/.test(l));
  const problemBullet = problemLines.find((l) => /^- \*\*Problem:\*\*/.test(l));
  if (problemH) {
    const shape = (message) => add("CONCEPT-PROBLEM-SHAPE", strict ? "error" : "warning", message, problemH.line);
    if (jobs.length !== 1) shape(`need exactly one \`- **Job to be done:** When <situation>, <who> wants <goal>, so that <benefit>.\` (found ${jobs.length})`);
    else if (!/^- \*\*Job to be done:\*\* When .+ wants .+ so that \S/.test(jobs[0])) shape("the job to be done must read `When <situation>, <who> wants <goal>, so that <benefit>.`");
    if (!problemBullet || !/^- \*\*Problem:\*\* \S/.test(problemBullet)) shape("need one `- **Problem:** <what stops them today>`");
  }

  const status = h2.find((h) => h.title === "Status");
  let statusText = null;
  if (status) {
    statusText = sectionLines(live, status).join("\n").replace(/<!--[\s\S]*?-->/g, "").split("\n").find((l) => l.trim())?.trim() ?? null;
    if (statusText && !/^(Approved concept|Draft)\b/.test(statusText)) add("CONCEPT-STATUS", "warning", "Status should start with `Approved concept` or `Draft`", status.line);
  }

  const log = h2.find((h) => h.title === "Direction Log");
  if (log && proj != null && conceptDir && sectionLines(lines, log).join("\n").includes(`PROJ-${proj}-direction-log.md`) && !fs.existsSync(path.join(conceptDir, `PROJ-${proj}-direction-log.md`))) {
    add("CONCEPT-DIRECTION-LOG-MISSING", "warning", `the Direction Log names PROJ-${proj}-direction-log.md, which does not exist next to the concept`, log.line);
  }

  const handoff = h2.find((h) => h.title === "Handoff Readiness");
  const handoffLines = handoff ? sectionLines(live, handoff) : [];
  const compactTrack = handoffLines.some((l) => /^- Authored via: concept compact track\s*$/.test(l));
  const techIdx = live.findIndex((l) => l.trim() === "Technical work: yes");
  if (techIdx >= 0) {
    const next = h2.find((h) => h.title === "Next Step");
    const scopeTrimmed = scope ? sectionLines(live, scope).map((l) => l.trim()) : [];
    const markers = live.map((l) => l.trim()).filter((l) => l.startsWith("Behavior preserved:"));
    if (markers.length !== 1 || markers[0] !== "Behavior preserved: yes" ||
        !scope || !["Technical work: yes", "Behavior preserved: yes"].every((l) => scopeTrimmed.includes(l)))
      add("CONCEPT-TECH-SCOPE", "error", "Confirm preserved behavior in Scope or return product changes to discovery", scope && scopeTrimmed.includes("Technical work: yes") ? scope.line : techIdx + 1);
    else if (strict && (compactTrack || !handoffLines.some((l) => l.trim() === "- Delivery track: full pipeline (in-repo build)") ||
        !next || !sectionLines(live, next).some((line) => /\bbeerfac_architecture\b/.test(line))))
      add("CONCEPT-TECH-ROUTE", "error", "Technical work requires the full pipeline and handoff to beerfac_architecture", next?.line ?? handoff?.line ?? techIdx + 1);
  }
  if (compactTrack) {
    const declIdx = live.findIndex((l) => l.trim().startsWith("Compact scope:"));
    const declarations = live.map((l) => l.trim()).filter((l) => l.startsWith("Compact scope:"));
    if ((strict || declarations.length) && (declarations.length !== 1 || !/^Compact scope: [1-3] stories, 1 PRD, existing modules, exclusions checked$/.test(declarations[0])))
      add("CONCEPT-COMPACT-SCOPE", "error", "Confirm 1–3 stories in existing modules, one PRD and all exclusions or switch to full discovery", declIdx >= 0 ? declIdx + 1 : scope?.line ?? handoff.line);
    const bullets = handoffLines.filter((l) => /^- /.test(l)).map((l) => l.trimEnd());
    const ok = bullets.length === 2 && bullets[0] === "- Delivery track: full pipeline (in-repo build)" && bullets[1] === "- Authored via: concept compact track";
    if (!ok) add("CONCEPT-COMPACT-SHAPE", "error", "compact track: Handoff Readiness must be exactly the two bullets `- Delivery track: full pipeline (in-repo build)` and `- Authored via: concept compact track`", handoff.line);
    const next = h2.find((h) => h.title === "Next Step");
    if (next && !/4-dev/.test(sectionLines(live, next).join("\n"))) add("CONCEPT-COMPACT-SHAPE", "error", "compact track: Next Step must name `beerfac_4-dev`", next.line);
  }

  const counted = lines.filter((_, i) => !fenced[i]).length;
  if (counted > LINE_CAP) add("CONCEPT-LINE-CAP", "warning", `${counted} lines outside fenced blocks (cap ${LINE_CAP})`);

  // What the manifest takes from the concept (profile independent).
  const deliveryLine = handoffLines.map((l) => l.match(/^- Delivery track:\s*(.*\S)\s*$/)).find(Boolean);
  const seed = h2.find((h) => h.title === "Feature Seed");
  const bulletText = (l) => l?.replace(/^- \*\*[^*]+:\*\*\s*/, "").trim() || null;
  const summary = bulletText(problemBullet) || (problemH && firstParagraph(problemLines)) || (seed && firstParagraph(sectionLines(lines, seed))) || null;
  const meta = {
    title: h1[0]?.title ?? null,
    displayTitle: h1m ? h1m[2].trim() : null,
    proj: h1m ? Number(h1m[1]) : proj,
    status: statusText == null ? null : /^Approved concept\b/.test(statusText) ? "approved" : /^Draft\b/.test(statusText) ? "draft" : "unknown",
    statusText,
    summary,
    job: bulletText(jobs[0]),
    deliveryTrack: deliveryLine ? deliveryLine[1] : null,
    compactTrack,
    direction: selected ? "selected" : candidates ? "candidates" : null,
  };
  return { findings, meta };
}

// The PROJ folder of a concept file: <PROJ-X-theme>/1_concept/PROJ-<X>-concept.md, else null.
export function conceptLayout(file) {
  const abs = path.resolve(file);
  const conceptDir = path.dirname(abs);
  const projDir = path.dirname(conceptDir);
  const fileProj = path.basename(abs).match(/^PROJ-([1-9]\d*)-concept\.md$/);
  const folder = path.basename(projDir).match(/^PROJ-([1-9]\d*)-[a-z0-9]+(?:-[a-z0-9]+)*$/);
  const standard = path.basename(conceptDir) === "1_concept" && fileProj && folder && fileProj[1] === folder[1];
  return { conceptDir, projDir: standard ? projDir : null, proj: folder && path.basename(conceptDir) === "1_concept" ? Number(folder[1]) : fileProj ? Number(fileProj[1]) : null, standard: Boolean(standard) };
}

function usage() {
  console.error("usage: validate-concept.mjs <concept-file> [--profile default|proj] [--strict-template] [--json]");
  return 64;
}

function main(args) {
  let file = null, profile = "default", strict = false, json = false;
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === "--strict-template") strict = true;
    else if (arg === "--json") json = true;
    else if (arg === "--profile" || arg.startsWith("--profile=")) {
      profile = arg === "--profile" ? args[++i] : arg.slice("--profile=".length);
      if (!["default", "proj"].includes(profile)) { console.error(`unknown profile '${profile ?? ""}' (default or proj)`); return 64; }
    } else if (arg.startsWith("--") || file) return usage();
    else file = arg;
  }
  if (!file) return usage();
  let text;
  try { text = fs.readFileSync(file, "utf8"); } catch (error) {
    if (json) console.log(JSON.stringify({ ok: false, errors: [{ code: "INPUT-UNREADABLE", message: `cannot read input: ${error.message}`, line: 1 }], warnings: [], meta: null }, null, 2));
    else console.error(`${file}:1: cannot read input: ${error.message}`);
    return 2;
  }
  checked.target = file;
  const layout = conceptLayout(file);
  if (profile === "proj" && !layout.standard) {
    console.error(`${file}:1: profile proj needs the concept at <PROJ-<X>-<theme>>/1_concept/PROJ-<X>-concept.md (it also reads the other documents of the PROJ)`);
    return 64;
  }
  const { findings, meta } = checkConcept(text, { proj: layout.proj, conceptDir: layout.conceptDir, projDir: layout.projDir, profile, strict });
  if (profile === "proj") {
    const rel = `1_concept/${path.basename(file)}`;
    const texts = new Map([[rel, text.replace(/\r\n/g, "\n")]]);
    for (const f of checkOpenQuestions(layout.projDir, layout.proj, { requireConceptBlock: true, texts })) {
      findings.push({ code: f.code, severity: f.severity, message: f.file === rel ? f.message : `${f.file}: ${f.message}`, line: f.line, file: f.file === rel ? null : path.join(layout.projDir, f.file) });
    }
  }
  const errors = findings.filter((f) => f.severity === "error");
  const warnings = findings.filter((f) => f.severity !== "error");
  checked.errors = errors.length; checked.warnings = warnings.length;
  if (json) {
    const strip = ({ code, message, line }) => ({ code, message, line });
    console.log(JSON.stringify({ ok: errors.length === 0, errors: errors.map(strip), warnings: warnings.map(strip), meta }, null, 2));
  } else {
    for (const f of findings) console.error(`${f.file ?? file}:${f.line}: ${f.severity} ${f.code}: ${f.message}`);
    if (!errors.length) console.log(`Concept structure passed: ${path.basename(file)} (profile ${profile}${strict ? ", strict template" : ""}, ${warnings.length} warning(s))`);
  }
  return errors.length ? 1 : 0;
}

// check.completed telemetry, best-effort: when the checked path lies inside <projects>/PROJ-<X>-<theme>/ and log.mjs
// is reachable (./log.mjs in a synced repo, beerfac_4-dev's copy in the skill tree), one event on exit.
// Anything missing (no log.mjs, no PROJ folder, a path outside the projects folder, a usage error) is a silent no-op;
// output and exit code never change (FACTORY_LOG_STRICT=1 only: an event that could not be written fails the check).
const checked = { target: null, errors: 0, warnings: 0 };
async function logCheckOnExit(check, step) {
  const started = Date.now(), here = path.dirname(fileURLToPath(import.meta.url));
  let log, root;
  try {
    const dir = [here, path.join(here, "../../beerfac_4-dev/scripts")].find((d) => fs.existsSync(path.join(d, "log.mjs")));
    [log, root] = await Promise.all(["log.mjs", "projects-root.mjs"].map((name) => import(pathToFileURL(path.join(dir, name)).href)));
  } catch { return; }
  process.on("exit", (code) => {
    let proj;
    try {
      if (code === 64 || !checked.target) return;
      const rel = path.relative(fs.realpathSync(root.projectsRoot()), fs.realpathSync(checked.target));
      proj = !rel.startsWith("..") && !path.isAbsolute(rel) && rel.split(path.sep)[0].match(/^PROJ-(\d+)-([A-Za-z0-9][A-Za-z0-9._-]*)$/);
    } catch { return; }
    if (!proj) return;
    const ok = code === 0, duration_ms = Date.now() - started;
    const errors = ok ? checked.errors : Math.max(checked.errors, 1);
    try {
      log.emitEvent({ proj: proj[1], theme: proj[2], type: "check.completed", step, status: ok ? "ok" : "failed", duration_ms,
        data: { check, ok, exit_code: code, errors, warnings: checked.warnings, duration_ms, step } });
    } catch (error) { console.error(`${check}: check.completed not recorded: ${error.message}`); process.exitCode = code || 1; }
  });
}

const isMain = () => { try { return fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) { await logCheckOnExit("concept", "1"); process.exitCode = main(process.argv.slice(2)); }
