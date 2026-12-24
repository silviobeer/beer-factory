import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { realpathSync } from 'node:fs';
import os from 'node:os';
import { isAbsolute, relative, resolve, sep } from 'node:path';
import { fingerprint } from './dev-evidence.mjs';
import { browserEvidence } from './dev-browser.mjs';

export function execute(ac, cwd, lock) {
  return new Promise((resolveCommand, reject) => {
    const child = spawn('bash', ['-o', 'pipefail', '-c', ac.command], {
      cwd, detached: true, stdio: ['ignore', 'pipe', 'pipe'],
      env: { ...process.env, FACTORY_DEV_ACTIVE: '1' },
    });
    if (child.pid) (lock?.addWorker ? lock.addWorker(child.pid) : lock?.worker?.(child.pid));
    const chunks = [];
    let failure, size = 0;
    function abort(reason) {
      failure ??= reason;
      if (child.pid) {
        try { process.kill(-child.pid, 'SIGKILL'); }
        catch (e) { if (e.code !== 'ESRCH') failure = e.message; }
      }
      child.stdout.destroy();
      child.stderr.destroy();
    }
    const interrupt = () => abort('interrupted');
    const timer = setTimeout(() => abort('timeout'), ac.timeout * 1000);
    process.once('SIGTERM', interrupt);
    process.once('SIGINT', interrupt);
    // Keep diagnostics and credentials out of state. Only stdout carries the test report.
    child.stderr.resume();
    child.stdout.on('data', chunk => {
      size += chunk.length;
      if (size > 16 * 1024 * 1024) abort('report exceeds 16 MiB');
      else chunks.push(chunk);
    });
    child.on('error', e => { failure = e.message; });
    child.on('close', (exit, signal) => {
      clearTimeout(timer);
      if (child.pid) (lock?.removeWorker ? lock.removeWorker(child.pid) : lock?.worker?.(null));
      process.off('SIGTERM', interrupt);
      process.off('SIGINT', interrupt);
      if (failure || exit !== 0) reject(Error(failure || 'command exit ' + (signal || exit)));
      else resolveCommand(Buffer.concat(chunks));
    });
  });
}

