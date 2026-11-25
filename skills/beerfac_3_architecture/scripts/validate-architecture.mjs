#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { fenceMask, isPrdFile, tableRows } from "./document-parser.mjs";
import { parseArchitecture, validateArchitectureItems, releasePlan, RELEASE_PHASES, RELEASE_COLUMNS } from "./architecture-parser.mjs";

import { resolveInputs, inputDirectory } from "./resolve-inputs.mjs";

export function validateArchitecture(text, file, prds, engineeringStories = []) {
  const fail = (line, message) => { throw new Error(`${file}:${line}: ${message}`); };
  const lines = text.split(/\r?\n/), fenced = fenceMask(lines);
  const live = lines.map((line, i) => fenced[i] ? "" : line);
  const titles = live.flatMap((line, i) => /^# /.test(line) ? [{ text: line, line: i + 1 }] : []);
  const proj = path.basename(file).match(/^PROJ-(.+)-architecture\.md$/)?.[1];
  const declared = titles[0]?.text.match(/^# PROJ-(.+) Architecture(?:\s|$)/)?.[1];
  if (!proj || titles.length !== 1 || declared !== proj)
    fail(titles[0]?.line ?? 1, "filename and single architecture title must agree on PROJ ID");
  if ((!prds.length && !engineeringStories.length) || prds.some(id => !id.startsWith(`PROJ-${proj}-PRD-`)) || new Set(prds).size !== prds.length) fail(1, "PRD set must be nonempty, unique and belong to this PROJ");
  if (engineeringStories.some(id => !id.startsWith(`PROJ-${proj}-ENG-US-`)) || new Set(engineeringStories).size !== engineeringStories.length) fail(1, "engineering stories must be unique and belong to this PROJ");
  const sections = validateArchitectureItems(parseArchitecture(text), file);
  const required = ["Overview", "PRDs Covered", "Cross-Cutting Tech Decisions", ...(engineeringStories.length ? ["Engineering Stories Covered"] : [])];
  const optional = ["Repositories Touched", "Implementation on the Current System", "System Boundaries", "Data Model", "Key Flows", "Quality Attributes", "Release Plan", "UI Implementation Constraints", "Cross-PROJ Dependencies", "Dependencies"];
  for (const name of [...required, ...optional]) {
    const matches = sections.filter(s => s.heading === name);
    if (matches.length > 1 || (required.includes(name) && matches.length !== 1)) fail(matches[1]?.line ?? 1, `need exactly one ## ${name} section`);
    if (required.includes(name) && !matches[0].lines.join("\n").trim()) fail(matches[0].line, `## ${name} must be nonempty`);
  }
  const coverage = sections.find(s => s.heading === "PRDs Covered");
  const covered = [...coverage.lines.join("\n").matchAll(/PROJ-[A-Za-z0-9-]+-PRD-\d+(?![\w-])/g)].map(m => m[0]);
  if ([...coverage.lines.join("\n").matchAll(/PRD-\d+/g)].length !== covered.length || covered.length !== prds.length || new Set(covered).size !== covered.length || covered.some(id => !prds.includes(id))) fail(coverage.line, "PRDs Covered must list every input PRD exactly once, using full local PROJ-X-PRD-Y IDs");
  if (engineeringStories.length) {
    const coverage = sections.find(s => s.heading === "Engineering Stories Covered");
    const covered = [...coverage.lines.join("\n").matchAll(/PROJ-[A-Za-z0-9-]+-ENG-US-\d+(?![\w-])/g)].map(m => m[0]);
    if ([...coverage.lines.join("\n").matchAll(/ENG-US-\d+/g)].length !== covered.length || covered.length !== engineeringStories.length || new Set(covered).size !== covered.length || covered.some(id => !engineeringStories.includes(id))) fail(coverage.line, "Engineering Stories Covered must list every declared local technical story exactly once");
  }
  const ids = new Set();
  for (const section of sections) for (const item of section.items) {
    if (ids.has(item.id)) fail(item.line, `duplicate ${item.id}`);
    ids.add(item.id);
    if (!item.title) fail(item.line, `${item.id} needs a title`);
    if (item.affects === "all") continue;
    if (!/^(?:PRD-\d+|ENG-US-\d+)(?:\s*,\s*(?:PRD-\d+|ENG-US-\d+))*$/.test(item.affects)) fail(item.fields.affects, `${item.id} Affects must be PRD-Y or declared ENG-US-N IDs separated by commas, or all alone`);
    for (const id of item.affects.split(/\s*,\s*/)) if (![...prds, ...engineeringStories].includes(`PROJ-${proj}-${id}`)) fail(item.fields.affects, `${item.id} Affects references unknown ${id}`);
  }
  const release = releasePlan(sections);
  const steps = new Set(release ? validateReleasePlan(release, fail) : []);
  const quality = sections.find(s => s.heading === "Quality Attributes");
  if (quality) {
    const rows = validateQualityAttributes(quality, ids, steps, fail);
    const needs = rows.filter(r => ["Operational Excellence", "Data Migration"].includes(r.cells[0]) && r.cells[1] === "yes").map(r => r.cells[0]);
    if (needs.length && !release) fail(quality.line, `${needs.join(" and ")} ${needs.length > 1 ? "apply" : "applies"}, so the architecture needs a ## Release Plan section`);
  }
}

function validateReleasePlan(release, fail) {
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
export const LENSES = ["Security", "Scalability", "Performance", "Reliability", "Observability", "Operational Excellence", "Data Migration", "Cost"];

function validateQualityAttributes(section, ids, steps, fail) {
  const rows = tableRows(section);
  const seen = rows.map(r => r.cells[0]);
  for (const r of rows) {
    if (!LENSES.includes(r.cells[0])) fail(r.line, `Quality Attributes: unknown lens '${r.cells[0]}' (lenses: ${LENSES.join(", ")})`);
    if (seen.filter(l => l === r.cells[0]).length > 1) fail(r.line, `Quality Attributes: lens ${r.cells[0]} listed twice`);
    if (r.cells.length !== 4) fail(r.line, `Quality Attributes: ${r.cells[0]} row needs 4 cells: Lens | Applies | Risks | Answer`);
    const [lens, applies, , answer] = r.cells;
    if (applies === "no") { if (!/^n\/a:\s*\S/.test(answer)) fail(r.line, `Quality Attributes: ${lens} is 'no', so its Answer must read 'n/a: <reason>'`); continue; }
    if (applies !== "yes") fail(r.line, `Quality Attributes: ${lens} Applies must be yes or no`);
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
  try {
    text = fs.readFileSync(file, "utf8");
    const external = resolveInputs(inputDirectory(directory));
    if (external) { validateArchitecture(text, file, external.prds, external.engineeringStories.filter(s => s.repository === external.repository).map(s => s.id)); console.log("External architecture structure passed"); return 0; }
    entries = fs.readdirSync(directory).filter(isPrdFile).map(name => ({ name, text: fs.readFileSync(path.join(directory, name), "utf8") }));
  } catch (error) { console.error(`${file}:1: cannot read input: ${error.message}`); return 2; }
  try {
    const prds = entries.map(entry => {
      const id = entry.name.match(/^(PROJ-.+-PRD-\d+)-.+\.md$/)?.[1];
      const title = entry.text.split(/\r?\n/); const fenced = fenceMask(title);
      const declared = title.find((line, i) => !fenced[i] && /^# /.test(line))?.match(/^# (PROJ-.+?)[- ](PRD-\d+)(?=[:\s]|$)/);
      if (!id || `${declared?.[1]}-${declared?.[2]}` !== id) throw new Error(`${path.join(directory, entry.name)}:1: filename and PRD title must agree`);
      return id;
    });
    validateArchitecture(text, file, prds);
    console.log("Architecture structure passed"); return 0;
  } catch (error) { console.error(error.message); return 1; }
}
const isMain = () => { try { return fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) process.exitCode = main(process.argv.slice(2));
