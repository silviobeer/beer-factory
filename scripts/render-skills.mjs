#!/usr/bin/env node
// Render the single skills/ source tree for one provider.
//
//   node scripts/render-skills.mjs <claude|codex|antigravity> <dest-dir> [--skills-home <path>] [--src <dir>]
//
// - Tokens: @SKILLS_HOME@ -> ~/.claude/skills, ~/.agents/skills or ~/.gemini/config/skills (or
//   --skills-home, which the installer sets to the folder it really installs into),
//   @PROVIDER@ -> <provider>, @AGENT@ -> Claude | Codex | Antigravity. Any other @UPPER_CASE@
//   token is an error (a typo would otherwise ship unreplaced).
// - Markdown blocks between `<!-- only:<provider>[,<provider>...] -->` and `<!-- /only -->`
//   (each on its own line) are kept, without the marker lines, for every provider listed
//   (e.g. `<!-- only:codex,antigravity -->`) and dropped for the others.
// - Files listed for another provider in skills/provider-only.txt are not rendered.
// - The destination is replaced, not merged: a folder made by an earlier render is emptied first
//   (it carries a `.render-skills` marker), so no stale file survives. A non-empty folder without
//   the marker is refused and left alone.
// The source tree itself is never installed as is. --src is for tests.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const PROVIDERS = { claude: 'Claude', codex: 'Codex', antigravity: 'Antigravity' };
// Where each provider discovers user-level skills (Codex, Antigravity: the folder its docs list).
const DEFAULT_SKILLS_HOME = { claude: '~/.claude/skills', codex: '~/.agents/skills', antigravity: '~/.gemini/config/skills' };
const usage = 'usage: render-skills.mjs <claude|codex|antigravity> <dest-dir> [--skills-home <path>] [--src <dir>]';
const args = process.argv.slice(2);
const positional = [];
const opts = {};
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--skills-home' || args[i] === '--src') {
    if (i + 1 >= args.length) { console.error(usage); process.exit(2); }
    opts[args[i].slice(2)] = args[++i];
  } else positional.push(args[i]);
}
const [provider, dest] = positional;
if (!PROVIDERS[provider] || !dest || positional.length !== 2) {
  console.error(usage);
  process.exit(2);
}

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = opts.src ? path.resolve(opts.src) : path.join(root, 'skills');
const manifest = 'provider-only.txt';

// provider-only.txt: "<provider> <path relative to skills/>", # comments allowed
const skip = new Set();
for (const raw of fs.readFileSync(path.join(src, manifest), 'utf8').split('\n')) {
  const line = raw.replace(/#.*/, '').trim();
  if (!line) continue;
  const [owner, rel] = line.split(/\s+/);
  if (!PROVIDERS[owner] || !rel) throw new Error(`${manifest}: bad line "${raw}"`);
  if (!fs.existsSync(path.join(src, rel))) throw new Error(`${manifest}: missing ${rel}`);
  if (owner !== provider) skip.add(rel);
}

const TOKEN = /@(SKILLS_HOME|PROVIDER|AGENT)@/g;
const values = { SKILLS_HOME: opts['skills-home'] || DEFAULT_SKILLS_HOME[provider], PROVIDER: provider, AGENT: PROVIDERS[provider] };
const STRAY = /@[A-Z][A-Z_]{2,}@/;

function renderMarkdown(text, rel) {
  const out = [];
  let only = null;
  text.split(/(?<=\n)/).forEach((line, i) => {
    const open = line.match(/^<!-- only:([^>]*?) -->\r?\n?$/);
    if (open) {
      if (only) throw new Error(`${rel}:${i + 1}: nested only block`);
      const names = open[1].split(',');
      for (const name of names) {
        if (!name) throw new Error(`${rel}:${i + 1}: empty provider in only:${open[1]}`);
        if (!PROVIDERS[name]) throw new Error(`${rel}:${i + 1}: unknown provider "${name}"`);
      }
      if (new Set(names).size !== names.length) throw new Error(`${rel}:${i + 1}: duplicate provider in only:${open[1]}`);
      only = new Set(names);
      return;
    }
    if (/^<!-- \/only -->\r?\n?$/.test(line)) {
      if (!only) throw new Error(`${rel}:${i + 1}: stray /only`);
      only = null;
      return;
    }
    if (only === null || only.has(provider)) out.push(line);
  });
  if (only) throw new Error(`${rel}: unclosed only block`);
  // Keep default ~/ paths expandable. Quote custom paths as one Bash word in
  // dispatcher examples, leaving ordinary path references untouched.
  const home = values.SKILLS_HOME;
  const markdown = out.join('');
  if (/^(?:~\/)?[\w./-]+$/.test(home)) return markdown;
  const quoted = "'" + (home + '/beerfac_factory/scripts/factory').replaceAll("'", "'\\''") + "'";
  return markdown.replace(/(\bbash |\b\w+=)@SKILLS_HOME@\/beerfac_factory\/scripts\/factory\b/g,
    (_, prefix) => prefix + quoted);
}

function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const abs = path.join(dir, entry.name);
    const rel = path.relative(src, abs);
    if (entry.isDirectory()) { walk(abs); continue; }
    if (rel === manifest || skip.has(rel)) continue;
    const target = path.join(dest, rel);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    const buf = fs.readFileSync(abs);
    let text = buf.toString('utf8');
    if (!buf.equals(Buffer.from(text, 'utf8'))) { fs.copyFileSync(abs, target); continue; } // binary
    if (rel.endsWith('.md')) text = renderMarkdown(text, rel);
    text = text.replace(TOKEN, (_, k) => values[k]);
    const stray = text.match(STRAY);
    if (stray) throw new Error(`${rel}: unknown token ${stray[0]} (known: @SKILLS_HOME@, @PROVIDER@, @AGENT@)`);
    fs.writeFileSync(target, text);
    fs.chmodSync(target, fs.statSync(abs).mode);
  }
}

const MARKER = '.render-skills';
fs.mkdirSync(dest, { recursive: true });
const present = fs.readdirSync(dest);
if (present.length && !present.includes(MARKER)) {
  throw new Error(`${dest} is not empty and was not made by render-skills.mjs; refusing to clear it`);
}
for (const entry of present) if (entry !== MARKER) fs.rmSync(path.join(dest, entry), { recursive: true, force: true });
fs.writeFileSync(path.join(dest, MARKER), 'made by scripts/render-skills.mjs; emptied and re-rendered on every run\n');
walk(src);
