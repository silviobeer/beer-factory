#!/usr/bin/env node
// Read-only routing. The supervisor holds the lease and validates inputs before approval.
import { createHash } from 'node:crypto';
import { lstatSync, readFileSync, readdirSync, realpathSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { projectsRoot } from './projects-root.mjs';

const phases = new Map([
  ['checkpoint', 'CP1'], ['plan', 'CP1'], ['setup', 'P0'],
  ['implement', 'P5'], ['gate', 'P5'], ['integrate', 'P5'],
  ['validate', 'P6'], ['document', 'P7'], ['delivery', 'P8'],
  ['cleanup', 'P8'], ['done', 'done'],
]);

function inputs(dir, state) {
  const hash = createHash('sha256');
  hash.update(JSON.stringify([state.proj, state.theme, state.depends_on ?? []]));
  function visit(relative) {
    const path = join(dir, relative);
    const stat = lstatSync(path, { throwIfNoEntry: false });
    if (!stat) return;
    if (stat.isDirectory()) {
      for (const child of readdirSync(path).sort()) {
        if (['logs', 'findings.json', '.findings.lock', 'node_modules', '.git'].includes(child)) continue;
        visit(join(relative, child));
      }
    } else if (stat.isFile()) {
      hash.update(JSON.stringify([relative, createHash('sha256').update(readFileSync(path)).digest('hex')]));
    } else throw new Error('Unsupported input or symlink: ' + path);
  }
  for (const name of readdirSync(dir).sort()) {
    if (/^(0_context|1[a-z]?_.+|2_PRDs)$/.test(name)) visit(name);
  }
  // Writing plans, gate configuration or receipts must never invalidate CP1.
  if (lstatSync(join(dir, '3-4_plan'), { throwIfNoEntry: false })?.isSymbolicLink()) throw new Error('Symlinked plan directory refused');
  for (const suffix of ['architecture', 'migration-design']) {
    visit(join('3-4_plan', state.proj + '-' + suffix + '.md'));
  }
  return hash.digest('hex');
}

export function next(project) {
  if (process.env.FACTORY_DEV_ACTIVE) throw new Error('Nested development supervisor refused');
  const match = /^PROJ-([0-9]+)-([a-zA-Z0-9]+(?:[-_][a-zA-Z0-9]+)*)$/.exec(project);
  if (!match) throw new Error('Specify the full PROJ-<X>-<theme> identifier');
  let root;
  try { root = realpathSync(projectsRoot()); }
  catch (error) {
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR') throw new Error('Missing or ambiguous project: ' + project);
    throw error;
  }
  const candidates = readdirSync(root, { withFileTypes: true }).filter(entry => {
    const id = /^PROJ-(\d+)-/.exec(entry.name)?.[1];
    return id && BigInt(id) === BigInt(match[1]) && (entry.isDirectory() || entry.isSymbolicLink());
  });
  if (candidates.length !== 1 || candidates[0].name !== project || !candidates[0].isDirectory())
    throw new Error('Missing or ambiguous project: ' + project);
  const dir = join(root, project);
  const file = join(dir, 'state.json');
  if (!lstatSync(file).isFile()) throw new Error('Expected regular state.json');
  const state = JSON.parse(readFileSync(file, 'utf8'));
  const { phase, status, dev, lifecycle } = state;
  if (state.proj !== 'PROJ-' + match[1] || state.theme !== match[2]) throw new Error('Project identity mismatch');
  if (lifecycle === 'dropped') throw new Error('Project dropped');
  const result = action => ({ action, project, dir, digest: inputs(dir, state) });
  if (phase === 'done' && status === 'done' && (!Object.hasOwn(state, 'dev') ||
      (dev?.version === 1 && dev.action === 'done'))) return result('done');
  if (lifecycle === 'shipped') throw new Error('Already shipped without a completed run record');
  if (!Object.hasOwn(state, 'dev')) {
    if (phase === 'CP1' && status === 'pending' && !state.history?.length &&
        !state.lanes?.length && !state.worktree && !Object.keys(state.waves ?? {}).length &&
        !state.steps?.['4'] && lifecycle !== 'building') return result('checkpoint');
    throw new Error('Active legacy run. Finish it with the original version in its original checkout. Records unchanged.');
  }
  if (dev?.version !== 1 || !phases.has(dev.action) || phases.get(dev.action) !== phase)
    throw new Error('Incompatible development record or phase. Restore the original version.');
  if (status === 'blocked') throw new Error(state.stops?.at(-1)?.reason || 'Run blocked');
  const allowed = dev.action === 'plan' ? ['approved'] : dev.action === 'checkpoint' ? ['running', 'pending'] : ['running', 'done'];
  if (!allowed.includes(status) || phase === 'done') throw new Error('Unexpected run status');
  const route = result(dev.action);
  if (dev.action !== 'checkpoint' && dev.approval !== route.digest)
    throw new Error('Stale approval. Restore reviewed inputs or return changed inputs to their owners for review.');
  return route;
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.length !== 3) {
    console.log(JSON.stringify({ error: 'Usage: factory dev next PROJ-<X>-<theme>' }));
    process.exitCode = 64;
  } else {
    try { console.log(JSON.stringify(next(process.argv[2]))); }
    catch (error) { console.log(JSON.stringify({ error: error.message })); process.exitCode = 1; }
  }
}
