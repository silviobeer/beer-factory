#!/usr/bin/env node
// Compile one bounded file per worker, preserving the story section verbatim.
// Render every wave in memory before writing; check performs no writes.
// After a compile, the initial load per role and worker (same ~4 chars/token estimate as the budget) goes to
// <projects>/PROJ-<X>-<theme>/5_progress/context-load.json (snapshot, one entry per wave) and, one `context.compiled`
// event per wave, to logs/events.jsonl via ./log.mjs. Both are telemetry: a failure only warns (FACTORY_LOG_STRICT=1:
// exit 1 after the context files are written), and neither is read back by any gate.
import { readFileSync, writeFileSync, existsSync, readdirSync, renameSync, mkdirSync, rmSync, realpathSync } from "node:fs";
import { join, dirname } from "node:path";
import { createHash, randomBytes } from "node:crypto";
import { projDir } from "./projects-root.mjs";
import { fileURLToPath } from "node:url";

import { slice, resolveStories, fenceMask } from "./document-parser.mjs";
import { parseArchitecture, validateArchitectureItems, ITEM_SECTIONS } from "./architecture-parser.mjs";
const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
function context(argv) {

function usage(candidates) {
  if (candidates) console.error(candidates);
  else console.error(
    "Usage: compile-context.mjs <compile|check|show> <proj-x> <theme> [args]\n" +
    "  compile [--wave N|all] [--roles-dir D]\n" +
    "  check   [--roles-dir D]\n" +
    "  show    <US-ID>[.backend|.frontend] | --wave N <role>",
  );
  process.exit(64);
}

const [cmd, projX, theme, ...rest] = argv;
if (!["compile", "check", "show"].includes(cmd) || !projX || !theme) usage();

let waveArg = null, rolesDirArg = null;
const positional = [];
for (let i = 0; i < rest.length; i++) {
  if (rest[i] === "--wave") waveArg = rest[++i];
  else if (rest[i] === "--roles-dir") {
    rolesDirArg = rest[++i];
    if (!rolesDirArg || rolesDirArg.startsWith("--")) usage();
  } else if (rest[i].startsWith("--")) usage();
  else positional.push(rest[i]);
}
if (waveArg !== null && waveArg !== "all" && !/^\d+$/.test(waveArg ?? "")) usage();
if (cmd === "check" && waveArg !== null) usage();
if (cmd === "show" ? positional.length !== 1 : positional.length) usage();

const BASE = projDir(projX, theme);
const OUT_DIR = join(BASE, "context");

function fail(msg, code = 1) { console.error(`compile-context.mjs: ${msg}`); process.exit(code); }
function sha256(s) { return createHash("sha256").update(s).digest("hex"); }
function tokens(s) { return Math.ceil(s.length / 4); } // documented heuristic: ~4 chars/token

if (!existsSync(BASE)) fail(`${BASE} not found — run from the repo root of an active PROJ`, 2);
// The one plan-folder resolution every plan read uses.
const PLAN_DIR = join(BASE, "3-4_plan");
if (!existsSync(PLAN_DIR)) fail(`${BASE} has no 3-4_plan/`, 2);
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const PLAN_RE = new RegExp(`^PROJ-${escapeRe(projX)}-wave-(\\d+)-plan\\.md$`);
const PLAN_WAVES = readdirSync(PLAN_DIR).map((f) => f.match(PLAN_RE)?.[1]).filter(Boolean).map(Number).sort((a, b) => a - b);
const planPath = (w) => join(PLAN_DIR, `PROJ-${projX}-wave-${w}-plan.md`);

// --- role manifests -----------------------------------------------------------
function rolesDir() {
  if (rolesDirArg) return rolesDirArg;
  if (existsSync("templates/roles")) return "templates/roles";           // repo copy (P0 setup installs)
  return join(SCRIPT_DIR, "..", "manifests", "roles");                    // skill tree
}

// Minimal YAML subset for the manifest frontmatter: flat `key: value`,
// string lists (`- item`), one-level nested maps under `claude:`.
function parseFrontmatter(text, file) {
  const m = text.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/);
  if (!m) fail(`${file}: missing frontmatter`);
  const [, fm, body] = m;
  const out = {};
  let currentKey = null, currentMap = null;
  for (const raw of fm.split(/\r?\n/)) {
    if (!raw.trim() || raw.trim().startsWith("#")) continue;
    const indent = raw.match(/^\s*/)[0].length;
    const line = raw.trim();
    if (line.startsWith("- ")) {
      if (!currentKey || !Array.isArray(out[currentKey])) fail(`${file}: stray list item '${line}'`);
      out[currentKey].push(coerce(line.slice(2).trim()));
      continue;
    }
    const kv = line.match(/^([A-Za-z_][\w-]*):\s*(.*)$/);
    if (!kv) fail(`${file}: unparseable line '${line}'`);
    const [, key, valRaw] = kv;
    if (indent > 0 && currentMap) { currentMap[key] = coerce(valRaw); continue; }
    currentMap = null;
    if (valRaw === "") {
      // either a list (items follow) or a nested map (indented lines follow)
      if (key === "claude") { out[key] = {}; currentMap = out[key]; currentKey = null; }
      else { out[key] = []; currentKey = key; }
    } else if (valRaw === "[]") {
      out[key] = []; currentKey = null;
    } else {
      out[key] = coerce(valRaw); currentKey = null;
    }
  }
  return { fm: out, body: body.trim() };
}
function coerce(v) {
  v = v.trim();
  const dq = v.match(/^"((?:[^"\\]|\\.)*)"(?:\s+#.*)?$/);
  if (dq) return dq[1];
  const sq = v.match(/^'((?:[^']|'')*)'(?:\s+#.*)?$/);
  if (sq) return sq[1].replace(/''/g, "'");
  v = v.replace(/\s+#.*$/, "").trim();
  if (v === "true") return true;
  if (v === "false") return false;
  if (/^-?\d+$/.test(v)) return parseInt(v, 10);
  return v;
}

