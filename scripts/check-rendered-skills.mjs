#!/usr/bin/env node
// Checks the rendered skill trees (see render-skills.mjs) against the hard rules of the
// Agent Skills spec / Claude Code / Codex / Antigravity, and scans for other-provider leaks.
//   node scripts/check-rendered-skills.mjs <rendered-root>  (root holds claude/skills, codex/skills, antigravity/skills)
//
// Fails (exit 1):
//   - SKILL.md frontmatter: name <= 64 chars of [a-z0-9_-], no "claude"/"anthropic";
//     description non-empty, <= 1024 chars, no "<" or ">"
//   - markdown that names ANOTHER provider's install path or tools (each tree is scanned for the
//     other two providers' patterns), unless it is listed in scripts/provider-leak-allowlist.txt with
//     its exact count of matching lines (a stale count fails too)
//   - a missing local Markdown reference or subskill, or a duplicate skill name
//   - a file under a skill that SKILL.md does not name but another referenced file does (Anthropic:
//     "keep references one level deep from SKILL.md", or Claude may read them only partially)
//   - antigravity tree: a markdown file over 800 lines or 46,080 bytes (Antigravity reads at most
//     that much of a file in one view)
// Warns (exit 0): name+description of all skills exceed the Codex skill-list budget (8000 chars
//   when the context window is unknown); antigravity tree: a SKILL.md body (after the frontmatter)
//   over 24,000 bytes (Antigravity truncates a preloaded body there, keeping the top).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const [root] = process.argv.slice(2);
if (!root) { console.error('usage: check-rendered-skills.mjs <rendered-root>'); process.exit(64); }
const here = path.dirname(fileURLToPath(import.meta.url));
const errors = [];
const err = m => errors.push(m);

// What only one provider has: its install path and its tool names. Each rendered tree is scanned for
// the patterns of the other two. Codex's project folder .agents/skills is foreign only to Claude:
// Antigravity reads the same folder. Scripts are not scanned (cross-review/preflight legitimately
// handle every provider); markdown is.
const OWN = {
  claude: { re: /~\/\.claude\b|\.claude\/|AskUserQuestion|subagent_type|claude -p/, label: 'Claude' },
  codex: { re: /~\/\.codex\b|\.codex\/|spawn_agent|codex exec/, label: 'Codex' },
  antigravity: { re: /~\/\.gemini\b|\.gemini\/|invoke_subagent|ask_question|agy -p/, label: 'Antigravity' },
};
const SHARED_CODEX_FOLDER = /\.agents\/skills/; // Codex's, foreign in the claude tree only
const FOREIGN = Object.fromEntries(Object.keys(OWN).map(provider => [provider,
  Object.keys(OWN).filter(p => p !== provider).map(p => ({
    re: provider === 'claude' && p === 'codex' ? new RegExp(`${OWN.codex.re.source}|${SHARED_CODEX_FOLDER.source}`) : OWN[p].re,
    label: OWN[p].label,
  }))]));