function results(output) {
  const text = output.toString('utf8').trim();
  if (text.startsWith('{')) {
    const { tests } = JSON.parse(text);
    if (!Array.isArray(tests) || tests.some(test => !test || typeof test !== 'object' || typeof test.name !== 'string' || !test.name || test.status !== 'passed'))
      throw Error('Invalid, failed or skipped tests');
    return tests;
  }
  const lines = text.split(/\r?\n/);
  // A flat TAP stream must be complete. A suite heading or diagnostic is not a test.
  const plan = lines.filter(line => /^1\.\.\d+$/.test(line));
  const passed = lines.map(line => /^ok (\d+) - (.+)$/.exec(line)).filter(Boolean);
  if (!/^TAP version 1[34]$/.test(lines[0]) || plan.length !== 1 || plan[0] !== '1..' + passed.length ||
      passed.some((m, i) => Number(m[1]) !== i + 1) ||
      lines.some(line => /^\s*(?:not ok |Bail out!|# (?:fail|skipped|todo|cancelled) [1-9])|^\s+ok \d+|^ok .*#\s*(?:SKIP|TODO)\b/i.test(line)))
    throw Error('Incomplete, failed, skipped or unsupported test report');
  return passed.map(m => ({ name: m[2] }));
}

export async function gate(workspace, criteria, lock) {
  if (typeof workspace === 'string') workspace = { path: workspace };
  const root = realpathSync(workspace.path);
  function directory(cwd) {
    if (typeof cwd !== 'string' || !cwd.trim() || isAbsolute(cwd)) throw Error('Unsafe cwd');
    const working = realpathSync(resolve(root, cwd));
    const rel = relative(root, working);
    if (rel === '..' || rel.startsWith('..' + sep)) throw Error('Unsafe cwd');
    return working;
  }
  if (!Array.isArray(criteria) || !criteria.length) throw Error('No acceptance checks');
  const hash = fingerprint(workspace, criteria);
  // Validate every criterion contract upfront and compute the strictest timeout per (cwd, command)
  // so identical commands run once per gate pass while still enforcing every criterion's timeout.
  const prepared = [];
  const minTimeouts = new Map();
  for (const ac of criteria) {
    const { id, type, command, tests, cwd, timeout, proof } = ac;
    try {
      const browser = ['browser-live', 'browser-mocked'].includes(type);
      if ((!browser && (!['unit', 'integration', 'native'].includes(type) || proof !== undefined)) ||
          !Number.isInteger(timeout) || ac.timeout <= 0 || ac.timeout > 2147483 ||
          !Array.isArray(tests) || !tests.length || new Set(tests).size !== tests.length ||
          (ac.env !== undefined && !Array.isArray(ac.env)))
        throw Error('Invalid verification contract');
      const working = directory(cwd);
      for (const key of ac.env ?? []) if (!process.env[key]) throw Error('Missing required environment ' + key);
      const runKey = JSON.stringify([working, command]);
      minTimeouts.set(runKey, Math.min(minTimeouts.get(runKey) ?? timeout, timeout));
      prepared.push({ ac, browser, working, runKey });
    } catch (e) { throw Error(id + ': ' + e.message); }
  }
  // Group identical (cwd, command) executions once per gate pass with the strictest timeout.
  const groups = new Map();
  for (const item of prepared) {
    const existing = groups.get(item.runKey);
    if (!existing) {
      groups.set(item.runKey, {
        runKey: item.runKey,
        firstId: item.ac.id,
        command: item.ac.command,
        working: item.working,
        timeout: minTimeouts.get(item.runKey),
        unitOnly: item.ac.type === 'unit',
      });
    } else if (item.ac.type !== 'unit') {
      existing.unitOnly = false;
    }
  }
  const runs = new Map();
  const runGroup = async group => {
    const start = Date.now();
    try {
      const output = await execute({ command: group.command, timeout: group.timeout }, group.working, lock);
      runs.set(group.runKey, {
        actual: results(output),
        outputDigest: createHash('sha256').update(output).digest('hex'),
        durationMs: Date.now() - start,
        claimed: false,
      });
    } catch (e) { throw Error(group.firstId + ': ' + e.message); }
  };
  const unitGroups = [...groups.values()].filter(g => g.unitOnly);
  const serialGroups = [...groups.values()].filter(g => !g.unitOnly);
  const rawConc = Number(process.env.FACTORY_DEV_GATE_CONCURRENCY);
  const concurrency = Number.isInteger(rawConc) && rawConc > 0
    ? rawConc
    : Math.min(4, Math.max(2, os.cpus().length));
  if (unitGroups.length > 1 && concurrency > 1) {
    let cursor = 0;
    const workers = Array.from({ length: Math.min(concurrency, unitGroups.length) }, async () => {
      while (cursor < unitGroups.length) {
        const nextGroup = unitGroups[cursor++];
        await runGroup(nextGroup);
      }
    });
    await Promise.all(workers);
  } else {
    for (const group of unitGroups) await runGroup(group);
  }
  for (const group of serialGroups) await runGroup(group);

  const receipts = [];
  for (const { ac, browser, runKey } of prepared) {
    const { id, type, command, tests, cwd, timeout, proof } = ac;
    try {
      const run = runs.get(runKey);
      const durationMs = run.claimed ? 0 : run.durationMs;
      run.claimed = true;
      for (const name of tests) {
        const matches = run.actual.filter(test => test.name === name);
        if (matches.length !== 1) throw Error('Missing or ambiguous passing test: ' + name);
        if (browser) browserEvidence(ac, matches[0]);
      }
      receipts.push({ fingerprint: hash, id, type, command, tests, cwd, exit: 0, timeout, ...(proof && { proof }),
        durationMs, outputDigest: run.outputDigest });
    } catch (e) { throw Error(id + ': ' + e.message); }
  }
  return receipts;
}
