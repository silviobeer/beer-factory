import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const factory = fileURLToPath(new URL('../skills/beerfac_factory/scripts/factory', import.meta.url));
const script = fileURLToPath(new URL('../skills/beerfac_4-dev/scripts/dev-next.mjs', import.meta.url));
const cwd = mkdtempSync(join(tmpdir(), 'dev-next-'));
const env = { HOME: cwd, PATH: process.env.PATH, FACTORY_ENV: '/dev/null' };
const id = 'PROJ-902-board';
const dir = join(cwd, 'specs', id);
const run = (args = [id], status = 0, extra = {}) => {
  const p = spawnSync(process.execPath, [script, ...args], { cwd, env: { ...env, ...extra }, encoding: 'utf8' });
  assert.equal(p.status, status, p.stderr + p.stdout);
  return JSON.parse(p.stdout);
};
const state = (verb, ...args) => execFileSync('bash', [factory, 'state', verb, '902', 'board', ...args], { cwd, env });
try {
  assert.match(run([], 64).error, /Usage/);
  assert.match(run(['PROJ-902'], 1).error, /full/);
  assert.match(run([id], 1, { FACTORY_DEV_ACTIVE: '1' }).error, /Nested/);
  mkdirSync(dir, { recursive: true });
  state('init');
  mkdirSync(join(dir, '1_concept'));
  mkdirSync(join(dir, '3-4_plan'));
  const arch = join(dir, '3-4_plan', 'PROJ-902-architecture.md');
  writeFileSync(arch, 'reviewed');
  const { action, digest } = run();
  assert.equal(action, 'checkpoint');
  mkdirSync(join(cwd, 'specs', 'PROJ-0902-other'));
  assert.match(run([id], 1).error, /ambiguous/);
  rmSync(join(cwd, 'specs', 'PROJ-0902-other'), { recursive: true });
  state('transition', 'CP1', 'running');
  const record = () => readFileSync(join(dir, 'state.json'), 'utf8');
  const original = record();
  assert.match(run([id], 1).error, /original version/);
  assert.equal(record(), original);
  const pin = action => state('set', '.dev', JSON.stringify({ version: 1, approval: digest, attempts: {}, action }));
  pin('checkpoint');
  assert.equal(run().action, 'checkpoint');
  state('transition', 'CP1', 'approved');
  pin('plan');
  writeFileSync(join(dir, '3-4_plan', 'dev.json'), '{}');
  assert.equal(run().action, 'plan');
  writeFileSync(arch, 'changed');
  assert.match(run([id], 1).error, /Stale/);
  writeFileSync(arch, 'reviewed');
  for (const [phase, actions] of Object.entries({
    P0: ['setup'], P5: ['implement', 'gate', 'integrate'], P6: ['validate'],
    P7: ['document'], P8: ['delivery', 'cleanup'],
  })) {
    state('transition', phase, 'running');
    for (const step of actions) {
      pin(step);
      assert.equal(run().action, step);
    }
    state('transition', phase, 'done');
    assert.equal(run().action, actions.at(-1));
  }
  state('transition', 'done', 'done');
  pin('done');
  assert.equal(run().action, 'done');
  console.log('dev-next: ok');
} finally { rmSync(cwd, { recursive: true, force: true }); }