const SOURCE_IDS = [
  "product", "architecture-overview", "proj-architecture", "guidelines",
  "ground-file", "test-conventions", "design-system", "components", "review-checklist",
  "api-contracts-own-wave", "security-baseline", "review-criteria", "diff-scope",
];

function loadManifests() {
  const dir = rolesDir();
  if (!existsSync(dir)) fail(`roles dir not found: ${dir}`, 2);
  const manifests = [];
  for (const f of readdirSync(dir).filter((f) => f.endsWith(".md")).sort()) {
    const { fm, body } = parseFrontmatter(readFileSync(join(dir, f), "utf8"), join(dir, f));
    for (const req of ["name", "description", "tier", "scope", "inject", "budget_tokens"])
      if (fm[req] === undefined) fail(`${f}: missing required manifest field '${req}'`);
    // the name becomes a file name (roles/wave-N/<name>.md, .claude/agents/factory-<name>.md)
    if (typeof fm.name !== "string" || !/^[a-z][a-z0-9-]*$/.test(fm.name)) fail(`${f}: manifest name '${fm.name}' must match ^[a-z][a-z0-9-]*$`);
    if (!Array.isArray(fm.inject)) fail(`${f}: manifest inject must be a list`);
    if (typeof fm.budget_tokens !== "number" || !Number.isFinite(fm.budget_tokens) || fm.budget_tokens <= 0)
      fail(`${f}: manifest budget_tokens must be a positive finite number`);
    for (const id of fm.inject)
      if (!SOURCE_IDS.includes(id)) fail(`${f}: unknown inject source id '${id}' (closed vocabulary: ${SOURCE_IDS.join(", ")})`);
    manifests.push({ ...fm, preamble: body, file: join(dir, f) });
  }
  if (manifests.length === 0) fail(`no role manifests in ${dir}`, 2);
  return manifests;
}

