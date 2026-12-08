#!/usr/bin/env node
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
process.env.FACTORY_LOG_STRICT = '1'; // a telemetry write that fails must fail the command here (in production it only warns)
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
const root = process.cwd(), temp = fs.mkdtempSync(path.join(os.tmpdir(), 'quality-'));
const shardArg = process.argv[2] === '--shard' ? process.argv[3] : '';
const runPart = name => !shardArg || shardArg === name;
if (shardArg && !['core', 'mutation', 'sonar'].includes(shardArg)) { console.error(`unknown shard: ${shardArg}`); process.exit(64); }
try {
  // Scripts are single-source and byte-identical across providers; run once (or one shard).
  for (const platform of ['shared']) {
    const cwd = path.join(temp, platform); fs.mkdirSync(cwd);
    const base = 'specs/PROJ-1-test', progress = `${base}/5_progress`;
    const write = (name, value) => fs.writeFileSync(path.join(cwd, name), value);
    const git = (...args) => execFileSync('git', args, { cwd, stdio: 'pipe' });
    const factory = path.join(root, 'skills/beerfac_factory/scripts/factory');
    const qualityScript = path.join(root, 'skills/beerfac_5_implementing/scripts/quality.mjs');
    let qualityEnv = process.env;
    const call = (...args) => spawnSync(process.execPath, [qualityScript, '1', 'test', ...args], { cwd, encoding: 'utf8', env: qualityEnv });
    const ok = (...args) => { const r = call(...args); assert.equal(r.status, 0, r.stderr); return r.stdout; };
    const bad = (...args) => { const r = call(...args); assert.notEqual(r.status, 0, r.stdout); return r.stderr; };
    fs.mkdirSync(path.join(cwd, `${base}/3-4_plan`), { recursive: true });
    fs.mkdirSync(path.join(cwd, progress), { recursive: true });
    const progressPath = path.join(cwd, progress, 'PROJ-1-progress.md'), progressText = () => fs.readFileSync(progressPath, 'utf8');
    write(`${progress}/PROJ-1-progress.md`, '# PROJ-1 Progress\n\n## US-1: story\n');
    const seal = () => spawnSync(process.execPath, [qualityScript, 'seal', '1', 'test'], { cwd, encoding: 'utf8', env: qualityEnv });
    // Real `sonar list issues` output (shortened): [0] MINOR/OPEN [1] MAJOR/OPEN [2] CRITICAL/OPEN [3] BLOCKER/OPEN (no line) [4] CRITICAL/CLOSED [5] MAJOR/RESOLVED.
    // issuesFile(moved) points the listed issues at the changed file source.txt; the rest stay in files this PROJ did not touch.
    const fixture = JSON.parse(fs.readFileSync(path.join(root, 'scripts/fixtures/sonar/list-issues.json'), 'utf8'));
    const issuesFile = (moved = [], edit = data => data, name = 'issues.json') => {
      const data = structuredClone(fixture);
      data.issues.forEach((issue, i) => { if (moved.includes(i)) issue.component = `${issue.project}:source.txt`; });
      write(`${progress}/${name}`, JSON.stringify(edit(data))); return `${progress}/${name}`;
    };
    const scan = (moved = []) => { ok('run', 'sonar'); ok('sonar-issues', issuesFile(moved)); };
    write('.gitignore', 'out/\ncoverage/\n.scannerwork/\n.env.local\nnode_modules/\n');
    write('source.txt', 'one');
    const config = {
      build_cmd: `mkdir -p out; echo build >> ${progress}/counter.log; echo output > out/build`, build_artifacts: ['out'],
      coverage_cmd: 'mkdir -p coverage; echo lcov > coverage/lcov.info; echo "Tests  2 passed (2)"', coverage_artifacts: ['coverage/lcov.info'],
      sonar_cmd: 'mkdir -p .scannerwork; echo ceTaskId=$(date +%s%N) > .scannerwork/report-task.txt',
      lint_cmd: 'true', phase_commands: [{ label: 'integration', phase: 'quality', command: 'echo "# tests 3"' }]
    };
    const saveConfig = () => write(`${base}/3-4_plan/wave-gate-config.json`, JSON.stringify(config)); saveConfig();
    git('init', '-q'); git('config', 'user.name', 'test'); git('config', 'user.email', 'test@example.invalid');
    const commit = () => { git('add', '.'); git('commit', '-qm', 'fixture'); }; commit();
    git('tag', 'proj-PROJ-1-base', execFileSync('git', ['rev-list', '--max-parents=0', 'HEAD'], { cwd, encoding: 'utf8' }).trim());
    const block = () => progressText().match(/<!-- quality-status:[\s\S]*?<!-- \/quality-status -->/)?.[0];
    const edited = (from, to) => { const text = progressText(); assert.ok(text.includes(from), from); write(`${progress}/PROJ-1-progress.md`, text.replace(from, to)); return text; };
    const restore = text => write(`${progress}/PROJ-1-progress.md`, text);
    // Records and the event stream (logs/events.jsonl, written by log.mjs only).
    const record = key => JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-${key}.json`), 'utf8'));
    const eventsFile = path.join(cwd, base, 'logs/events.jsonl');
    const events = type => fs.existsSync(eventsFile) ? fs.readFileSync(eventsFile, 'utf8').split('\n').filter(Boolean).map(line => JSON.parse(line)).filter(event => event.type === type) : [];
    const runs = key => events('quality.run').filter(event => event.data.key === key);
    const loops = kind => events('loop.closed').filter(event => event.data.kind === kind);
    const timed = (rec, { attempt, reused = false, measured = true }) => {
      assert.equal(rec.attempt, attempt); assert.equal(rec.reused, reused);
      assert.ok(Date.parse(rec.started_at) <= Date.parse(rec.ended_at), 'started_at precedes ended_at');
      if (measured) assert.ok(typeof rec.duration_seconds === 'number' && rec.duration_seconds >= 0); else assert.equal(rec.duration_seconds, null);
    };
    if (runPart('core')) {
    bad('check'); ok('run', 'build'); assert.match(ok('run', 'build'), /reused/);
    assert.equal(fs.readFileSync(path.join(cwd, `${progress}/counter.log`), 'utf8'), 'build\n');
    // Timing and attempt in the record; one quality.run per call (check is no run), the reuse included.
    timed(record('build'), { attempt: 1 });
    assert.equal(events('quality.run').length, 2, 'check emits nothing; run and reuse one event each');
    const [builtRun, reusedRun] = runs('build');
    assert.equal(builtRun.status, 'ok'); assert.equal(builtRun.data.stream, 'build'); assert.equal(builtRun.data.exit_code, 0); assert.equal(builtRun.data.attempt, 1);
    assert.equal(builtRun.refs.log, record('build').log, 'the raw log is referenced'); assert.ok(builtRun.duration_ms >= 0);
    assert.equal(reusedRun.status, 'reused'); assert.equal(reusedRun.data.reused, true); assert.equal(reusedRun.refs.log, record('build').log);
    // A wave's operational heartbeat path must not invalidate its recorded build.
    write(`${progress}/wave-build.log`, 'wave build passed\n');
    qualityEnv = { ...process.env, FACTORY_RESOURCE_HEARTBEAT_FILE: `${progress}/gate-heartbeat` };
    const waveInputs = ok('snapshot').trim();
    ok('record-build', `${progress}/wave-build.log`, git('rev-parse', 'HEAD').toString().trim(), waveInputs);
    qualityEnv = process.env;
    timed(record('build'), { attempt: 2, reused: true, measured: false }); // the wave gate's build: taken over, its duration unknown
    assert.deepEqual([runs('build').at(-1).data.action, runs('build').at(-1).refs.log], ['record-build', `${progress}/wave-build.log`]);
    assert.match(ok('run', 'build'), /reused/, 'quality must reuse the wave build without its heartbeat path');
    assert.equal(fs.readFileSync(path.join(cwd, `${progress}/counter.log`), 'utf8'), 'build\n');
    write('out/build', 'tampered'); assert.doesNotMatch(ok('run', 'build'), /reused/);
    fs.rmSync(path.join(cwd, 'out'), { recursive: true }); assert.doesNotMatch(ok('run', 'build'), /reused/);
    write('.env.local', 'SETTING=new'); assert.doesNotMatch(ok('run', 'build'), /reused/);
    bad('run', 'sonar'); // coverage must finish first
    assert.equal(runs('sonar').at(-1).status, 'failed', 'a refused run is logged too'); assert.ok(runs('sonar').at(-1).data.error);
    ok('run', 'coverage'); assert.match(ok('run', 'coverage'), /reused/);
    scan(); ok('run', 'lint'); ok('run', 'test:integration');
    write(`${progress}/review.md`, 'Reviewed integration; no P0/P1 findings.'); ok('review', `${progress}/review.md`);
    timed(record('review'), { attempt: 1 }); assert.equal(record('review').findings, undefined);
    // Optional review counts per axis and severity: whole numbers only, stored with the record and the event.
    assert.match(bad('review', `${progress}/review.md`, '--spec-p4', '1'), /usage: review REPORT/);
    assert.match(bad('review', `${progress}/review.md`, '--standards-p1', 'x'), /usage: review REPORT/);
    assert.match(bad('review', `${progress}/review.md`, '--spec-p0'), /usage: review REPORT/);
    assert.equal(record('review').attempt, 1, 'a refused review leaves the record alone'); assert.equal(runs('review').at(-1).status, 'failed');
    ok('review', `${progress}/review.md`, '--spec-p0', '0', '--spec-p2', '2', '--standards-p3', '1');
    assert.deepEqual(record('review').findings, { spec: { p0: 0, p2: 2 }, standards: { p3: 1 } }); assert.equal(record('review').attempt, 2);
    assert.deepEqual(runs('review').at(-1).data.findings, record('review').findings); assert.equal(runs('review').at(-1).refs.log, `${progress}/review.md`);
    assert.equal(runs('sonar-issues').at(-1).data.open_issues, 0); assert.equal(runs('test:integration').at(-1).data.stream, 'test.integration');
    ok('check');
    for (const row of ['Code Review | passed', 'Mutation | skipped (not configured)', 'Build | passed', 'Tests | passed', 'Lint | passed', 'SonarCloud | ran']) assert.match(block(), new RegExp(`\\| ${row.replace(/[()|]/g, '\\$&')} \\|`));
    assert.match(progressText(), /^## Quality Gate — PROJ-1$/m); assert.ok(progressText().startsWith('# PROJ-1 Progress\n\n## US-1: story\n'));
    const buildProof = JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-build.json`), 'utf8'));
    const savedLog = fs.readFileSync(path.join(cwd, buildProof.log));
    write(buildProof.log, 'tampered log'); bad('check'); write(buildProof.log, savedLog); ok('check');
    const proof = seal;
    // This fixture's .env.local is not sourced for direct helper calls.
    const sourceEnv = process.env.SETTING; process.env.SETTING = 'new';
    assert.notEqual(proof().status, 0, 'environment change must invalidate a rendered green block');
    if (sourceEnv === undefined) delete process.env.SETTING; else process.env.SETTING = sourceEnv;
    fs.rmSync(path.join(cwd, '.env.local')); // re-verify all commands with one environment
    ok('run', 'build'); ok('run', 'coverage'); scan(); ok('run', 'lint'); ok('run', 'test:integration'); ok('review', `${progress}/review.md`);
    assert.equal(proof().status, 0, proof().stderr);
    // Telemetry settings never invalidate evidence: logging off or another run id seals the same green result.
    const telemetry = spawnSync(process.execPath, [qualityScript, 'seal', '1', 'test'], { cwd, encoding: 'utf8', env: { ...qualityEnv, FACTORY_LOG: 'off', FACTORY_LOG_LOCK_TIMEOUT_MS: '50', FACTORY_RUN_ID: 'another-run' } });
    assert.equal(telemetry.status, 0, telemetry.stderr);
    // The seal closes the loops it can see (no mutation_cmd here): Sonar from the scan history, review/build/lint from the reviews.
    assert.deepEqual(JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-sonar-rounds.json`), 'utf8')).map(round => round.open), [0, 0], 'each scan notes its open count');
    assert.equal(loops('quality_mutation').length, 0);
    const sonarLoop = loops('quality_sonar'); assert.equal(sonarLoop.length, 1, 'a repeated seal on the same result closes nothing new');
    assert.deepEqual([sonarLoop[0].data.cap, sonarLoop[0].data.iterations_used, sonarLoop[0].data.outcome, sonarLoop[0].data.convergence], [4, 2, 'resolved', [0, 0]]);
    assert.equal(sonarLoop[0].refs.inputs, ok('snapshot').trim());
    assert.deepEqual([loops('quality_review_build_lint').length, loops('quality_review_build_lint')[0].data.outcome, loops('quality_review_build_lint')[0].data.cap], [1, 'resolved', 3]);
    ok('review', `${progress}/review.md`, '--spec-p2', '1', '--standards-p3', '2'); assert.equal(proof().status, 0, proof().stderr);
    const reviewLoop = loops('quality_review_build_lint').at(-1).data;
    assert.deepEqual([loops('quality_review_build_lint').length, reviewLoop.outcome, reviewLoop.deferred, reviewLoop.carried_forward, reviewLoop.convergence], [2, 'resolved_with_deferred', 3, 0, [0, 0, 0, 0]]);
    commit(); ok('check'); // committing operational evidence preserves code proof
    fs.mkdirSync(path.join(cwd, `${base}/logs`), { recursive: true }); write(`${base}/logs/events.jsonl`, '{}\n');
    ok('check'); commit(); ok('check'); // the event log (factory log) is telemetry, never code: neither dirty nor a code change
    write('source.txt', 'two'); bad('check'); assert.notEqual(proof().status, 0, 'stale evidence must fail the seal'); bad('run', 'build'); commit(); bad('check');
    assert.doesNotMatch(ok('run', 'build'), /reused/);
    config.phase_commands[0].command = 'echo no-tests'; saveConfig(); commit(); bad('run', 'test:integration');
    config.coverage_cmd = 'exit 7'; saveConfig(); commit(); bad('run', 'coverage'); bad('run', 'sonar');
    config.coverage_cmd = 'mkdir -p coverage; echo lcov > coverage/lcov.info; echo "# tests 2"';
    config.sonar_cmd = 'true'; saveConfig(); commit(); ok('run', 'coverage'); bad('run', 'sonar');
    fs.mkdirSync(path.join(cwd, 'scripts'));
    fs.copyFileSync(path.join(root, 'skills/beerfac_5_implementing/scripts/worktree.sh'), path.join(cwd, 'scripts/worktree.sh'));
    fs.copyFileSync(path.join(root, 'skills/beerfac_5_implementing/scripts/compat.sh'), path.join(cwd, 'scripts/compat.sh'));
    config.auth_budget = { preflight_cmd: 'true' };
    config.phase_commands = [{ label: 'auth', phase: 'quality', auth_consuming: true, command: `(test -e /dev/fd/8 || test -d "$(git rev-parse --git-common-dir)/factory-shared-resources.lock.d") && echo called >> ${progress}/auth-calls.log && echo "# tests 1"` }];
    saveConfig(); commit(); ok('run', 'test:auth');
    config.auth_budget.preflight_cmd = 'exit 75'; saveConfig(); commit(); bad('run', 'test:auth');
    assert.equal(fs.readFileSync(path.join(cwd, `${progress}/auth-calls.log`), 'utf8'), 'called\n');
    config.build_cmd = 'exit 8'; saveConfig(); commit(); bad('run', 'build');
    const failedBuild = JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-build.json`), 'utf8')); assert.equal(failedBuild.rc, 8);
    }

    if (runPart('mutation')) {
    // Mutation hardening: positive control, env handoff, survivors, proof status agreement, staleness.
    delete config.build_artifacts; delete config.coverage_artifacts; delete config.coverage_cmd; delete config.auth_budget;
    Object.assign(config, { build_cmd: 'true', sonar_cmd: 'mkdir -p .scannerwork; echo ceTaskId=$(date +%s%N) > .scannerwork/report-task.txt', phase_commands: [] });
    write('source.txt', 'two'); saveConfig(); commit();
    write(`${progress}/review.md`, 'Reviewed integration; no P0/P1 findings.');
    assert.match(bad('run', 'mutation'), /missing command for mutation/);
    config.mutation_cmd = 'echo analysed everything'; saveConfig(); commit();
    bad('run', 'mutation'); bad('check'); // exit 0 without a mutant count is a silent no-op
    config.mutation_cmd = `echo "base=$BASE_SHA"; while IFS= read -r -d '' file; do printf 'file:%s\\n' "$file"; done < "$CHANGED_FILES_FILE"; echo "Mutants: 5"`; saveConfig(); commit();
    ok('run', 'mutation');
    const mutationRecord = () => JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-mutation.json`), 'utf8'));
    assert.equal(mutationRecord().mutants, 5); assert.equal(mutationRecord().selected, undefined);
    const mutationLog = fs.readFileSync(path.join(cwd, mutationRecord().log), 'utf8');
    assert.match(mutationLog, /base=[0-9a-f]{40}/); assert.match(mutationLog, /source\.txt/);
    ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`); ok('check');
    ok('check'); assert.match(block(), /\| Mutation \| ran \|/); assert.equal(seal().status, 0, seal().stderr);
    timed(record('mutation'), { attempt: 2 }); // the run without a mutant count was attempt 1
    const mutationLoops = loops('quality_mutation').length, firstPass = loops('quality_mutation').at(-1).data;
    assert.deepEqual([firstPass.outcome, firstPass.iterations_used, firstPass.convergence, firstPass.first_pass], ['first_pass', 1, [0], true], 'a run without mutants is no round');
    const rendered = progressText();
    edited('| Mutation | ran |', '| Mutation | skipped (not configured) |'); assert.match(seal().stderr, /or edited/); restore(rendered);
    edited('| Mutation | ran |', '| Mutation | pending |'); assert.notEqual(seal().status, 0); restore(rendered);
    edited('| Mutation | ran |', '| Mutation | ran (3 survivors carried forward) |'); assert.match(seal().stderr, /or edited/); restore(rendered);
    write(`${progress}/PROJ-1-progress.md`, rendered.replace(block(), '')); assert.notEqual(seal().status, 0, 'a deleted block must fail'); restore(rendered);
    // The block counts only once and only inside the Quality Gate section.
    const bare = rendered.replace(block(), ''), heading = '## Quality Gate — PROJ-1';
    restore(`${block()}\n\n${bare}`); assert.match(seal().stderr, /outside the section/, 'block before the section'); restore(rendered);
    restore(`${bare}\n## Variant Notes\n${block()}\n`); assert.notEqual(seal().status, 0, 'block in a later section'); restore(rendered);
    restore(rendered.replace(block(), `${block()}\n\n${block()}`)); assert.match(seal().stderr, /duplicated/); restore(rendered);
    restore(rendered.replace(heading, '## Quality Results')); assert.match(seal().stderr, /section missing/); restore(rendered);
    // A refresh pulls a stray copy back into the section and drops duplicates.
    restore(`${block()}\n\n${rendered.replace(block(), `${block()}\n\n${block()}`)}`); ok('check');
    assert.equal(progressText().match(/<!-- quality-status:/g).length, 1); assert.equal(seal().status, 0, seal().stderr);
    restore(rendered);
    assert.equal(seal().status, 0, seal().stderr);
    assert.equal(loops('quality_mutation').length, mutationLoops, 'failed seals and a repeated seal close nothing new');
    // Only exit 1 means survivors; a crash or timeout with a printed count is a failed run.
    config.mutation_cmd = 'echo "Mutants: 5"; exit 2'; saveConfig(); commit();
    bad('run', 'mutation'); bad('check');
    // The recorded base tag is part of the evidence: moving it makes the scope differ.
    config.mutation_cmd = 'echo "Mutants: 5"'; saveConfig(); commit(); ok('run', 'mutation');
    ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`); ok('check');
    const baseTag = execFileSync('git', ['rev-parse', 'proj-PROJ-1-base'], { cwd, encoding: 'utf8' }).trim();
    git('tag', '-f', 'proj-PROJ-1-base', 'HEAD'); assert.match(bad('check'), /base tag moved/);
    git('tag', '-f', 'proj-PROJ-1-base', baseTag); ok('check');
    // Survivors: exit 1 needs a printed "Survivors: N" with N > 0; the status says so and the progress notes must carry a bullet.
    const rerun = () => { ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`); };
    config.mutation_cmd = 'echo "2 mutants survived"; echo "Mutants: 5"; exit 1'; saveConfig(); commit();
    assert.match(bad('run', 'mutation'), /without a "Survivors: N" line/); assert.equal(mutationRecord().rc, 1); rerun(); bad('check');
    config.mutation_cmd = 'echo "Mutants: 5"; echo "Survivors: 0"; exit 1'; saveConfig(); commit();
    bad('run', 'mutation'); rerun(); bad('check');
    config.mutation_cmd = 'echo "Mutants: 5"; echo "Survivors: 2"; exit 1'; saveConfig(); commit();
    assert.match(bad('run', 'mutation'), /surviving mutants/); assert.equal(mutationRecord().rc, 1); assert.equal(mutationRecord().survivors, 2);
    assert.deepEqual([runs('mutation').at(-1).status, runs('mutation').at(-1).data.exit_code, runs('mutation').at(-1).data.mutants, runs('mutation').at(-1).data.survivors], ['failed', 1, 5, 2]);
    rerun(); ok('check');
    assert.match(block(), /\| Mutation \| ran \(2 survivors carried forward\) \|/);
    const section = '### Carried Forward (Mutation, 3 tests-only rounds exhausted)';
    assert.match(seal().stderr, /Carried Forward \(Mutation/, 'no section');
    const unnoted = progressText();
    restore(`${unnoted}\n${section}\n\nprose without a bullet\n`); assert.match(seal().stderr, /Carried Forward \(Mutation/, 'section without a bullet');
    restore(`${unnoted}\n- bullet outside the section\n\n${section}\n\n## Next\n- bullet after the section\n`); assert.notEqual(seal().status, 0, 'a bullet after the next heading does not count');
    restore(`${unnoted}\n${section}\n\n- source.txt: 2 mutants survived, see the mutation log\n`); assert.equal(seal().status, 0, seal().stderr);
    // Convergence: survivors per valid mutation run (exit 0 counts 0; a crash, a missing or zero Survivors line is no round).
    const survivorLoop = loops('quality_mutation').at(-1);
    assert.deepEqual([survivorLoop.status, survivorLoop.data.outcome, survivorLoop.data.carried_forward, survivorLoop.data.convergence, survivorLoop.data.cap],
      ['carried_forward', 'carried_forward', 2, [0, 0, 2], 4]);
    const survivors = progressText();
    edited('| Mutation | ran (2 survivors carried forward) |', '| Mutation | ran |'); assert.match(seal().stderr, /or edited/); restore(survivors);
    // A later commit (e.g. a Sonar fix) makes mutation evidence stale until it is rerun.
    write('source.txt', 'three'); commit(); bad('check'); assert.notEqual(seal().status, 0);
    // Unconfigured: the block says skipped; claiming a run does not pass.
    delete config.mutation_cmd; saveConfig(); commit();
    ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`); ok('check');
    assert.match(block(), /\| Mutation \| skipped \(not configured\) \|/); assert.equal(seal().status, 0, seal().stderr);
    const unconfigured = progressText();
    edited('| Mutation | skipped (not configured) |', '| Mutation | ran |'); assert.notEqual(seal().status, 0); restore(unconfigured);
    }

    if (runPart('sonar')) {
    // Sonar issues: the saved `sonar list issues` output is bound to the current scan; carrying issues forward needs the history and the notes.
    delete config.build_artifacts; delete config.coverage_artifacts; delete config.coverage_cmd; delete config.auth_budget; delete config.mutation_cmd;
    Object.assign(config, { build_cmd: 'true', sonar_cmd: 'mkdir -p .scannerwork; echo ceTaskId=$(date +%s%N) > .scannerwork/report-task.txt', phase_commands: [] });
    saveConfig(); commit();
    write(`${progress}/review.md`, 'Reviewed integration; no P0/P1 findings.');
    const issuesPath = path.join(cwd, `${progress}/quality-sonar-issues.json`), roundsPath = path.join(cwd, `${progress}/quality-sonar-rounds.json`);
    const scans = () => JSON.parse(fs.readFileSync(roundsPath, 'utf8')).length;
    write('issues-outside.json', JSON.stringify(fixture)); commit(); ok('run', 'build'); ok('run', 'lint'); ok('review', `${progress}/review.md`);
    scan(); const before = scans(); ok('run', 'sonar'); assert.equal(scans(), before + 1, 'a successful scan is appended to the history');
    assert.match(bad('check'), /sonar-issues: recorded for a different scan/); assert.notEqual(seal().status, 0, 'a new scan without recorded issues must not seal');
    fs.rmSync(issuesPath); assert.match(bad('check'), /quality-sonar-issues/); assert.notEqual(seal().status, 0, 'no issues record');
    assert.match(bad('sonar-issues', `${progress}/missing.json`), /ENOENT/);
    assert.match(bad('sonar-issues', issuesFile([], data => { data.paging.total = 7; return data; })), /incomplete \(6 of 7\)/);
    assert.match(bad('sonar-issues', issuesFile([], () => ({ error: 'x' }))), /not the output of sonar list issues/);
    assert.match(bad('sonar-issues', 'issues-outside.json'), /usage: sonar-issues/);
    assert.match(bad('sonar-issues', `${progress}/../issues-outside.json`), /usage: sonar-issues/);
    assert.match(bad('sonar-issues', issuesFile([], data => { data.issues.push(data.issues[0]); data.paging.total += 1; return data; })), /duplicates/);
    // A symlink under 5_progress must not smuggle in a file (or a directory) from outside.
    fs.symlinkSync(path.join(cwd, 'issues-outside.json'), path.join(cwd, progress, 'link.json'));
    assert.match(bad('sonar-issues', `${progress}/link.json`), /symlink/);
    fs.symlinkSync(cwd, path.join(cwd, progress, 'linkdir')); assert.match(bad('sonar-issues', `${progress}/linkdir/issues-outside.json`), /symlink/);
    assert.ok(!fs.existsSync(issuesPath), 'a rejected file leaves no record');
    ok('sonar-issues', issuesFile()); ok('check'); assert.equal(seal().status, 0, seal().stderr); // none of the real issues is in a changed file
    // A list saved before the current scan is not evidence for it, even though the file itself is unchanged.
    const stale = issuesFile([], data => data, 'stale.json'); ok('run', 'sonar'); assert.match(bad('sonar-issues', stale), /older than the current scan/);
    ok('sonar-issues', issuesFile()); ok('check');
    // The recorded base tag is part of the issues evidence: moving it changes which files count as changed.
    const tagged = execFileSync('git', ['rev-parse', 'proj-PROJ-1-base'], { cwd, encoding: 'utf8' }).trim();
    git('tag', '-f', 'proj-PROJ-1-base', 'HEAD'); assert.match(bad('check'), /sonar-issues: base tag moved/);
    git('tag', '-f', 'proj-PROJ-1-base', tagged); ok('check');
    // Issues recorded for an earlier head: a code change plus a fresh scan does not carry the old list over.
    write('source.txt', 'four'); commit(); ok('run', 'build'); ok('run', 'lint'); ok('review', `${progress}/review.md`); ok('run', 'sonar');
    assert.match(bad('check'), /sonar-issues: stale or failed evidence/); assert.notEqual(seal().status, 0);
    ok('sonar-issues', issuesFile([0, 4, 5])); // MINOR, CLOSED and RESOLVED are not blocking: still zero carried
    assert.match(ok('check'), /✓/); assert.match(block(), /\| SonarCloud \| ran \|/); assert.equal(seal().status, 0, seal().stderr);
    // Paths with leading whitespace or characters git would quote still count as changed.
    const odd = ' größe "x".txt'; write(odd, 'x'); commit(); ok('run', 'build'); ok('run', 'lint'); ok('review', `${progress}/review.md`); ok('run', 'sonar');
    ok('sonar-issues', issuesFile([], data => { data.issues[1].component = `${data.issues[1].project}:${odd}`; return data; }));
    assert.deepEqual(JSON.parse(fs.readFileSync(issuesPath, 'utf8')).open.map(issue => issue.file), [odd]);
    // Open BLOCKER/CRITICAL/MAJOR in changed files: three of the six real issues.
    fs.rmSync(roundsPath); scan([0, 1, 2, 3, 4, 5]);
    const open = JSON.parse(fs.readFileSync(issuesPath, 'utf8')).open; assert.deepEqual(open.map(issue => issue.severity), ['MAJOR', 'CRITICAL', 'BLOCKER']);
    assert.equal(open[2].line, null); assert.ok(open.every(issue => issue.file === 'source.txt'));
    assert.match(block(), /\| SonarCloud \| ran \(3 carried forward\) \|/); ok('check');
    const carried = '### Carried Forward (Sonar, 3 fix rounds exhausted)';
    assert.match(seal().stderr, /3 issue\(s\) open but 1 scan\(s\) recorded/, 'one scan is not three fix rounds');
    ok('run', 'sonar'); ok('sonar-issues', issuesFile([0, 1, 2, 3, 4, 5])); ok('run', 'sonar'); ok('sonar-issues', issuesFile([0, 1, 2, 3, 4, 5]));
    assert.match(seal().stderr, /3 issue\(s\) open but 3 scan\(s\) recorded/, 'three scans are still short');
    ok('run', 'sonar'); ok('sonar-issues', issuesFile([0, 1, 2, 3, 4, 5])); assert.equal(scans(), 4);
    assert.match(seal().stderr, new RegExp(`missing from "### Carried Forward \\(Sonar": ${open.map(issue => issue.key).join(', ')}`));
    const plain = progressText(), notes = keys => `${plain}\n${carried}\n\n${keys.map(key => `- ${key}: note`).join('\n')}\n`;
    restore(notes(open.slice(0, 2).map(issue => issue.key))); assert.match(seal().stderr, new RegExp(`missing from .*: ${open[2].key}\\n$`), 'one key missing');
    restore(notes(open.map(issue => `${issue.key}X`))); assert.match(seal().stderr, /missing from/, 'a longer key is not the key');
    restore(notes(open.map(issue => `X${issue.key}`))); assert.match(seal().stderr, /missing from/, "a longer key ending in the key is not the key");
    restore(`${plain}\n## Notes\n${open.map(issue => `- ${issue.key}`).join('\n')}\n\n${carried}\n\n- nothing here\n`); assert.notEqual(seal().status, 0, 'keys outside the section do not count');
    restore(notes(open.map(issue => issue.key))); assert.equal(seal().status, 0, seal().stderr);
    const carriedLoop = loops('quality_sonar').at(-1);
    assert.deepEqual([carriedLoop.status, carriedLoop.data.outcome, carriedLoop.data.iterations_used, carriedLoop.data.convergence, carriedLoop.data.carried_forward, carriedLoop.data.cap_hit],
      ['carried_forward', 'carried_forward', 4, [3, 3, 3, 3], 3, true]);
    assert.deepEqual(carriedLoop.data.leftover_items.map(item => [item.bucket, item.id, item.severity]), open.map(issue => ['carried_forward', issue.key, issue.severity]));
    // Zero open issues after a single scan seal without notes.
    restore(plain); fs.rmSync(roundsPath); scan(); ok('check'); assert.equal(scans(), 1); assert.match(block(), /\| SonarCloud \| ran \|/); assert.equal(seal().status, 0, seal().stderr);

    // The seal runs in a plain environment but the commands ran with .env.local sourced: the seal loads it the same way.
    write('.env.local', '# comment\nA_KEY="quoted value"\nB_KEY=\'single\'\nBARE\n');
    const sourced = (...args) => { const r = spawnSync('bash', ['-c', 'source "$1"; shift; exec "$@"', '_', path.join(root, 'skills/beerfac_5_implementing/scripts/env-local.sh'), 'bash', factory, 'quality', '1', 'test', ...args], { cwd, encoding: 'utf8' }); assert.equal(r.status, 0, r.stderr); };
    sourced('run', 'build'); sourced('run', 'lint'); sourced('run', 'sonar'); sourced('sonar-issues', issuesFile()); sourced('review', `${progress}/review.md`); sourced('check');
    bad('check'); // a plain environment is a different environment ...
    assert.equal(seal().status, 0, seal().stderr); // ... which the seal reproduces from .env.local
    fs.rmSync(path.join(cwd, '.env.local'));
    ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`);

    // Sonar policy is checked independently of plan validation, including by the seal.
    // No host Sonar command may reach the gate (path_without, scripts/lib-portable.sh).
    const sonarFreePath = execFileSync('bash', ['-c', '. "$1"; shift; path_without "$@"', '_', path.join(root, 'scripts/lib-portable.sh'), path.join(temp, `path-${platform}`), 'sonar', 'sonar-scanner'], { encoding: 'utf8' }).trim();
    qualityEnv = { ...process.env, PATH: sonarFreePath };
    assert.notEqual(spawnSync('bash', ['-c', 'command -v sonar && command -v sonar-scanner'], { env: qualityEnv }).status, 0, 'fixture PATH must omit a Sonar CLI');
    ok('run', 'build'); ok('run', 'lint'); ok('review', `${progress}/review.md`);
    ok('skip-sonar', 'sonar CLI unavailable'); ok('check');
    assert.deepEqual([runs('sonar-skip').at(-1).status, runs('sonar-skip').at(-1).data.reason], ['skipped', 'sonar CLI unavailable']);
    const sonarLoops = loops('quality_sonar').length;
    assert.equal(seal().status, 0, seal().stderr);
    ok('skip-sonar', 'project not configured'); ok('check');
    assert.match(block(), /\| SonarCloud \| skipped \(project not configured\) \|/);
    assert.equal(seal().status, 0, seal().stderr);
    assert.equal(loops('quality_sonar').length, sonarLoops, 'a skipped Sonar closes no Sonar loop');
    for (const policy of ['required', 'configured', 'false-configured', 'malformed']) {
      delete config.sonar_required;
      if (policy === 'required') config.sonar_required = true;
      if (policy === 'false-configured') config.sonar_required = false;
      if (policy === 'malformed') config.sonar_required = 'false';
      if (policy.includes('configured')) write('sonar-project.properties', 'sonar.projectKey=fixture\n');
      saveConfig(); commit();
      const expected = policy === 'malformed' ? /sonar_required/ : /Sonar skip/;
      assert.match(bad('skip-sonar', 'project not configured'), expected, `${policy} must reject a project-not-configured skip`);
      assert.match(bad('skip-sonar', 'sonar CLI unavailable'), expected, `${policy} must reject a CLI-unavailable skip`);
      // Bring the previously valid skip record to the current inputs, so seal must
      // reject the policy itself rather than merely rejecting stale evidence.
      if (policy === 'malformed') {
        assert.match(seal().stderr, expected);
        for (const invalid of [null, 1]) {
          config.sonar_required = invalid; saveConfig();
          assert.match(bad('skip-sonar', 'project not configured'), /sonar_required/);
          assert.match(seal().stderr, /sonar_required/);
        }
        continue;
      }
      ok('run', 'build'); ok('run', 'lint'); ok('review', `${progress}/review.md`);
      const recordPath = path.join(cwd, `${progress}/quality-sonar-skip.json`);
      const record = JSON.parse(fs.readFileSync(recordPath, 'utf8'));
      record.head = git('rev-parse', 'HEAD').toString().trim();
      record.inputs = ok('snapshot').trim();
      for (const reason of ['project not configured', 'sonar CLI unavailable']) {
        record.reason = reason;
        fs.writeFileSync(recordPath, JSON.stringify(record));
        assert.match(seal().stderr, expected, `${policy}: ${reason} skip must not seal`);
      }
      if (policy.includes('configured')) fs.rmSync(path.join(cwd, 'sonar-project.properties'));
    }
    qualityEnv = process.env;
    delete config.sonar_required; saveConfig(); commit();
    ok('run', 'build'); ok('run', 'lint'); scan(); ok('review', `${progress}/review.md`);

    // Seal exits: 64 on usage, 1 without a progress file; check keeps existing progress prose and rewrites only its own block.
    assert.equal(spawnSync('bash', [factory, 'quality', 'seal'], { cwd, encoding: 'utf8' }).status, 64);
    ok('check'); const settled = progressText(); ok('check'); assert.equal(progressText(), settled, 'rendering twice changes nothing');
    fs.renameSync(progressPath, `${progressPath}.off`); const noProgress = seal(); assert.equal(noProgress.status, 1); assert.match(noProgress.stderr, /progress file missing/);
    ok('check'); assert.ok(!fs.existsSync(progressPath), 'a missing progress file is never created'); fs.renameSync(`${progressPath}.off`, progressPath);
    write(`${progress}/PROJ-1-progress.md`, `# P\n\n## Quality Gate — PROJ-1\n\n### Code Review\nSpec: 0 findings\n\n## Variant Notes\n- note\n`); ok('check');
    assert.match(progressText(), /## Quality Gate — PROJ-1\n\n<!-- quality-status:[\s\S]*<!-- \/quality-status -->\n\n### Code Review\nSpec: 0 findings\n\n## Variant Notes\n- note\n/);
    assert.equal(seal().status, 0, seal().stderr);
    // SC-10: standalone commands refuse infrastructure pressure before launching any child.
    config.resources = { test_workers: 0, wait_seconds: 0 };
    config.lint_cmd = `echo launched > ${progress}/resource-child`;
    saveConfig(); commit();
    const resourceRefused = call('run', 'lint');
    assert.equal(resourceRefused.status, 64, resourceRefused.stderr);
    assert.ok(!fs.existsSync(path.join(cwd, `${progress}/resource-child`)), 'resource refusal launched lint');
    const refusal = JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-lint.json`), 'utf8'));
    assert.equal(refusal.rc, 64); assert.equal(refusal.classification, 'infrastructure');
    config.resources = { min_available_mb: 1024, wait_seconds: 0 };
    saveConfig(); commit();
    const memoryFixture = path.join(temp, `${platform}-meminfo`);
    fs.writeFileSync(memoryFixture, 'MemAvailable: 100 kB\n');
    qualityEnv = { ...process.env, FACTORY_MEMINFO_FILE: memoryFixture, FACTORY_CGROUP_DIR: path.join(temp, 'no-cgroup'), FACTORY_RESOURCE_LOCK_DIR: path.join(temp, `${platform}-resources`) };
    const pressureRefused = call('run', 'lint');
    assert.equal(pressureRefused.status, 77, pressureRefused.stderr);
    assert.ok(!fs.existsSync(path.join(cwd, `${progress}/resource-child`)));
    assert.equal(JSON.parse(fs.readFileSync(path.join(cwd, `${progress}/quality-lint.json`), 'utf8')).rc, 77);
    qualityEnv = process.env;
    config.resources = { test_workers: 2, min_available_mb: 0, max_memory_psi_full_avg10: 100, wait_seconds: 0 };
    config.lint_cmd = `printf '%s' "$VITEST_MAX_WORKERS" > ${progress}/resource-workers`;
    saveConfig(); commit(); ok('run', 'lint');
    assert.equal(fs.readFileSync(path.join(cwd, `${progress}/resource-workers`), 'utf8'), '2');
    }
  }
  console.log(`quality evidence behavior tests${shardArg ? ` (${shardArg})` : ''}: PASS`);
} finally { fs.rmSync(temp, { recursive: true, force: true }); }
