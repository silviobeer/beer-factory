#!/usr/bin/env node
// chain check proto <proj-dir> [--json]
//
// Structure check of a PROJ folder with the prototype-hub layout: folder name and stage, the Open Questions
// blocks of every carrier document, and (when `1d_prototypes/` exists) sitemap.json against its schema and
// the cross-reference rules, sitemap.html freshness, implementation-handoff.md, iteration-log.md and the
// source references of kit components, plus kit drift against upstream.lock when it can be computed.
// Exit 0: no error (warnings allowed), 1: at least one error, 2: unreadable input, 64: usage.
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { headingAnchors, parseHeadings } from "./document-parser.mjs";
import { checkOpenQuestions } from "./proj-questions.mjs";
import { sitemapHash } from "./proto-sitemap.mjs";
import { loadSitemapSchema, schemaErrors } from "./sitemap-schema.mjs";

export const STAGES = ["seed", "concept", "layout", "prototype", "prds", "plan"];
export const HANDOFF_H2 = ["Project Mode", "Mockup Runtime", "Screen References", "Source References", "Selected UI Direction", "Reuse", "New Component Candidates", "Design Tokens And Styling", "Flow Descriptions", "Interaction Contract", "Implementation Tolerance", "Demo-Only In Mockup", "Open UI Risks"];
export const ITERATION_FIELDS = ["Question", "Finding", "Change", "Driver", "Affects concept", "Screen(s)"];
const SOURCE_REF = /source: (app-worker|web-app|server-app)\/([^\s@`]+)@([0-9a-f]{7,40})\b/;
const UPSTREAM_ENV = { "app-worker": "APP_WORKER_DIR", "web-app": "WEB_APP_DIR", "server-app": "SERVER_APP_DIR" };

const exists = (p) => fs.existsSync(p);
const read = (p) => fs.readFileSync(p, "utf8").replace(/\r\n/g, "\n");
const hasContent = (chunk) => chunk.replace(/<!--[\s\S]*?-->/g, "").split("\n").some((l) => l.trim() && !/^#{1,6} /.test(l.trim()));
function fenceFlags(lines) {
  let fence = null;
  return lines.map((line) => {
    const m = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/);
    if (m && !fence) { fence = m[1]; return true; }
    if (m && fence && m[1][0] === fence[0] && m[1].length >= fence.length && !m[2].trim()) { fence = null; return true; }
    return !!fence;
  });
}

export function projInfo(dir) {
  const name = path.basename(path.resolve(dir));
  const m = name.match(/^PROJ-([1-9]\d*)-([a-z0-9]+(?:-[a-z0-9]+)*)$/);
  return m ? { name, proj: Number(m[1]), theme: m[2] } : { name, proj: null, theme: null };
}

export function detectStage(dir, proj) {
  const has = (p) => exists(path.join(dir, p));
  const list = (p) => (has(p) ? fs.readdirSync(path.join(dir, p)) : []);
  let stage = null;
  if (has("0_context/seed.md")) stage = "seed";
  if (has(`1_concept/PROJ-${proj}-concept.md`)) stage = "concept";
  if (has("1b_visual-companion/layout-decision.md")) stage = "layout";
  if (has("1d_prototypes/sitemap.json")) stage = "prototype";
  if (list("2_PRDs").some((f) => new RegExp(`^PROJ-${proj}-PRD-\\d+-.+\\.md$`).test(f))) stage = "prds";
  if (has(`3-4_plan/PROJ-${proj}-architecture.md`) || list("3-4_plan").some((f) => new RegExp(`^PROJ-${proj}-wave-\\d+-plan\\.md$`).test(f))) stage = "plan";
  return stage;
}

// ------------------------------------------------------------------ sitemap
function checkSitemap(dir, info, add) {
  const rel = "1d_prototypes/sitemap.json";
  const file = path.join(dir, rel);
  let json;
  try { json = JSON.parse(read(file)); } catch (e) { add("SITEMAP-SCHEMA", "error", rel, `not valid JSON: ${e.message}`); return null; }
  const errors = schemaErrors(loadSitemapSchema(), json);
  if (errors.length) {
    const isPlatform = (e) => /\/platform$/.test(e.path);
    const platformErr = errors.some(isPlatform);
    if (platformErr) add("SITEMAP-INVALID-PLATFORM", "error", rel, "platform must be one of web, mobile, legacy");
    const others = errors.filter((e) => !isPlatform(e));
    if (others.length) add("SITEMAP-SCHEMA", "error", rel, others.slice(0, 5).map((e) => `${e.path || "/"} ${e.message}`).join("; "));
    return null;
  }
  if (json.proj !== info.proj) add("SITEMAP-PROJ-MISMATCH", "error", rel, `proj ${json.proj} does not match folder PROJ-${info.proj}`);
  if (json.theme !== info.theme) add("SITEMAP-PROJ-MISMATCH", "error", rel, `theme "${json.theme}" does not match folder theme "${info.theme}"`);
  const byId = new Map();
  for (const n of json.nodes) {
    if (byId.has(n.id)) add("SITEMAP-DUPLICATE-ID", "error", rel, `duplicate node id ${n.id}`); else byId.set(n.id, n);
  }
  const flowIds = new Set();
  for (const f of json.flows ?? []) {
    if (flowIds.has(f.id)) add("SITEMAP-DUPLICATE-ID", "error", rel, `duplicate flow id ${f.id}`); else flowIds.add(f.id);
  }
  const routes = new Set();
  const inCycle = new Set();
  const conceptFile = path.join(dir, `1_concept/PROJ-${info.proj}-concept.md`);
  const conceptAnchors = exists(conceptFile) ? headingAnchors(read(conceptFile)) : null;
  for (const n of json.nodes) {
    if (n.parent != null) {
      const p = byId.get(n.parent);
      if (!p) add("SITEMAP-PARENT-UNKNOWN", "error", rel, `${n.id}: parent ${n.parent} does not exist`);
      else if (p.platform !== n.platform) add("SITEMAP-PARENT-PLATFORM", "error", rel, `${n.id}: parent ${p.id} is on platform ${p.platform}; the hierarchy stays within one platform (use an edge)`);
    }
    // parent cycle: walk up with a visited set; report each cycle once
    const seen = [];
    for (let cur = n; cur; cur = cur.parent == null ? null : byId.get(cur.parent)) {
      if (seen.includes(cur.id)) {
        const loop = seen.slice(seen.indexOf(cur.id));
        if (!loop.some((id) => inCycle.has(id))) add("SITEMAP-PARENT-CYCLE", "error", rel, `parent chain is a cycle: ${loop.join(" -> ")} -> ${cur.id}`);
        loop.forEach((id) => inCycle.add(id));
        break;
      }
      seen.push(cur.id);
    }
    if ((n.kind ?? "screen") === "screen") {
      const key = `${n.platform}:${n.route}`;
      if (routes.has(key)) add("SITEMAP-ROUTE-DUPLICATE", "error", rel, `route ${n.route} used twice on ${n.platform}`); else routes.add(key);
      const src = path.join(dir, "1d_prototypes", n.source);
      if (!exists(src) || !fs.statSync(src).isFile()) add("SITEMAP-SOURCE-MISSING", "error", rel, `${n.id}: source file 1d_prototypes/${n.source} not found`);
      if (n.conceptRef && !(conceptAnchors?.has(n.conceptRef))) add("SITEMAP-CONCEPTREF-UNRESOLVED", "error", rel, `${n.id}: conceptRef #${n.conceptRef} not found in the concept`);
    }
  }
  const seenEdges = new Set();
  for (const e of json.edges) {
    const label = `edge ${e.from} -> ${e.to}`;
    for (const end of ["from", "to"]) if (!byId.has(e[end])) add("SITEMAP-EDGE-UNKNOWN-NODE", "error", rel, `${label}: ${end} node ${e[end]} does not exist`);
    if (e.from === e.to) add("SITEMAP-EDGE-SELF-LOOP", "error", rel, `${label}: self loops are not allowed (a change inside a screen is a state)`);
    const key = `${e.from}>${e.to}>${e.label}`;
    if (seenEdges.has(key)) add("SITEMAP-EDGE-DUPLICATE", "error", rel, `duplicate edge ${key}`);
    seenEdges.add(key);
    if (e.fromState && byId.get(e.from) && !byId.get(e.from).states.includes(e.fromState)) add("SITEMAP-EDGE-UNKNOWN-STATE", "error", rel, `${label}: fromState ${e.fromState} is not in the states of ${e.from}`);
    if (e.toState && byId.get(e.to) && !byId.get(e.to).states.includes(e.toState)) add("SITEMAP-EDGE-UNKNOWN-STATE", "error", rel, `${label}: toState ${e.toState} is not in the states of ${e.to}`);
    if (e.flow && !flowIds.has(e.flow)) add("SITEMAP-EDGE-UNKNOWN-FLOW", "error", rel, `${label}: flow ${e.flow} is not declared in flows`);
  }
  const platforms = new Set(json.nodes.filter((n) => (n.kind ?? "screen") === "screen").map((n) => n.platform));
  for (const p of platforms) if (!exists(path.join(dir, "1d_prototypes", p))) add("LAYOUT-MISSING-DIR", "error", "1d_prototypes", `platform ${p} is used in the sitemap but 1d_prototypes/${p}/ is missing`);
  if (platforms.size > 1 && !exists(path.join(dir, "1d_prototypes", "shared"))) add("LAYOUT-MISSING-DIR", "error", "1d_prototypes", "more than one platform: 1d_prototypes/shared/ is required");
  const html = "1d_prototypes/sitemap.html";
  if (!exists(path.join(dir, html))) add("SITEMAP-HTML-MISSING", "error", html, "sitemap.html is missing (generate it with `chain proto sitemap`)");
  else {
    const m = read(path.join(dir, html)).match(/<meta name="sitemap-source-sha256" content="([0-9a-f]{64})"/);
    if (!m || m[1] !== sitemapHash(json)) add("SITEMAP-HTML-STALE", "error", html, "sitemap.html does not match sitemap.json (regenerate it with `chain proto sitemap`)");
  }
  return json;
}