// A repo-local manifest synced before worker files existed would contradict
// the file its worker reads (story in the spawn prompt, no design system).
function checkManifests(manifests) {
  for (const m of manifests) {
    if (!["implementer", "frontend-implementer", "backend-implementer"].includes(m.name)) continue;
    if (m.inject.includes("review-checklist"))
      fail(`${m.file}: review-checklist is reserved for reviewers; implementers read it by path only after writing`, 2);
    if (/## Deine Story/.test(m.preamble))
      fail(`${m.file}: preamble names the retired German story heading — refresh the manifest via sync-framework or use \`## Your Story\``, 2);
    if (/tasks\s+arrive\s+in\s+the\s+spawn\s+prompt/.test(m.preamble))
      fail(`${m.file}: preamble still says the story arrives in the spawn prompt — take the current manifest via sync-framework or align it by hand (story and ACs are in the worker file's \`## Your Story\`)`, 2);
    if (m.name === "implementer" && !m.inject.includes("design-system"))
      fail(`${m.file}: inject list lacks design-system — take the current manifest via sync-framework or align it by hand`, 2);
  }
}

// --- sources ------------------------------------------------------------------
function readOr(path, note) {
  if (existsSync(path)) return readFileSync(path, "utf8").trim();
  return `_(source missing: ${path} — ${note})_`;
}

function apiContractsOwnWave(wave) {
  const path = join(BASE, "api-contracts.md");
  if (!existsSync(path)) return `_(source missing: ${path} — no contracts yet)_`;
  // Keep ## sections whose heading names this wave; heuristic, documented.
  const lines = readFileSync(path, "utf8").split(/\r?\n/);
  const fenced = fenceMask(lines);
  const sections = [];
  let cur = [];
  for (let i = 0; i < lines.length; i++) {
    if (!fenced[i] && lines[i].startsWith("## ")) {
      if (cur.length) sections.push(cur.join("\n"));
      cur = [lines[i]];
    } else if (cur.length) {
      cur.push(lines[i]);
    }
  }
  if (cur.length) sections.push(cur.join("\n"));
  const waveRe = new RegExp(`wave\\s*${wave}\\b`, "i");
  const kept = sections.filter((s) => waveRe.test(s.split("\n", 1)[0]));
  if (kept.length === 0) return `_(no api-contracts sections matched wave ${wave} — check ${path} headings)_`;
  return kept.join("\n").trim();
}

// The PROJ architecture (skill 3) is ONE document. Workers get its implementer
// view: fenced blocks (Mermaid), diagram-only sections and the per-PRD
// "Implementation on the Current System" (the planner's input) and the
// "Quality Attributes" table (the approver's and reviewers' view) dropped, every
// `### Decision N` and `### Flow N` reduced to its ID, Affects and Summary line
// (plus its optional `Changes baseline` pointer, so a worker knows which
// injected docs/ARCHITECTURE.md rule it overrides), and only the items whose
// Affects names a PRD of the wave (or `all`). Wave plans cite these same IDs.
// Parsing is strict: a malformed item heading, a doubled field or an Affects
// that names no PRD fails instead of vanishing from the file. A document
// without Summary lines fails: `factory check architecture` requires them.
const DROPPED_SECTIONS = ["PRDs Covered", "Implementation on the Current System", "System Boundaries", "Quality Attributes"];
const itemReached = new Map();   // item id -> listed in at least one compiled view (read by `check`)

function wavePrds(text, plan) {
  const lines = [];
  let fence = null;
  for (const line of text.split("\n").map((l) => l.replace(/\r$/, ""))) {
    const [, marker, info] = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/) ?? [];
    if (marker && !fence) { fence = marker; continue; }
    if (marker && fence && marker[0] === fence[0] && marker.length >= fence.length && !info.trim()) { fence = null; continue; }
    if (!fence) lines.push(line);
  }
  const header = lines.find((line) => /^\*\*PRDs involved:\*\*/.test(line));
  const ids = new Set([...((header ?? "").matchAll(/PRD-(\d+)/g))].map((m) => m[1]));
  const story = new RegExp(`^## PROJ-${escapeRe(projX)}-PRD-(\\d+)-US-\\d+(?::|\\s|$)`);
  const missing = new Set(lines.map((line) => line.match(story)?.[1]).filter((id) => id && !ids.has(id)));
  if (missing.size) fail(`${plan}: **PRDs involved:** is missing ${[...missing].map((id) => `PRD-${id}`).join(", ")} from story sections`);
  return ids.size ? ids : null;
}