// Antigravity: one file view reads at most 800 lines or 46,080 bytes; a preloaded SKILL.md body is cut at 24,000 bytes.
const AG_MAX_LINES = 800, AG_MAX_BYTES = 46080, AG_BODY_BYTES = 24000;
const DESC_BUDGET = 8000;
// A markdown path as skills cite them: `references/x.md`, `subskills/y.md`, ./z.md
const MD_REF = /(?:^|[\s`(\[])((?:\.\/)?(?:[\w.-]+\/)*[\w.-]+\.md)\b(?!\.\w)/g;

// Markdown files of one skill that SKILL.md cites directly (level 1) and the ones only reachable
// through another cited file (level 2: forbidden).
function deepReferences(skillDir, where) {
  const files = new Set(walk(skillDir).map(f => path.relative(skillDir, f)));
  const cites = rel => {
    const text = fs.readFileSync(path.join(skillDir, rel), 'utf8');
    const out = new Set();
    for (const m of text.matchAll(MD_REF)) {
      const c = m[1].replace(/^\.\//, '');
      // Check shipped instructions only. Examples may also cite project files or .md.tmpl templates.
      if (/^(references|subskills)\//.test(c) && !files.has(c)) {
        err(`${where}: ${rel} cites missing ${c}`);
      }
      for (const cand of [c, path.join(path.dirname(rel), c)].map(x => path.normalize(x))) {
        if (files.has(cand) && cand !== rel && cand !== 'SKILL.md') { out.add(cand); break; }
      }
    }
    return out;
  };
  const direct = cites('SKILL.md');
  const deep = new Map();
  for (const ref of direct) {
    if (!ref.endsWith('.md')) continue;
    for (const other of cites(ref)) if (!direct.has(other)) (deep.get(other) ?? deep.set(other, []).get(other)).push(ref);
  }
  return deep;
}

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(e =>
    e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
}

// Minimal frontmatter reader: top-level `key: value`, quoted or plain, folded/literal blocks, indented continuations.
function frontmatter(text) {
  const m = text.match(/^---\r?\n([\s\S]*?)\r?\n---/);
  if (!m) return null;
  const out = {}; let key = null;
  for (const line of m[1].split(/\r?\n/)) {
    const kv = line.match(/^([A-Za-z][\w-]*):\s*(.*)$/);
    if (kv) { key = kv[1]; out[key] = kv[2]; }
    else if (key && /^\s+\S/.test(line)) out[key] += ' ' + line.trim();
  }
  for (const k of Object.keys(out)) {
    let v = out[k].replace(/^[>|][-+]?\s*/, '').replace(/\s+/g, ' ').trim();
    if (/^(".*"|'.*')$/.test(v)) v = v.slice(1, -1);
    out[k] = v;
  }
  return out;
}

// Antigravity reads at most AG_MAX_LINES lines or AG_MAX_BYTES bytes of a file in one view (fail), and
// cuts a preloaded SKILL.md body at AG_BODY_BYTES (warn: the top survives).
function antigravityLimits(rel, text, bytes) {
  const lines = text.split('\n').length - (text.endsWith('\n') ? 1 : 0);
  if (lines > AG_MAX_LINES || bytes > AG_MAX_BYTES)
    err(`antigravity: ${rel} has ${lines} lines / ${bytes} bytes; Antigravity reads at most ${AG_MAX_LINES} lines or ${AG_MAX_BYTES} bytes of a file in one view (split it into references)`);
  if (path.basename(rel) !== 'SKILL.md') return;
  const body = Buffer.byteLength(text.replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n?/, ''));
  if (body > AG_BODY_BYTES)
    console.warn(`check-rendered-skills: warning: antigravity: ${rel} body is ${body} bytes; Antigravity truncates a preloaded SKILL.md body at ${AG_BODY_BYTES} bytes, keeping the top`);
}

const allow = new Map();
const allowFile = process.env.FACTORY_LEAK_ALLOWLIST || path.join(here, 'provider-leak-allowlist.txt'); // env: tests
if (fs.existsSync(allowFile)) {
  for (const raw of fs.readFileSync(allowFile, 'utf8').split('\n')) {
    const line = raw.replace(/#.*/, '').trim();
    if (!line) continue;
    const [provider, rel, n] = line.split(/\s+/);
    if (!FOREIGN[provider] || !rel || !/^\d+$/.test(n || '')) { err(`provider-leak-allowlist.txt: bad line "${raw}"`); continue; }
    allow.set(`${provider} ${rel}`, Number(n));
  }
}

const used = new Set();
for (const provider of Object.keys(FOREIGN)) {
  const dir = path.join(root, provider, 'skills');
  if (!fs.existsSync(dir)) { err(`missing ${dir}`); continue; }
  const names = new Map();
  let budget = 0;
  for (const skill of fs.readdirSync(dir).sort()) {
    const file = path.join(dir, skill, 'SKILL.md');
    if (!fs.existsSync(file)) continue;
    const fm = frontmatter(fs.readFileSync(file, 'utf8'));
    const where = `${provider}/${skill}/SKILL.md`;
    if (!fm) { err(`${where}: no frontmatter`); continue; }
    const { name = '', description = '' } = fm;
    if (!name) err(`${where}: name missing`);
    else {
      if (name.length > 64) err(`${where}: name longer than 64 chars (${name.length})`);
      if (!/^[a-z0-9_-]*$/.test(name)) err(`${where}: name "${name}" must be lowercase letters, digits, hyphens and underscores only`);
      if (/claude|anthropic/.test(name)) err(`${where}: name "${name}" contains a reserved word`);
    }
    if (names.has(name)) err(`${where}: duplicate skill name "${name}" also used by ${names.get(name)}`);
    names.set(name, skill);
    if (!description) err(`${where}: description empty`);
    if (description.length > 1024) err(`${where}: description longer than 1024 chars (${description.length})`);
    if (/[<>]/.test(description)) err(`${where}: description contains "<" or ">" (shown escaped in the Claude Code skill list)`);
    budget += name.length + description.length;
    for (const [file, via] of deepReferences(path.join(dir, skill), where))
      err(`${where}: ${file} is only reachable through ${via.join(', ')}; name it in SKILL.md (references stay one level deep)`);
  }
  if (budget > DESC_BUDGET)
    console.warn(`check-rendered-skills: warning: ${provider} name+description total ${budget} chars; Codex lists at most ${DESC_BUDGET} when the context window is unknown`);

  const foreign = FOREIGN[provider];
  for (const file of walk(dir).filter(f => f.endsWith('.md')).sort()) {
    const rel = path.relative(dir, file);
    const buf = fs.readFileSync(file);
    const text = buf.toString('utf8');
    if (provider === 'antigravity') antigravityLimits(rel, text, buf.length);
    // one hit per line, however many foreign names it carries
    const hits = text.split('\n').map((l, i) => [i + 1, l]).filter(([, l]) => foreign.some(f => f.re.test(l)));
    const label = foreign.filter(f => hits.some(([, l]) => f.re.test(l))).map(f => f.label).join('/') || foreign.map(f => f.label).join('/');
    const key = `${provider} ${rel}`;
    const allowed = allow.get(key);
    if (allowed !== undefined) used.add(key);
    if (hits.length === (allowed ?? 0)) continue;
    const detail = hits.map(([n, l]) => `    ${rel}:${n}: ${l.trim().slice(0, 110)}`).join('\n');
    err(allowed === undefined
      ? `${provider}: ${hits.length} ${label}-specific reference(s) in ${rel} (use @SKILLS_HOME@/<provider> blocks, or list in scripts/provider-leak-allowlist.txt):\n${detail}`
      : `${provider}: ${rel} has ${hits.length} ${label}-specific reference(s), allowlist says ${allowed}:\n${detail}`);
  }
}
for (const key of allow.keys()) if (!used.has(key)) err(`provider-leak-allowlist.txt: stale entry "${key}" (file not rendered)`);

if (errors.length) { console.error(errors.map(e => `check-rendered-skills: ${e}`).join('\n')); process.exit(1); }
console.log('check-rendered-skills: ok');
