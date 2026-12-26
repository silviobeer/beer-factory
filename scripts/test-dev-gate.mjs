import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, rmSync, mkdirSync, symlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { gate } from '../skills/beerfac_4-dev/scripts/dev-gate.mjs';

process.env.FACTORY_ENV = '/dev/null';
const path = mkdtempSync(join(tmpdir(), 'factory-gate-'));
const check = { id: 'AC-1', type: 'unit', command: 'node --test example.test.mjs',
  tests: ['saves', 'rejects'], cwd: 'app', timeout: 10, env: [] };
const run = options => gate({ path }, [{ ...check, ...options }]);
try {
  process.env.HOME = path;
  const git = (...args) => execFileSync('git', args, { cwd: path });
  git('init', '-q');
  git('-c', 'user.name=Test', '-c', 'user.email=test@example.org', 'commit', '-q', '--allow-empty', '-m', 'initial');
  mkdirSync(join(path, 'app'));
  symlinkSync(tmpdir(), join(path, 'outside'));
  const fixture = suffix => writeFileSync(join(path, 'app/example.test.mjs'),
    "import test from 'node:test'; test('saves', () => {}); test" + suffix);
  fixture("('rejects', () => {});");
  const [receipt] = await run();
  assert.equal(receipt.exit, 0);
  assert.deepEqual(receipt.tests, check.tests);
  assert.match(receipt.outputDigest, /^[0-9a-f]{64}$/);
  await assert.rejects(run({ tests: ['save'] }), /Missing/);
  await assert.rejects(run({ cwd: 'outside' }), /Unsafe/);
  await assert.rejects(run({ env: ['FACTORY_TEST_ABSENT_X9'] }), /Missing/);
  await assert.rejects(run({ command: 'false | true' }), /exit/);
  await assert.rejects(run({ command: 'sleep 10', timeout: 1 }), /timeout/);
  fixture(".skip('rejects', () => {});");
  await assert.rejects(run(), /skipped/);
  fixture("('rejects', () => { throw Error(); });");
  await assert.rejects(run(), /exit/);
  const browser = { type: 'browser-live', proof: 'persistence', command: 'cat report.json', tests: ['save'] };
  const report = overrides => writeFileSync(join(path, 'app/report.json'), JSON.stringify({
    tests: [{ name: 'save', status: 'passed', mode: 'browser-live', proof: 'persistence', ...overrides }],
  }));
  report({ observations: { write: 'submitted', readBack: 'read in new session' } });
  await run(browser);
  await assert.rejects(run({ ...browser, type: 'browser-mocked' }), /mismatch/);
  report({ mode: 'browser-mocked' });
  await assert.rejects(run(browser), /mismatch/);
  report({ proof: 'journey', observations: { loaded: true } });
  await assert.rejects(run({ ...browser, proof: 'journey' }), /Missing/);
  report({ proof: 'journey', mode: 'browser-mocked', observations: { action: 'click', outcome: 'confirmed' } });
  await run({ ...browser, proof: 'journey', type: 'browser-mocked' });
  report({ status: 'skipped' });
  await assert.rejects(run(browser), /skipped/);
  for (const type of ['native', 'integration']) {
    report({});
    await run({ type, command: browser.command, tests: ['save'] });
  }
  // Criteria sharing the same (cwd, command) execute once per gate pass and still emit individual receipts.
  const counter = join(path, 'app/runs.count');
  const sharedCmd = 'echo x >> runs.count && node --test example.test.mjs';
  fixture("('rejects', () => {});");
  const pair = await gate({ path }, [
    { ...check, id: 'AC-1', command: sharedCmd, tests: ['saves'], timeout: 10 },
    { ...check, id: 'AC-2', command: sharedCmd, tests: ['rejects'], timeout: 30 },
  ]);
  assert.equal(pair.length, 2);
  assert.equal(pair[0].outputDigest, pair[1].outputDigest);
  assert.equal(pair[1].durationMs, 0);
  const { readFileSync } = await import('node:fs');
  assert.equal(readFileSync(counter, 'utf8').trim().split('\n').length, 1);
  // Strictest timeout in a deduplicated group is enforced.
  await assert.rejects(gate({ path }, [
    { ...check, id: 'AC-1', command: 'sleep 10', tests: ['saves'], timeout: 30 },
    { ...check, id: 'AC-2', command: 'sleep 10', tests: ['rejects'], timeout: 1 },
  ]), /timeout/);
  // Independent unit commands execute concurrently (deterministic barrier, immune to CPU load).
  const barrier = (me, peer) =>
    `touch ${me}.started && for i in $(seq 1 100); do [ -e ${peer}.started ] && break; sleep 0.05; done && [ -e ${peer}.started ] && node --test example.test.mjs`;
  const concurrent = await gate({ path }, [
    { ...check, id: 'AC-1', command: barrier('a', 'b'), tests: ['saves'], timeout: 10 },
    { ...check, id: 'AC-2', command: barrier('b', 'a'), tests: ['rejects'], timeout: 10 },
  ]);
  assert.equal(concurrent.length, 2);
  console.log('dev-gate: ok');
} finally { rmSync(path, { recursive: true, force: true }); }
