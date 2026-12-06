// renderedRoot(): a directory holding <provider>/skills for claude, codex and antigravity, rendered
// as the installers would (scripts/render-skills.mjs). Reuses FACTORY_RENDERED from
// validate.sh; otherwise renders once per process into a temp dir.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const PROVIDERS = ['claude', 'codex', 'antigravity'];
let cached;

export function renderedRoot() {
  if (cached) return cached;
  const shared = process.env.FACTORY_RENDERED;
  if (shared && PROVIDERS.every(p => fs.existsSync(path.join(shared, p, 'skills')))) return (cached = shared);
  cached = fs.mkdtempSync(path.join(os.tmpdir(), 'skills-rendered-'));
  for (const p of PROVIDERS) {
    execFileSync('node', [path.join(repo, 'scripts', 'render-skills.mjs'), p, path.join(cached, p, 'skills')], { stdio: 'inherit' });
  }
  return cached;
}
