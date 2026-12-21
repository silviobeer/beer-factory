#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { fenceMask, isPrdFile, parseStories, PRD_FORMAT } from "./document-parser.mjs";


export function validatePrd(text, file, strict = false) {
  const fail = (line, message) => { throw new Error(`${file}:${line}: ${message}`); };
  const lines = text.split(/\r?\n/), fenced = fenceMask(lines);
  const live = lines.map((line, i) => fenced[i] ? "" : line);
  const titles = live.flatMap((line, i) => /^# /.test(line) ? [{ line: i + 1, text: line }] : []);
  const name = path.basename(file).match(/^PROJ-(.+)-PRD-(\d+)-[^/]+\.md$/);
  const title = titles[0]?.text.match(/^# PROJ-(.+?)[- ]PRD-(\d+)(?=[:\s]|$)/);
  if (!name || titles.length !== 1 || !title || name[1] !== title[1] || name[2] !== title[2])
    fail(titles[0]?.line ?? 1, "filename and single document title must agree on PROJ/PRD ID");
  const sections = [];
  live.forEach((line, i) => {
    const heading = line.match(/^## (.+?)\s*$/);
    if (heading && !PRD_FORMAT.story.test(line)) sections.push({ name: heading[1], line: i + 1, end: live.length });
  });
  sections.forEach((section, i) => { section.end = (sections[i + 1]?.line ?? live.length + 1) - 1; });
  const required = ["Status", "User Stories", "Edge Cases", "Dependencies", "Technical Requirements"];
  for (const name of [...required, "UI Implementation Notes"]) {
    const matches = sections.filter(s => name === "Status" ? /^Status(?::|$)/.test(s.name) : s.name === name);
    if (matches.length > 1 || (required.includes(name) && matches.length !== 1)) fail(matches[1]?.line ?? 1, `need exactly one ## ${name} section`);
    if (!matches.length) continue;
    const section = matches[0];
    const content = name === "Status" ? section.name.slice("Status".length).replace(/^:/, "").trim() : live.slice(section.line, section.end).join("\n").trim();
    if (!content) fail(section.line, `## ${name} must be nonempty`);
  }
  const stories = parseStories(text, PRD_FORMAT), ids = new Set(), acIds = new Set();
  if (!stories.length) fail(1, "at least one user story is required");
  const storySection = sections.find(s => s.name === "User Stories");
  for (const story of stories) {
    if (story.line <= storySection.line || story.line > storySection.end) fail(story.line, `${story.id} must be under ## User Stories`);
    if (ids.has(story.id)) fail(story.line, `duplicate story ID ${story.id}`);
    ids.add(story.id);
    if (!story.heading.slice(story.id.length).replace(/^\s*[:—–-]?\s*/, "").trim()) fail(story.line, `${story.id} needs a title`);
    const end = live.findIndex((line, i) => i >= story.line && /^(#+)\s/.test(line) && line.match(/^(#+)/)[1].length <= story.level);
    const body = live.slice(story.line, end < 0 ? live.length : end);
    for (const field of ["Given", "When", "Then"]) {
      const pattern = new RegExp(`^\\*\\*${field}(?::\\*\\*\\s*|\\*\\*:\\s*|\\*\\*(?:\\s+|$))(.*)$`);
      const values = body.map(line => line.match(pattern)?.[1]?.trim()).filter(v => v !== undefined);
      if (!values.length || values.some(v => !v)) fail(story.line, `${story.id} needs a nonempty **${field}** field`);
    }
    if (!story.acs.length) fail(story.line, `${story.id} needs its own acceptance criteria`);
    if (strict) {
      for (const kind of ["Positive", "Negative"]) {
        if (!story.acs.some(ac => ac.text.startsWith(kind + " — ") && ac.text.slice(kind.length + 3).trim()))
          fail(story.line, story.id + " needs a " + kind + " — criterion");
      }
    }
    for (const ac of story.acs) {
      if (acIds.has(ac.id)) fail(ac.line, `duplicate AC ID ${ac.id}`);
      acIds.add(ac.id);
      if (!ac.text.trim()) fail(ac.line, `${ac.id} must be nonempty`);
    }
  }
  // parseStories intentionally ignores orphan ACs; check every live AC line as well.
  const owned = new Set(stories.flatMap(story => story.acs.map(ac => ac.line)));
  live.forEach((line, i) => {
    if (PRD_FORMAT.ac.test(line) && !owned.has(i + 1)) fail(i + 1, "acceptance criterion outside a story");
  });
  return { proj: name[1], id: `PROJ-${name[1]}-PRD-${name[2]}` };
}

function main(args) {
  let directory = null, strict = false;
  for (const arg of args) {
    if (arg === "--strict") strict = true;
    else if (arg.startsWith("--") || directory) { console.error("usage: validate-prds.mjs <prd-directory> [--strict]"); return 64; }
    else directory = arg;
  }
  if (!directory) { console.error("usage: validate-prds.mjs <prd-directory> [--strict]"); return 64; }
  checked.target = directory;
  let entries;
  try { entries = fs.readdirSync(directory).filter(isPrdFile).sort().map(name => ({ file: path.join(directory, name), text: fs.readFileSync(path.join(directory, name), "utf8") })); }
  catch (error) { console.error(`${directory}:1: cannot read input: ${error.message}`); return 2; }
  try {
    if (!entries.length) throw new Error(`${directory}:1: at least one PRD is required`);
    const ids = new Set(); let proj;
    for (const { file, text } of entries) {
      const prd = validatePrd(text, file, strict);
      if (ids.has(prd.id)) throw new Error(`${file}:1: duplicate PRD ID ${prd.id}`);
      if (proj !== undefined && proj !== prd.proj) throw new Error(`${file}:1: mixed PROJ set`);
      ids.add(prd.id); proj = prd.proj;
    }
    console.log(`PRD structure passed: ${ids.size} PRD(s)`); return 0;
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
if (isMain()) { await logCheckOnExit("prds", "2"); process.exitCode = main(process.argv.slice(2)); }