function implementerView(text, path, scope, wave, prds) {
  const sections = validateArchitectureItems(parseArchitecture(text), path);
  const out = [];
  for (const { heading, lines, items } of sections) {
    if (DROPPED_SECTIONS.some((d) => heading.startsWith(d))) continue;
    if (scope === "backend" && heading.startsWith("UI Implementation Constraints")) continue;
    const kind = Object.entries(ITEM_SECTIONS).find(([h]) => heading.startsWith(h))?.[1];
    if (!kind) {
      out.push(`## ${heading}`, lines.join("\n").trim(), "");
      continue;
    }
    const kept = items.filter((d) => !prds || /\ball\b/i.test(d.affects) ||
      [...d.affects.matchAll(/PRD-(\d+)/g)].some((m) => prds.has(m[1])));
    for (const d of items) itemReached.set(d.id, itemReached.get(d.id) || kept.includes(d));
    out.push(`## ${heading}`, ...kept.map((d) => `- **${d.id}: ${d.title}** (Affects: ${d.affects}) — ${d.summary}` +
      (d.baseline ? ` _Overrides the baseline: ${d.baseline} — this ${kind.toLowerCase()} wins over the injected architecture overview._` : "")), "");
  }
  const filter = prds ? ` Only items affecting ${[...prds].map((n) => `PRD-${n}`).join(", ")} (wave ${wave}) are listed.` : "";
  return `_Implementer view of \`${path}\`: diagrams dropped, each decision and key flow reduced to its Summary.${filter} Wave plans cite these Decision IDs; open the full file for the WHY._\n\n${out.join("\n").trim()}`;
}

function projArchitecture(scope, wave, prds) {
  const arch = join(PLAN_DIR, `PROJ-${projX}-architecture.md`);
  const text = existsSync(arch) ? readFileSync(arch, "utf8") : null;
  if (text && /^\*\*Summary:\*\*/m.test(text)) return { title: `PROJ architecture (${arch})`, text: implementerView(text, arch, scope, wave, prds) };
  if (text) fail(`${arch} has no **Summary:** lines — return to beerfac_architecture (factory check architecture)`, 2);
  return { title: "PROJ architecture", text: `_(source missing: ${arch} — no decisions recorded)_` };
}

function sourceContent(id, manifest, wave, prds) {
  switch (id) {
    case "product":              return { title: "Product (docs/PRODUCT.md)", text: readOr("docs/PRODUCT.md", "no intake baseline yet") };
    case "architecture-overview":return { title: "Architecture overview (docs/ARCHITECTURE.md)", text: readOr("docs/ARCHITECTURE.md", "no intake baseline yet") };
    case "proj-architecture":    return projArchitecture(manifest.scope, wave, prds);
    case "guidelines":           return { title: "Guidelines (docs/GUIDELINES.md)", text: readOr("docs/GUIDELINES.md", "no intake baseline yet") };
    case "ground-file":          return { title: `Validated assumptions (${BASE}/ground-file.md)`, text: readOr(join(BASE, "ground-file.md"), "generated in P0 step 6b") };
    case "test-conventions":     return { title: "Test conventions (docs/test-conventions.md)", text: readOr("docs/test-conventions.md", "no intake baseline yet") };
    case "design-system":        return { title: "Design system (docs/DESIGN-SYSTEM.md)", text: readOr("docs/DESIGN-SYSTEM.md", "no intake baseline yet") };
    case "review-checklist":     return { title: "Review checklist (docs/review-checklist.md)", text: "Read `docs/review-checklist.md` for project-specific antipatterns and Known Debt. Do not re-flag existing debt; flag changes that spread it. If absent, report the missing baseline and use the available review criteria." };
    case "components":           return { title: "Component registry (docs/components.md)", text: "Read `docs/components.md` before creating or changing a component; it is deliberately referenced by path so its inventory does not consume this file's budget." };
    case "security-baseline":    return { title: "Security baseline (docs/security-baseline.md)", text: readOr("docs/security-baseline.md", "no intake baseline yet") };
    case "api-contracts-own-wave": return { title: "API contracts — own wave only", text: apiContractsOwnWave(wave) };
    case "review-criteria":      return { title: "Review criteria", text: "_(dynamic: your persona's review criteria arrive in the spawn prompt — read them there)_" };
    case "diff-scope":           return { title: "Diff scope", text: "_(dynamic: the diff scope for this review arrives in the spawn prompt)_" };
    default: fail(`unknown source id '${id}'`);
  }
}

