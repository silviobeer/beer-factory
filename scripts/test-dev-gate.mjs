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
  console.log('dev-gate: ok');
} finally { rmSync(path, { recursive: true, force: true }); }
