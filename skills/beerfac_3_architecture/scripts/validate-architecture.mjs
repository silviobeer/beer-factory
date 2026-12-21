#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { fenceMask, isPrdFile, tableRows } from "./document-parser.mjs";
import { parseArchitecture, validateArchitectureItems, releasePlan, RELEASE_PHASES, RELEASE_COLUMNS } from "./architecture-parser.mjs";

export function validateArchitecture(text, file, prds) {
  const fail = (line, message) => { throw new Error(`${file}:${line}: ${message}`); };
  const lines = text.split(/\r?\n/), fenced = fenceMask(lines);
  const live = lines.map((line, i) => fenced[i] ? "" : line);
  const blocker = live.findIndex(line => /^- Blocking:/.test(line));
  if (blocker >= 0) fail(blocker + 1, "Resolve prerequisite before development: " + live[blocker]);
  const titles = live.flatMap((line, i) => /^# /.test(line) ? [{ text: line, line: i + 1 }] : []);
  const proj = path.basename(file).match(/^PROJ-(.+)-architecture\.md$/)?.[1];
  const declared = titles[0]?.text.match(/^# PROJ-(.+) Architecture(?:\s|$)/)?.[1];
  if (!proj || titles.length !== 1 || declared !== proj)
    fail(titles[0]?.line ?? 1, "filename and single architecture title must agree on PROJ ID");
  if (!prds.length || prds.some(id => !id.startsWith(`PROJ-${proj}-PRD-`)) || new Set(prds).size !== prds.length) fail(1, "PRD set must be nonempty, unique and belong to this PROJ");
  const sections = validateArchitectureItems(parseArchitecture(text), file);
  const required = ["Overview", "PRDs Covered", "Cross-Cutting Tech Decisions"];
  const optional = ["Prerequisites", "Repositories Touched", "Implementation on the Current System", "System Boundaries", "Data Model", "Key Flows", "Quality Attributes", "Release Plan", "UI Implementation Constraints", "Cross-PROJ Dependencies", "Dependencies"];
  for (const name of [...required, ...optional]) {
    const matches = sections.filter(s => s.heading === name);
    if (matches.length > 1 || (required.includes(name) && matches.length !== 1)) fail(matches[1]?.line ?? 1, `need exactly one ## ${name} section`);
    if (required.includes(name) && !matches[0].lines.join("\n").trim()) fail(matches[0].line, `## ${name} must be nonempty`);
  }
  const coverage = sections.find(s => s.heading === "PRDs Covered");
  const covered = [...coverage.lines.join("\n").matchAll(/PROJ-[A-Za-z0-9-]+-PRD-\d+(?![\w-])/g)].map(m => m[0]);
  if ([...coverage.lines.join("\n").matchAll(/PRD-\d+/g)].length !== covered.length || covered.length !== prds.length || new Set(covered).size !== covered.length || covered.some(id => !prds.includes(id))) fail(coverage.line, "PRDs Covered must list every input PRD exactly once, using full local PROJ-X-PRD-Y IDs");
  const ids = new Set();
  for (const section of sections) for (const item of section.items) {
    if (ids.has(item.id)) fail(item.line, `duplicate ${item.id}`);
    ids.add(item.id);
    if (!item.title) fail(item.line, `${item.id} needs a title`);
    if (item.affects === "all") continue;
    if (!/^PRD-\d+(?:\s*,\s*PRD-\d+)*$/.test(item.affects)) fail(item.fields.affects, `${item.id} Affects must be PRD-Y IDs separated by commas, or all alone`);
    for (const id of item.affects.split(/\s*,\s*/)) if (!prds.includes(`PROJ-${proj}-${id}`)) fail(item.fields.affects, `${item.id} Affects references unknown ${id}`);
  }
  const releaseSection = sections.find(s => s.heading === "Release Plan");
  const release = releasePlan(sections);
  const steps = new Set(release ? validateReleasePlan(release, releaseSection, fail) : []);
  const quality = sections.find(s => s.heading === "Quality Attributes");
  if (quality) {
    const rows = validateQualityAttributes(quality, ids, steps, fail);
    const needs = rows.filter(r => ["Operational Excellence", "Data Migration"].includes(r.cells[0]) && r.cells[1] === "yes").map(r => r.cells[0]);
    if (needs.length && !release) fail(quality.line, `${needs.join(" and ")} ${needs.length > 1 ? "apply" : "applies"}, so the architecture needs a ## Release Plan section`);
  }
}

function validateReleasePlan(release, section, fail) {
  const rows = section.lines.map((text, i) => ({ text: text.trim(), line: section.positions[i] })).filter(r => r.text.startsWith("|"));
  const sep = rows.findIndex(r => /^\|(\s*:?-{3,}:?\s*\|)+$/.test(r.text));
  const header = sep > 0 ? rows[sep - 1] : null;
  if (!header) fail(release.line, `## Release Plan needs a table header: ${RELEASE_COLUMNS.join(" | ")}`);
  const cols = header.text.replace(/^\|/, "").replace(/(?<!\\)\|$/, "").split(/(?<!\\)\|/).map(c => c.trim().replace(/\\\|/g, "|"));
  if (cols.length !== RELEASE_COLUMNS.length || cols.some((c, i) => c.toLowerCase() !== RELEASE_COLUMNS[i].toLowerCase()))
    fail(header.line, `Release Plan: table header must be ${RELEASE_COLUMNS.join(" | ")}`);
  if (!release.steps.length) fail(release.line, "## Release Plan needs at least one step row");
  const seen = new Set();
  for (const s of release.steps) {
    if (s.cells.length !== RELEASE_COLUMNS.length) fail(s.line, `Release Plan: each row needs ${RELEASE_COLUMNS.length} cells: ${RELEASE_COLUMNS.join(" | ")}`);
    if (!/^R\d+$/.test(s.step)) fail(s.line, `Release Plan: Step must read R<n>, got '${s.step}'`);
    if (seen.has(s.step)) fail(s.line, `Release Plan: duplicate ${s.step}`);
    seen.add(s.step);
    if (!RELEASE_PHASES.includes(s.phase)) fail(s.line, `Release Plan: ${s.step} Phase must be one of ${RELEASE_PHASES.join(", ")}`);
    for (const c of ["where", "action", "owner", "verify", "rollback"]) if (!s[c] || s[c] === "-") fail(s.line, `Release Plan: ${s.step} needs a ${c[0].toUpperCase() + c.slice(1)} (write 'irreversible: <reason>' for a step with no rollback)`);
  }
  return [...seen];
}

// A Release Plan step named in an Answer: a bare R<n> token, never part of a path or file
// name (`existing: lib/R2.ts` names no step).
const STEP_REF = /(?<![\w/.\\-])R\d+(?![\w/-]|\.\w)/g;

// The eight lenses of the skill's Quality Lenses step, in their order.
const LENSES = ["Security", "Scalability", "Performance", "Reliability", "Observability", "Operational Excellence", "Data Migration", "Cost"];

function validateQualityAttributes(section, ids, steps, fail) {
  const rows = tableRows(section);
  const seen = rows.map(r => r.cells[0]);
  for (const r of rows) {
    if (!LENSES.includes(r.cells[0])) fail(r.line, `Quality Attributes: unknown lens '${r.cells[0]}' (lenses: ${LENSES.join(", ")})`);
    if (seen.filter(l => l === r.cells[0]).length > 1) fail(r.line, `Quality Attributes: lens ${r.cells[0]} listed twice`);
    if (r.cells.length !== 4) fail(r.line, `Quality Attributes: ${r.cells[0]} row needs 4 cells: Lens | Applies | Risks | Answer`);
    const [lens, applies, risks, answer] = r.cells;
    if (applies === "no") { if (!/^n\/a:\s*\S/.test(answer)) fail(r.line, `Quality Attributes: ${lens} is 'no', so its Answer must read 'n/a: <reason>'`); continue; }
    if (applies !== "yes") fail(r.line, `Quality Attributes: ${lens} Applies must be yes or no`);
    if (!risks || risks === "-") fail(r.line, `Quality Attributes: ${lens} is 'yes', so its Risks column must be nonempty`);
    if (!/(Decision|Flow) \d+|existing:\s*\S|question:\s*\S/.test(answer) && !answer.match(STEP_REF)) fail(r.line, `Quality Attributes: ${lens} is 'yes', so its Answer needs a Decision N, Flow N, Release Plan R<n>, 'existing: <path>' or 'question: <text>'`);
    for (const [ref] of answer.matchAll(/(?:Decision|Flow) \d+/g)) if (!ids.has(ref)) fail(r.line, `Quality Attributes: ${lens} names ${ref}, which the architecture does not define`);
    for (const [ref] of answer.matchAll(STEP_REF)) if (!steps.has(ref)) fail(r.line, `Quality Attributes: ${lens} names ${ref}, which the Release Plan does not define`);
  }
  const missing = LENSES.filter(l => !seen.includes(l));
  if (missing.length) fail(section.line, `Quality Attributes must list every lens; missing: ${missing.join(", ")}`);
  if (seen.join() !== LENSES.join()) fail(section.line, `Quality Attributes must list the lenses in this order: ${LENSES.join(", ")}`);
  return rows;
}

function main(args) {
  if (args.length !== 2) { console.error("usage: validate-architecture.mjs <architecture-file> <prd-directory>"); return 64; }
  const [file, directory] = args; let text, entries;
  checked.target = file;
  try { text = fs.readFileSync(file, "utf8"); }
  catch (error) { console.error(`${file}:1: cannot read input: ${error.message}`); return 2; }
  try {
    entries = fs.readdirSync(directory).filter(isPrdFile).map(name => ({ name, text: fs.readFileSync(path.join(directory, name), "utf8") }));
  } catch (error) { console.error(`${directory}:1: cannot read input: ${error.message}`); return 2; }
  try {
    const prds = entries.map(entry => {
      const id = entry.name.match(/^(PROJ-.+-PRD-\d+)-.+\.md$/)?.[1];
      const lines = entry.text.split(/\r?\n/), fenced = fenceMask(lines);
      const titles = lines.filter((line, i) => !fenced[i] && /^# /.test(line));
      const declared = titles[0]?.match(/^# (PROJ-.+?)[- ](PRD-\d+)(?=[:\s]|$)/);
      if (!id || titles.length !== 1 || `${declared?.[1]}-${declared?.[2]}` !== id) throw new Error(`${path.join(directory, entry.name)}:1: filename and single PRD title must agree`);
      return id;
    });
    validateArchitecture(text, file, prds);
    console.log("Architecture structure passed"); return 0;
  } catch (error) { console.error(error.message); return 1; }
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
if (isMain()) { await logCheckOnExit("architecture", "3"); process.exitCode = main(process.argv.slice(2)); }