// --- rendering (in memory) ---------------------------------------------------------
// Role context = file parts 2 to 5 (preamble, project context, architecture,
// contracts); the manifest budget applies to exactly this.
// Returns the body and its tokens per part: `preamble` (heading, role preamble, never-injected note) and one per inject source.
function roleParts(manifest, wave, prds) {
  const parts = [
    `# Worker context — role: ${manifest.name} (tier ${manifest.tier}, scope ${manifest.scope})`,
    "",
    manifest.preamble,
    "",
    "_Never injected by design: whole PRDs, other stories' wave plans, progress.md,",
    "SKILL.md texts, src/**/agent.md (reading protocol only — read the folder's",
    "agent.md before your first edit there)._",
  ];
  const sources = { preamble: tokens(parts.join("\n")) };
  for (const id of manifest.inject) {
    const { title, text } = sourceContent(id, manifest, wave, prds);
    parts.push("", `## ${title}`, "", text);
    sources[id] = tokens(`\n\n## ${title}\n\n${text}`);
  }
  return { body: parts.join("\n").trim() + "\n", sources };
}

// Files a worker is told to read by path (not injected), counted whole when present: the component registry (roles
// injecting `components`), the UI handoff (roles with the design system; the spawn prompt carries the sections the
// slice names, so this is an upper bound) and the review checklist (reviewers; every story worker after writing,
// for its Inner Ralph self-review).
const REFERENCED = [
  ["docs/components.md", () => "docs/components.md", (m) => m.inject.includes("components")],
  ["1d_prototypes/implementation-handoff.md", () => join(BASE, "1d_prototypes", "implementation-handoff.md"), (m) => m.inject.includes("design-system")],
  ["docs/review-checklist.md", () => "docs/review-checklist.md", (m, story) => story || m.inject.includes("review-checklist")],
];
function referencedTokens(manifest, story) {
  const out = {};
  for (const [label, path, applies] of REFERENCED)
    if (applies(manifest, story) && existsSync(path())) out[label] = tokens(readFileSync(path(), "utf8"));
  return out;
}
const sum = (counts) => Object.values(counts).reduce((n, t) => n + t, 0);

const CONTRACT_SIDES = [["backend", "backend-implementer"], ["frontend", "frontend-implementer"]];
// Worker file names (without .md) and roles of one resolved story.
const storyTargets = (s) => s.split === "contract"
  ? CONTRACT_SIDES.map(([side, role]) => ({ name: `${s.id}.${side}`, role, story: s }))
  : [{ name: s.id, role: s.role, story: s }];

function planStories(wave) {
  const path = planPath(wave);
  const text = readFileSync(path, "utf8");
  let stories;
  try { stories = resolveStories(text, path); }
  catch (error) { fail(error.message, 2); }
  if (stories.length === 0) fail(`${path}: no story — a wave plan needs at least one story section`, 2);
  return { path, text, stories };
}

// Every story of every wave plan, each ID in exactly one plan — otherwise the
// cross-wave cleanup would delete another wave's file and show would guess.
function allStories() {
  const seen = new Map();   // id -> plan path
  const byWave = new Map();
  for (const w of PLAN_WAVES) {
    const { path, stories } = planStories(w);
    for (const s of stories) {
      if (seen.has(s.id)) fail(`${s.id} is a story in two wave plans: ${seen.get(s.id)} and ${path} — keep it in one`, 2);
      seen.set(s.id, path);
    }
    byWave.set(w, stories);
  }
  return byWave;
}