// ------------------------------------------------------------------ handoff
function checkHandoff(dir, sitemap, add, sourceRefs) {
  const rel = "1d_prototypes/implementation-handoff.md";
  const file = path.join(dir, rel);
  if (!exists(file)) { add("HANDOFF-MISSING", "error", rel, "implementation-handoff.md is missing"); return; }
  const text = read(file);
  const lines = text.split("\n");
  const hs = parseHeadings(text);
  const section = (h) => lines.slice(h.line, h.end);
  const h1 = hs.find((h) => h.level === 1);
  if (!h1 || !/^PROJ-\d+ UI Implementation Handoff — .+$/.test(h1.title)) add("HANDOFF-H1", "error", rel, "the H1 must be `# PROJ-<X> UI Implementation Handoff — <theme>` (em dash U+2014)", h1?.line ?? 1);
  const h2 = hs.filter((h) => h.level === 2);
  let last = -1;
  for (const t of HANDOFF_H2) {
    const h = h2.find((x) => x.title === t);
    if (!h) { add("HANDOFF-MISSING-HEADING", "error", rel, `missing heading \`## ${t}\``); continue; }
    if (h.line < last) add("HANDOFF-HEADING-ORDER", "error", rel, `\`## ${t}\` is out of order`, h.line);
    last = Math.max(last, h.line);
    if (!hasContent(section(h).join("\n"))) add("HANDOFF-EMPTY-SECTION", "error", rel, `section \`## ${t}\` is empty`, h.line);
  }
  // Reuse / Kit labels need a source reference; Kit cites the kit upstreams, never web-app
  for (const title of ["Reuse", "New Component Candidates"]) {
    const h = h2.find((x) => x.title === title);
    if (!h) continue;
    section(h).forEach((l, i) => {
      const at = h.line + 1 + i;
      if (/^- (Reuse|Kit):/.test(l) && !SOURCE_REF.test(l)) add("KIT-SOURCE-FORMAT", "error", rel, `a \`Reuse:\`/\`Kit:\` line needs \`source: <repo>/<path>@<sha>\`: ${l.slice(0, 70)}`, at);
      if (/^- Kit:/.test(l) && SOURCE_REF.test(l) && !/source: (app-worker|server-app)\//.test(l)) add("KIT-SOURCE-FORMAT", "error", rel, `Kit: components cite app-worker (mobile) or server-app (legacy): ${l.slice(0, 70)}`, at);
    });
  }
  lines.forEach((l, i) => { for (const m of l.matchAll(new RegExp(SOURCE_REF.source, "g"))) sourceRefs.push({ repo: m[1], path: m[2], sha: m[3], line: i + 1 }); });
  if (!sitemap) return;
  // Screen References vs the sitemap
  const sr = h2.find((h) => h.title === "Screen References");
  if (sr) {
    const rows = section(sr).map((l, i) => ({ l, line: sr.line + 1 + i })).filter(({ l }) => l.startsWith("|")).slice(2);
    const screens = new Map(sitemap.nodes.filter((n) => (n.kind ?? "screen") === "screen").map((n) => [n.id, n]));
    const referenced = new Set();
    for (const { l, line } of rows) {
      const cells = l.trim().replace(/^\||\|$/g, "").split("|").map((c) => c.trim());
      const src = (cells[1] ?? "").replace(/`/g, "");
      if (src === "sitemap.html" || src === "sitemap.json") continue;
      const m = cells[0]?.match(/^`([a-z0-9]+(?:-[a-z0-9]+)*)`/);
      if (!m) { add("HANDOFF-ROW-NO-NODE-ID", "error", rel, `a Screen References row must start with the sitemap node id in backticks: ${cells[0]}`, line); continue; }
      const n = screens.get(m[1]);
      if (!n) { add("HANDOFF-SCREEN-NOT-IN-SITEMAP", "error", rel, `screen ${m[1]} is in the handoff but not a screen node in sitemap.json`, line); continue; }
      referenced.add(n.id);
      if (src !== n.source) add("HANDOFF-SOURCE-MISMATCH", "error", rel, `${n.id}: handoff source ${src} differs from the sitemap source ${n.source}`, line);
    }
    for (const id of screens.keys()) if (!referenced.has(id)) add("SITEMAP-NODE-NOT-IN-HANDOFF", "error", rel, `screen node ${id} has no row in Screen References`, sr.line);
  }
  // every flow of the sitemap should be described under Flow Descriptions (warning)
  const fd = h2.find((h) => h.title === "Flow Descriptions");
  if (fd) {
    const described = new Set(hs.filter((h) => h.level === 3 && h.line > fd.line && h.line <= fd.end).map((h) => h.title.trim()));
    for (const f of sitemap.flows ?? []) if (!described.has(f.title)) add("HANDOFF-FLOW-NOT-DESCRIBED", "warning", rel, `flow "${f.title}" has no \`### ${f.title}\` heading under Flow Descriptions`, fd.line);
  }
}

// ------------------------------------------------------------------ iteration log
function checkIterationLog(dir, add) {
  const rel = "1d_prototypes/iteration-log.md";
  const file = path.join(dir, rel);
  if (!exists(file)) { add("ITERATION-LOG-MISSING-FILE", "error", rel, "iteration-log.md is missing (at least Iteration 1 is required once a prototype exists)"); return; }
  const text = read(file);
  const lines = text.split("\n");
  const fenced = fenceFlags(lines);
  const h1 = parseHeadings(text).find((h) => h.level === 1);
  if (!h1 || !/^Mockup Iteration Log — PROJ-\d+ .+$/.test(h1.title)) add("ITERATION-LOG-H1", "error", rel, "the H1 must be `# Mockup Iteration Log — PROJ-<X> <theme>` (em dash U+2014)", h1?.line ?? 1);
  const idx = [];
  lines.forEach((l, i) => { if (!fenced[i] && /^## /.test(l)) idx.push(i); });
  const iters = idx.filter((i) => /^## Iteration /.test(lines[i]));
  if (!iters.length) add("ITERATION-LOG-NO-ENTRY", "error", rel, "no `## Iteration <N> — <date>` entry");
  let expect = 1;
  for (const start of iters) {
    const hm = lines[start].match(/^## Iteration (\d+) — (\d{4}-\d{2}-\d{2})$/);
    if (!hm) { add("ITERATION-LOG-HEADING", "error", rel, `the heading must be \`## Iteration <N> — <YYYY-MM-DD>\` (em dash U+2014): ${lines[start]}`, start + 1); continue; }
    if (Number(hm[1]) !== expect) add("ITERATION-LOG-NUMBERING", "error", rel, `expected Iteration ${expect}, found ${hm[1]}`, start + 1);
    expect = Number(hm[1]) + 1;
    const next = idx.find((i) => i > start) ?? lines.length;
    const fields = new Map();
    let label = null;
    for (let i = start + 1; i < next; i++) {
      const fm = lines[i].match(/^- (Question|Finding|Change|Driver|Affects concept|Screen\(s\)):\s*(.*)$/);
      if (fm && !fenced[i]) { label = fm[1]; fields.set(label, { text: fm[2], line: i + 1 }); }
      else if (label && lines[i].trim()) fields.get(label).text += " " + lines[i].trim();
    }
    for (const f of ITERATION_FIELDS) {
      const v = fields.get(f);
      if (!v) add("ITERATION-LOG-MISSING-FIELD", "error", rel, `Iteration ${hm[1]}: missing field \`- ${f}:\``, start + 1);
      else if (!v.text.trim()) add("ITERATION-LOG-MISSING-FIELD", "error", rel, `Iteration ${hm[1]}: field \`${f}\` is empty`, v.line);
    }
    const d = fields.get("Driver");
    if (d?.text && !/^(stakeholder feedback|own decision|open question resolved)/.test(d.text)) add("ITERATION-LOG-BAD-VALUE", "error", rel, `Iteration ${hm[1]}: Driver must start with stakeholder feedback | own decision | open question resolved`, d.line);
    const a = fields.get("Affects concept");
    if (a?.text && !/^(yes \((scope|behavior)\)|no \(presentation-only\))/.test(a.text)) add("ITERATION-LOG-BAD-VALUE", "error", rel, `Iteration ${hm[1]}: Affects concept must start with yes (scope) | yes (behavior) | no (presentation-only)`, a.line);
  }
}

// ------------------------------------------------------------------ drift
// upstream.lock: one full 40-character SHA per repository (the file format is not fixed beyond that), so
// read both shapes: JSON ({"app-worker": "<sha>"} or {"app-worker": {"sha": "<sha>"}}, at any depth) and
// text lines (`app-worker <sha>`, `app-worker=<sha>`, `app-worker: <sha>`).
export function parseUpstreamLock(text) {
  const pins = {};
  const take = (repo, value) => { const sha = typeof value === "string" ? value : value?.sha ?? value?.commit; if (typeof sha === "string" && /^[0-9a-f]{40}$/.test(sha)) pins[repo] ??= sha; };
  try {
    const walk = (o) => { if (o && typeof o === "object") for (const [k, v] of Object.entries(o)) { if (k in UPSTREAM_ENV) take(k, v); walk(v); } };
    walk(JSON.parse(text));
  } catch {
    for (const line of text.split("\n")) { const m = line.match(/^\s*(app-worker|web-app|server-app)\s*[:=\s]\s*([0-9a-f]{40})\b/); if (m) pins[m[1]] ??= m[2]; }
  }
  return pins;
}

function checkDrift(dir, sourceRefs, add, notes) {
  const refs = sourceRefs;
  if (!refs.length) return;
  const lock = path.join(path.dirname(path.resolve(dir)), "upstream.lock");
  if (!exists(lock)) { notes.push("drift check skipped: no upstream.lock in the projects folder"); return; }
  const pins = parseUpstreamLock(read(lock));
  const rel = "1d_prototypes/implementation-handoff.md";
  const done = new Set();
  for (const r of refs) {
    const env = UPSTREAM_ENV[r.repo];
    const pin = pins[r.repo];
    const upstream = process.env[env];
    if (!pin) { notes.push(`drift check skipped for ${r.repo}: upstream.lock has no 40-character SHA for it`); continue; }
    if (!upstream || !exists(upstream)) { notes.push(`drift check skipped for ${r.repo}: ${env} is not set to a checkout`); continue; }
    const key = `${r.repo}/${r.path}@${r.sha}`;
    if (done.has(key)) continue;
    done.add(key);
    try {
      execFileSync("git", ["-C", upstream, "diff", "--quiet", r.sha, pin, "--", r.path], { stdio: "ignore" });
    } catch (error) {
      if (error.status === 1) add("DRIFT-KIT-COMPONENT", "warning", rel, `${r.repo}/${r.path}: the template changed between ${r.sha} and the pin ${pin.slice(0, 7)} (re-sync the component and raise its sha)`, r.line);
      else notes.push(`drift check skipped for ${key}: git could not compare (${error.message.split("\n")[0]})`);
    }
  }
}

// ------------------------------------------------------------------ main check
export function checkProj(dir) {
  const findings = [];
  const notes = [];
  const add = (code, severity, file, message, line) => findings.push({ code, severity, file, line: line ?? 1, message });
  const info = projInfo(dir);
  const meta = { proj: info.proj, theme: info.theme, stage: null, platforms: [], nodeCount: 0, screenCount: 0, crossPlatform: false, iterationCount: 0 };
  if (info.proj == null) {
    add("LAYOUT-FOLDER-NAME", "error", ".", `folder name "${info.name}" must match PROJ-<X>-<theme> (theme: lowercase kebab-case, X without leading zeros)`);
    return { findings, notes, meta };
  }
  const stage = detectStage(dir, info.proj);
  meta.stage = stage;
  if (!stage) add("LAYOUT-NO-STAGE", "error", ".", "no seed, concept or later artifact found");
  else if (STAGES.indexOf(stage) > STAGES.indexOf("concept") && !exists(path.join(dir, `1_concept/PROJ-${info.proj}-concept.md`))) add("LAYOUT-STAGE-GAP", "warning", "1_concept", `stage ${stage} reached without a concept file`);
  for (const f of checkOpenQuestions(dir, info.proj)) findings.push(f);
  if (exists(path.join(dir, "1d_prototypes"))) {
    const hasSitemap = exists(path.join(dir, "1d_prototypes/sitemap.json"));
    const sitemap = hasSitemap ? checkSitemap(dir, info, add) : null;
    if (!hasSitemap) add("SITEMAP-MISSING", "error", "1d_prototypes/sitemap.json", "1d_prototypes/ exists but sitemap.json is missing");
    const sourceRefs = [];
    if (sitemap || exists(path.join(dir, "1d_prototypes/implementation-handoff.md"))) checkHandoff(dir, sitemap, add, sourceRefs);
    if (sitemap) {
      checkIterationLog(dir, add);
      const screens = sitemap.nodes.filter((n) => (n.kind ?? "screen") === "screen");
      const platformOf = new Map(sitemap.nodes.map((n) => [n.id, n.platform]));
      meta.nodeCount = sitemap.nodes.length;
      meta.screenCount = screens.length;
      meta.platforms = ["web", "mobile", "legacy"].filter((p) => screens.some((n) => n.platform === p));
      meta.crossPlatform = sitemap.edges.some((e) => platformOf.get(e.from) !== platformOf.get(e.to));
      const log = path.join(dir, "1d_prototypes/iteration-log.md");
      meta.iterationCount = exists(log) ? (read(log).match(/^## Iteration \d+ — /gm) ?? []).length : 0;
    }
    checkDrift(dir, sourceRefs, add, notes);
  } else notes.push("no 1d_prototypes/ folder: prototype checks skipped");
  return { findings, notes, meta };
}

function main(args) {
  let dir = null, json = false;
  for (const arg of args) {
    if (arg === "--json") json = true;
    else if (arg.startsWith("--") || dir) { console.error("usage: validate-prototypes.mjs <proj-dir> [--json]"); return 64; }
    else dir = arg;
  }
  if (!dir) { console.error("usage: validate-prototypes.mjs <proj-dir> [--json]"); return 64; }
  if (!exists(dir) || !fs.statSync(dir).isDirectory()) {
    if (json) console.log(JSON.stringify({ ok: false, errors: [{ code: "INPUT-UNREADABLE", message: "cannot read input: not a directory", line: 1 }], warnings: [], meta: null }, null, 2));
    else console.error(`${dir}:1: cannot read input: not a directory`);
    return 2;
  }
  const { findings, notes, meta } = checkProj(dir);
  const errors = findings.filter((f) => f.severity === "error");
  const warnings = findings.filter((f) => f.severity !== "error");
  if (json) {
    const strip = ({ code, message, line, file }) => ({ code, message, line, file });
    console.log(JSON.stringify({ ok: errors.length === 0, errors: errors.map(strip), warnings: warnings.map(strip), notes, meta }, null, 2));
  } else {
    for (const f of findings) console.error(`${path.join(dir, f.file)}:${f.line}: ${f.severity} ${f.code}: ${f.message}`);
    for (const n of notes) console.error(`note: ${n}`);
    if (!errors.length) console.log(`Prototype structure passed: ${path.basename(path.resolve(dir))} (stage ${meta.stage ?? "none"}, ${warnings.length} warning(s))`);
  }
  return errors.length ? 1 : 0;
}

const isMain = () => { try { return fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) process.exitCode = main(process.argv.slice(2));