// Renders one wave: { files: Map(relPath -> content), breaches, report, fallback }.
function renderWave(wave, manifests) {
  const { path, text, stories } = planStories(wave);
  const prds = wavePrds(text, path);
  const head = (role) => `Generated from ${path} @ ${sha256(text).slice(0, 12)} · role ${role} · wave ${wave}\n\n`;
  const files = new Map(), breaches = [], report = [];
  const contexts = new Map(), roleLoad = new Map(), workerLoad = [];
  for (const m of manifests) {
    if (m.inject.length === 0) continue;   // tier 0 / explore: no file
    const { body, sources } = roleParts(m, wave, prds);
    const t = tokens(body);
    contexts.set(m.name, body);
    // The Claude agent file repeats the role preamble the worker file already carries (kept on purpose; made visible).
    const agentFile = m.claude?.agent_file === true;
    roleLoad.set(m.name, { role: m.name, tier: m.tier, scope: m.scope, budget_tokens: m.budget_tokens, total_tokens: t,
      budget_pct: Math.round((t / m.budget_tokens) * 1000) / 10, agent_file_tokens: agentFile ? tokens(agentFileContent(m)) : 0,
      preamble_duplicated_tokens: agentFile ? tokens(m.preamble) : 0, sources, referenced_files_tokens: referencedTokens(m, false) });
    if (t > m.budget_tokens) breaches.push(`wave ${wave}: ${m.name} ${t}/${m.budget_tokens} tokens`);
    report.push(`${m.name} ${t}/${m.budget_tokens}`);
    files.set(join(OUT_DIR, "roles", `wave-${wave}`, `${m.name}.md`), head(m.name) + body);
  }
  const storyReport = [];
  for (const target of stories.flatMap(storyTargets)) {
    const body = contexts.get(target.role);
    if (!body) fail(`${path}: ${target.story.id} needs role ${target.role}, which has no manifest with an inject list in ${rolesDir()}`, 2);
    let storyText;
    try { storyText = slice(text, target.story.id); }
    catch (error) { fail(`${path}: ${target.story.id}: ${error.message}`, 2); }
    const file = `${head(target.role)}${body}\n## Your Story\n\n${storyText}`;
    files.set(join(OUT_DIR, "workers", `wave-${wave}`, `${target.name}.md`), file);
    const role = roleLoad.get(target.role), referenced = referencedTokens(manifests.find((m) => m.name === target.role), true);
    workerLoad.push({ worker_id: target.name, story_id: target.story.id, role: target.role, complexity: target.story.complexity ?? null,
      role_tokens: role.total_tokens, story_tokens: tokens(storyText), compiled_initial_tokens: tokens(file), referenced_files_tokens: referenced,
      effective_initial_load_tokens: tokens(file) + sum(referenced), agent_file_tokens: role.agent_file_tokens,
      preamble_duplicated_tokens: role.preamble_duplicated_tokens });
    storyReport.push(`${target.name} (${target.role}, story ${tokens(storyText)} tokens)`);
  }
  const compile_id = `cmp_${Date.now()}_${randomBytes(4).toString("hex")}`;
  const wave_id = `PROJ-${projX}-w${wave}`;
  return { wave, files, breaches, stories,
    load: { compile_id, wave_id, plan: path, plan_sha: sha256(text).slice(0, 12), roles: [...roleLoad.values()], workers: workerLoad },
    report: `wave ${wave}: roles ${report.join(", ")} · workers ${storyReport.join(", ")}` };
}

function agentFileContent(manifest) {
  const model = manifest.claude?.model ? `model: ${manifest.claude.model}\n` : "";
  const pointer = manifest.inject.length
    ? "\n\nDein vollständiger Auftrag steht in der Datei aus dem Spawn-Prompt. Lies sie zuerst vollständig. Fehlt der Pfad oder ist die Datei nicht lesbar, brich ab und melde das."
    : "";
  return `---\nname: factory-${manifest.name}\ndescription: "${manifest.description.replace(/"/g, '\\"')}"\ntools: ${manifest.claude?.tools ?? "Read,Grep,Glob"}\n${model}---\n\n${manifest.preamble}${pointer}\n`;
}

function atomicWrite(path, content) {
  mkdirSync(dirname(path), { recursive: true });
  const tmp = `${path}.tmp-${process.pid}`;
  writeFileSync(tmp, content);
  renameSync(tmp, path);
}

// Initial load level 1 (telemetry): context-load.json keeps the latest compile of every planned wave; one
// context.compiled event per compiled wave. effective_initial_load_tokens = the worker file plus the files it reads
// by path; a Claude worker spawned as factory-<role> also loads agent_file_tokens, of which preamble_duplicated_tokens
// repeat the worker file's preamble.
async function recordLoad(rendered) {
  const strict = process.env.FACTORY_LOG_STRICT === "1";
  const warn = (what, error) => {
    console.error(`compile-context.mjs: ${strict ? "" : "warning: "}${what} not recorded: ${error.message}`);
    if (strict) process.exitCode = 1;
  };
  const snapshot = join(BASE, "5_progress", "context-load.json");
  try {
    let previous = {};
    try { previous = JSON.parse(readFileSync(snapshot, "utf8")).waves ?? {}; } catch { /* first compile or unreadable: rebuilt */ }
    const waves = Object.fromEntries(PLAN_WAVES.map((w) => [String(w), rendered.find((r) => r.wave === w)?.load ?? previous[String(w)]]).filter(([, load]) => load));
    atomicWrite(snapshot, JSON.stringify({ estimator: "ceil(chars / 4)", waves }, null, 2) + "\n");
  } catch (error) { warn(snapshot, error); }
  let log;
  try { log = await import("./log.mjs"); } catch (error) { warn("context.compiled", error); return; }
  try {
    for (const r of rendered)
      log.emitEvent({ proj: projX, theme, type: "context.compiled", wave: r.wave, span_id: r.load.compile_id,
        data: { estimator: "ceil(chars / 4)", ...r.load }, refs: { log: snapshot } });
  } catch (error) { warn("context.compiled", error); }
}

const waveDirs = (kind) => existsSync(join(OUT_DIR, kind))
  ? readdirSync(join(OUT_DIR, kind)).filter((d) => /^wave-\d+$/.test(d)).map((d) => join(OUT_DIR, kind, d))
  : [];

if (cmd === "compile") {
  if (PLAN_WAVES.length === 0) fail(`${PLAN_DIR} has no PROJ-${projX}-wave-<N>-plan.md`, 2);
  if (waveArg !== null && waveArg !== "all" && !PLAN_WAVES.includes(Number(waveArg)))
    fail(`${planPath(waveArg)} not found — no plan for wave ${waveArg}`, 2);
  const waves = waveArg === null || waveArg === "all" ? PLAN_WAVES : [Number(waveArg)];
  const manifests = loadManifests();
  checkManifests(manifests);
  const storiesByWave = allStories();
  const rendered = waves.map((w) => renderWave(w, manifests));
  const breaches = rendered.flatMap((r) => r.breaches);
  if (breaches.length) fail(`budget breach — nothing written:\n  ${breaches.join("\n  ")}\n  Condense the sources or raise that role's manifest budget when its scope genuinely requires it.`);
  const agentFiles = manifests.filter((m) => m.claude?.agent_file === true)
    .map((m) => [join(".claude", "agents", `factory-${m.name}.md`), agentFileContent(m)]);
  // Only now touch the disk. A write error leaves a partial set: exit 1, rerun.
  try {
    for (const dir of [...waveDirs("workers"), ...waveDirs("roles")]) {
      const w = Number(dir.match(/wave-(\d+)$/)[1]);
      if (waves.includes(w) || !PLAN_WAVES.includes(w)) rmSync(dir, { recursive: true, force: true });
    }
    // Waves not compiled now keep their valid files untouched; a file of a
    // story deleted, moved or re-split in that wave's plan, a story file whose
    // header names another role than the plan now resolves (or no parseable
    // header), and a role file without manifest/inject list are removed. The
    // plan hash is deliberately not compared: post-wave notes change a plan
    // after its wave, and finished waves keep their files.
    const roleFiles = new Map(manifests.filter((m) => m.inject.length).map((m) => [`${m.name}.md`, null]));
    for (const dir of [...waveDirs("workers"), ...waveDirs("roles")]) {
      const w = Number(dir.match(/wave-(\d+)$/)[1]);
      const keep = dir.startsWith(join(OUT_DIR, "workers"))
        ? new Map(storiesByWave.get(w).flatMap(storyTargets).map((t) => [`${t.name}.md`, t.role]))
        : roleFiles;
      for (const entry of readdirSync(dir, { withFileTypes: true })) {
        const p = join(dir, entry.name);
        const valid = entry.isFile() && keep.has(entry.name) && (keep.get(entry.name) === null ||
          readFileSync(p, "utf8").split("\n", 1)[0].match(/^Generated from .+ · role (\S+) · wave \d+$/)?.[1] === keep.get(entry.name));
        if (!valid) rmSync(p, { recursive: true, force: true });
      }
    }
    for (const r of rendered) for (const [path, content] of r.files) atomicWrite(path, content);
    // ONLY factory-<role>.md files are ever written — other agents in
    // .claude/agents/ are never touched.
    for (const [path, content] of agentFiles) atomicWrite(path, content);
  } catch (error) {
    fail(`write failed (${error.message}) — the context is incomplete; fix the cause and rerun compile before spawning workers`);
  }
  for (const r of rendered) {
    console.log(r.report);
  }
  console.log(`✓ ${rendered.reduce((n, r) => n + r.files.size, 0)} file(s) -> ${OUT_DIR}/{workers,roles}/wave-{${waves.join(",")}} · ${agentFiles.length} agent file(s) -> .claude/agents/factory-*.md`);
  return recordLoad(rendered);
} else if (cmd === "check") {
  if (PLAN_WAVES.length === 0) fail(`${PLAN_DIR} has no PROJ-${projX}-wave-<N>-plan.md`, 2);
  const manifests = loadManifests();
  checkManifests(manifests);
  allStories();
  let breached = false;
  for (const w of PLAN_WAVES) {
    const r = renderWave(w, manifests);
    console.log(r.report);
    for (const b of r.breaches) { console.error(`✗ ${b} — compile would refuse at P0`); breached = true; }
  }
  const unreached = [...itemReached].filter(([, reached]) => !reached).map(([id]) => id);
  if (unreached.length) { console.error(`✗ ${unreached.join(", ")}: Affects names no PRD of any wave plan — no implementer would see it`); breached = true; }
  if (breached) { console.error("Shorten the Summary lines or the curated docs before CP1; the ground file (written at P0) still adds to these numbers."); process.exit(1); }
  console.log(`✓ check ok — every story maps to a role, every role fits its budget in ${PLAN_WAVES.length} wave(s); nothing written`);
} else {
  const [name] = positional;
  if (waveArg !== null) {
    const roles = loadManifests().filter((m) => m.inject.length).map((m) => m.name);
    const w = Number(waveArg);
    if (waveArg === "all" || !PLAN_WAVES.includes(w) || !roles.includes(name))
      usage(`show: no role file '${name}' in wave ${waveArg} — candidates: ${PLAN_WAVES.flatMap((pw) => roles.map((r) => `--wave ${pw} ${r}`)).join(", ")}`);
    const p = join(OUT_DIR, "roles", `wave-${w}`, `${name}.md`);
    if (!existsSync(p)) fail(`${p} not found — run compile ${projX} ${theme} --wave ${w}`, 2);
    process.stdout.write(readFileSync(p, "utf8"));
  } else {
    const targets = [...allStories()].flatMap(([w, stories]) => stories.flatMap(storyTargets).map((t) => ({ ...t, wave: w })));
    const target = targets.find((t) => t.name === name);
    if (!target) {
      const split = targets.filter((t) => t.story.id === name).map((t) => t.name);
      if (split.length) usage(`show: ${name} is split (contract) — candidates: ${split.join(", ")}`);
      const roles = loadManifests().filter((m) => m.inject.length).map((m) => m.name);
      if (roles.includes(name)) usage(`show: role files are per wave — candidates: ${PLAN_WAVES.map((w) => `--wave ${w} ${name}`).join(", ")}`);
      usage(`show: unknown worker '${name}' — candidates: ${targets.map((t) => t.name).join(", ")}`);
    }
    const p = join(OUT_DIR, "workers", `wave-${target.wave}`, `${name}.md`);
    if (!existsSync(p)) fail(`${p} not found — run compile ${projX} ${theme} --wave ${target.wave}`, 2);
    process.stdout.write(readFileSync(p, "utf8"));
  }
}
}

const isMain = () => { try { return realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) await context(process.argv.slice(2));
