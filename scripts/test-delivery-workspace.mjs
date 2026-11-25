#!/usr/bin/env node
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync, realpathSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { baselineApplicability, validateInventory, verifyInventory, probeAccess, remoteIdentity, inspectCheckout, discover, cloneOrReuse, ensureGitlabRemote, ensureGithubRemote, nextBaselineStep } from '../skills/beerfac_2e_handoff-refinement/scripts/workspace.mjs';
const root = realpathSync(mkdtempSync(join(tmpdir(), 'workspace-test-'))); // macOS: /var -> /private/var
const git = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const inventory = { schemaVersion: 1, mode: 'team', coordinationRepo: 'specs', repositories: [
  { key: 'specs', role: 'coordination', remote: 'https://git.example/team/specs', planned: false },
  { key: 'web', role: 'implementation', remote: 'https://git.example/team/web', planned: false, baseline: { status: 'accepted', commit: '1'.repeat(40), evidence: 'baseline-reviews/web.md' } },
  { key: 'api', role: 'implementation', remote: null, planned: true },
] };
try {
  assert.equal(remoteIdentity('git@git.example:team/specs.git'), 'https://git.example/team/specs');
  assert.equal(remoteIdentity('https://user:secret@git.example/team/specs.git?token=secret'), 'https://git.example/team/specs');
  validateInventory(inventory);
  for (const mutate of [x => x.repositories.push(x.repositories[0]), x => x.repositories[0].path = root, x => x.repositories[0].remote = 'https://user:secret@git.example/team/specs', x => x.repositories[1].baseline.commit = 'main', x => x.repositories[1].baseline.evidence = root, x => x.repositories[0].remote = null]) {
    const bad = structuredClone(inventory); mutate(bad); assert.throws(() => validateInventory(bad));
  }
  const offline = structuredClone(inventory); offline.mode = 'local-only'; offline.repositories[0].remote = null; validateInventory(offline);
  const bare = join(root, 'team.git'); git(root, 'init', '--bare', bare);
  const one = join(root, 'developer one');
  assert.equal(cloneOrReuse(bare, one).action, 'cloned');
  git(one, 'config', 'user.email', 'test@example.invalid'); git(one, 'config', 'user.name', 'Test');
  git(one, 'remote', 'add', 'team', 'git@git.example:team/specs.git');
  writeFileSync(join(one, 'delivery-workspace.json'), JSON.stringify(inventory));
  writeFileSync(join(one, 'README.md'), 'Team coordination\n');
  git(one, 'add', '.'); git(one, 'commit', '-m', 'Portable workspace'); git(one, 'push', 'origin', 'HEAD');
  mkdirSync(join(root, 'different layout'));
  const two = join(root, 'different layout', 'developer two'); cloneOrReuse(bare, two);
  git(two, 'config', 'user.email', 'test@example.invalid'); git(two, 'config', 'user.name', 'Test');
  git(two, 'remote', 'add', 'team', 'https://git.example/team/specs');
  assert.deepEqual(JSON.parse(readFileSync(join(two, 'delivery-workspace.json'))), inventory);
  assert(!readFileSync(join(two, 'delivery-workspace.json'), 'utf8').includes(root));
  writeFileSync(join(one, 'uncommitted'), 'preserve me');
  assert.equal(cloneOrReuse(bare, one).action, 'reused');
  assert.equal(readFileSync(join(one, 'uncommitted'), 'utf8'), 'preserve me');
  assert.equal(inspectCheckout(one).dirty, true);
  assert.equal(discover([one]).root, one);
  writeFileSync(join(one, 'delivery-workspace.json'), '{');
  assert.throws(() => discover([one]), /JSON|property/);
  writeFileSync(join(one, 'delivery-workspace.json'), JSON.stringify(inventory));
  assert.throws(() => discover([one, two]), /Ambiguous/);
  assert.equal(discover([join(root, 'absent')]).status, 'unidentified');
  // A prepared team inventory in a checkout that does not track the coordination remote is a draft, never a registered workspace.
  const draft = join(root, 'draft'); mkdirSync(draft); git(draft, 'init', '-q');
  writeFileSync(join(draft, 'delivery-workspace.json'), JSON.stringify(inventory));
  assert.equal(discover([draft]).status, 'draft');
  assert.equal(discover([draft, one]).root, one);
  const offlineDraft = structuredClone(offline); writeFileSync(join(draft, 'delivery-workspace.json'), JSON.stringify(offlineDraft));
  assert.equal(discover([draft]).status, 'present');
  // Schema validity is not remote existence; team readiness needs the coordination remote to answer.
  const reachable = (ok) => (bin, args) => { assert.deepEqual([bin, args[0], args[1]], ['git', 'ls-remote', '--']); if (!ok(args[2])) throw new Error('fatal: repository not found'); return ''; };
  let verified = verifyInventory(inventory, reachable(() => true));
  assert.deepEqual([verified.schemaValid, verified.remoteVerified, verified.teamReady], [true, true, true]);
  verified = verifyInventory(inventory, reachable(r => r.endsWith('/web')));
  assert.deepEqual([verified.remoteVerified, verified.teamReady, verified.remotes.find(r => r.key === 'web').ok], [false, false, true]);
  assert.match(verified.next, /draft/);
  assert.equal(verifyInventory(offline, reachable(() => true)).teamReady, false);
  assert.throws(() => verifyInventory({ ...inventory, mode: 'draft' }, reachable(() => true)));
  assert.equal(inspectCheckout(join(root, 'absent')).status, 'missing');
  assert.throws(() => cloneOrReuse('https://git.example/other/repo', one), /different remote/);
  assert.throws(() => cloneOrReuse(bare, root), /not the selected Git root/);
  const worktree = join(root, 'work tree'); git(one, 'worktree', 'add', '-b', 'intake-resume', worktree);
  assert.equal(inspectCheckout(worktree).root, worktree);
  assert(inspectCheckout(worktree).intakeBranches.includes('intake-resume'));

  // A non-ancestor seal can have equivalent docs; missing docs are a separate observation.
  const baselineRepo = join(root, 'baseline'); mkdirSync(baselineRepo); git(baselineRepo, 'init', '-q');
  git(baselineRepo, 'config', 'user.email', 'test@example.invalid'); git(baselineRepo, 'config', 'user.name', 'Test');
  writeFileSync(join(baselineRepo, 'seed'), 'seed'); git(baselineRepo, 'add', '.'); git(baselineRepo, 'commit', '-m', 'Root');
  const baselineRoot = git(baselineRepo, 'rev-parse', 'HEAD');
  mkdirSync(join(baselineRepo, 'docs'));
  for (const file of ['AGENTS.md', 'docs/PRODUCT.md', 'docs/ARCHITECTURE.md', 'docs/GUIDELINES.md', 'docs/security-baseline.md', 'docs/test-conventions.md']) writeFileSync(join(baselineRepo, file), 'Curated baseline');
  git(baselineRepo, 'add', '.'); git(baselineRepo, 'commit', '-m', 'Seal');
  const seal = git(baselineRepo, 'rev-parse', 'HEAD');
  assert.equal(baselineApplicability(baselineRepo, seal).ancestor, true);
  git(baselineRepo, 'reset', '--soft', baselineRoot); git(baselineRepo, 'commit', '-m', 'Equivalent divergent seal');
  let applicability = baselineApplicability(baselineRepo, seal);
  assert.deepEqual([applicability.ancestor, applicability.curatedFilesPresent, applicability.equivalent, applicability.remoteAcceptance.verified], [false, true, true, false]);
  git(baselineRepo, 'rm', 'docs/PRODUCT.md'); git(baselineRepo, 'commit', '-m', 'Missing baseline');
  applicability = baselineApplicability(baselineRepo, seal);
  assert.deepEqual([applicability.ancestor, applicability.curatedFilesPresent, applicability.equivalent], [false, false, false]);
  assert.equal(nextBaselineStep(inventory.repositories[1], inspectCheckout(baselineRepo), { applicability }), 'reconcile-baseline-applicability');
  assert.equal(baselineApplicability(baselineRepo, 'f'.repeat(40)).sealAvailable, false);

  // Two developer edits require Git reconciliation; shared inventory never gains local bindings.
  writeFileSync(join(one, 'questions.md'), 'Q-1: pending\n'); git(one, 'add', 'questions.md'); git(one, 'commit', '-m', 'Question'); git(one, 'push', 'origin', 'HEAD');
  git(two, 'pull', '--ff-only');
  writeFileSync(join(one, 'questions.md'), 'Q-1: product answer\n'); git(one, 'add', 'questions.md'); git(one, 'commit', '-m', 'Answer'); git(one, 'push', 'origin', 'HEAD');
  writeFileSync(join(two, 'questions.md'), 'Q-1: different proposal\n'); git(two, 'add', 'questions.md'); git(two, 'commit', '-m', 'Proposal');
  assert.throws(() => git(two, 'push', 'origin', 'HEAD'));
  assert.throws(() => git(two, 'pull', '--ff-only'));

  const present = { status: 'present', intakeBranches: [], intakeDraft: false, productDocument: false };
  assert.equal(nextBaselineStep(inventory.repositories[0], present), 'not-applicable');
  assert.equal(nextBaselineStep(inventory.repositories[2], { status: 'missing' }), 'locate-checkout');
  const applicable = { sealAvailable: true, ancestor: true, curatedFilesPresent: true, equivalent: true };
  assert.equal(nextBaselineStep(inventory.repositories[1], present), 'verify-baseline-applicability');
  assert.equal(nextBaselineStep(inventory.repositories[1], present, { applicability: applicable, acceptedRevisionVerified: true, sealVerified: true }), 'reuse-accepted');
  for (const evidence of [{ applicability: applicable }, { applicability: applicable, acceptedRevisionVerified: true }, { applicability: applicable, sealVerified: true }]) {
    assert.equal(nextBaselineStep(inventory.repositories[1], present, evidence), 'verify-accepted-baseline');
  }
  assert.equal(nextBaselineStep(inventory.repositories[1], present, { activeIntake: { owner: 'developer', pr: 3 } }), 'coordinate-existing-intake');
  const staleIntake = { ...present, intakeBranches: ['intake-already-merged'] };
  assert.equal(nextBaselineStep(inventory.repositories[1], staleIntake), 'verify-baseline-applicability');
  assert.equal(nextBaselineStep(inventory.repositories[1], staleIntake, { applicability: applicable, acceptedRevisionVerified: true, sealVerified: true }), 'reuse-accepted');
  assert.equal(nextBaselineStep(inventory.repositories[1], present, { acceptedRevisionVerified: true, sealVerified: true, activeIntake: { owner: 'developer', pr: 3 } }), 'coordinate-existing-intake');
  assert.equal(nextBaselineStep({ role: 'implementation' }, staleIntake), 'coordinate-existing-intake');
  assert.equal(nextBaselineStep({ role: 'implementation' }, { ...present, productDocument: true }), 'resume-intake');
  assert.equal(nextBaselineStep({ role: 'implementation' }, present, { hasCode: true }), 'intake');
  for (const status of ['local-sealed', 'proposed']) {
    const repo = { role: 'implementation', baseline: { status } };
    assert.equal(nextBaselineStep(repo, present, { applicability: applicable }), 'await-team-acceptance');
    assert.equal(nextBaselineStep(repo, present, { activeIntake: { owner: 'developer', pr: 3 } }), 'coordinate-existing-intake');
  }
  assert.equal(nextBaselineStep({ role: 'implementation' }, present, { drift: true }), 'propose-drift-audit');

  function provider({ exists = false, denied = false, race = false, uncertain = false, invisible = false } = {}) {
    let checks = 0, creates = 0;
    const command = (bin, args) => {
      assert.equal(bin, 'glab');
      if (args.includes('POST')) { creates++; assert.deepEqual(args, ['api', '--method', 'POST', 'projects', '-f', 'name=specs', '-f', 'path=specs', '-F', 'namespace_id=7', '-f', 'visibility=private']); exists = true; if (uncertain) throw new Error('timeout after create'); return ''; }
      if (args[1] === 'projects/team%2Fspecs') {
        checks++; if (denied) throw new Error('HTTP 403');
        if (race && checks === 2) exists = true;
        if (!exists) throw new Error('glab: 404 Project Not Found (HTTP 404)');
        return JSON.stringify({ path_with_namespace: 'team/specs', visibility: 'private', http_url_to_repo: 'https://git.example/team/specs.git' });
      }
      if (args[1] === 'namespaces/team') return JSON.stringify({ id: 7, kind: 'group', full_path: 'team' });
      assert.deepEqual(args, ['api', 'groups/team/projects?search=specs&simple=true&per_page=100']);
      return JSON.stringify(invisible ? [{ path_with_namespace: 'team/specs' }] : [{ path_with_namespace: 'team/specs-archive' }]);
    };
    return { command, creates: () => creates };
  }
  let mock = provider({ exists: true }); assert.equal(ensureGitlabRemote('team/specs', 'private', false, mock.command).action, 'reused'); assert.equal(mock.creates(), 0);
  mock = provider(); assert.throws(() => ensureGitlabRemote('team/specs', 'private', false, mock.command), /authorization/); assert.equal(mock.creates(), 0);
  assert.throws(() => ensureGitlabRemote('team/specs', undefined, true, mock.command), /visibility/);
  assert.throws(() => ensureGitlabRemote('specs', 'private', true, mock.command), /group\/name/);
  mock = provider(); assert.equal(ensureGitlabRemote('team/specs', 'private', true, mock.command).action, 'created'); assert.equal(mock.creates(), 1);
  assert.equal(ensureGitlabRemote('team/specs', 'private', true, mock.command).action, 'reused'); assert.equal(mock.creates(), 1);
  mock = provider({ denied: true }); assert.throws(() => ensureGitlabRemote('team/specs', 'private', true, mock.command), /403/); assert.equal(mock.creates(), 0);
  mock = provider({ invisible: true }); assert.throws(() => ensureGitlabRemote('team/specs', 'private', true, mock.command), /inaccessible/); assert.equal(mock.creates(), 0);
  mock = provider({ race: true }); assert.equal(ensureGitlabRemote('team/specs', 'private', true, mock.command).action, 'reused'); assert.equal(mock.creates(), 0);
  mock = provider({ uncertain: true }); assert.equal(ensureGitlabRemote('team/specs', 'private', true, mock.command).action, 'reconciled'); assert.equal(mock.creates(), 1);
  // GitHub through gh mirrors the GitLab lifecycle.
  function ghProvider({ exists = false, denied = false, race = false, uncertain = false, invisible = false, owner = 'org', plan = 'free', visibility = 'private' } = {}) {
    let checks = 0, creates = 0, lastPost;
    const command = (bin, args) => {
      assert.equal(bin, 'gh');
      if (args.includes('POST')) { creates++; lastPost = args; exists = true; if (uncertain) throw new Error('timeout after create'); return ''; }
      if (args[1] === 'repos/team/specs') {
        checks++; if (denied) throw new Error('HTTP 403');
        if (race && checks === 2) exists = true;
        if (!exists) throw new Error('gh: Not Found (HTTP 404)');
        return JSON.stringify({ full_name: 'team/specs', visibility, clone_url: 'https://git.example/team/specs.git' });
      }
      if (args[1] === 'users/team') return JSON.stringify({ login: 'team', type: owner === 'org' ? 'Organization' : 'User' });
      if (args[1] === 'user') return JSON.stringify({ login: 'Team' });
      if (args[1] === 'orgs/team') return JSON.stringify({ plan: { name: plan } });
      assert(args[1] === '--paginate' && /^(orgs\/team\/repos|user\/repos)\?/.test(args[3]), `unexpected ${args}`);
      return JSON.stringify([invisible ? [{ full_name: 'team/specs' }] : [{ full_name: 'team/specs-archive' }]]);
    };
    return { command, creates: () => creates, post: () => lastPost };
  }
  let gh = ghProvider({ exists: true }); assert.equal(ensureGithubRemote('team/specs', 'private', false, gh.command).action, 'reused'); assert.equal(gh.creates(), 0);
  gh = ghProvider(); assert.throws(() => ensureGithubRemote('team/specs', 'private', false, gh.command), /authorization/); assert.equal(gh.creates(), 0);
  assert.throws(() => ensureGithubRemote('team/specs', undefined, true, gh.command), /visibility/);
  assert.throws(() => ensureGithubRemote('specs', 'private', true, gh.command), /owner\/name/);
  assert.throws(() => ensureGithubRemote('team/sub/specs', 'private', true, gh.command), /owner\/name/);
  gh = ghProvider(); assert.equal(ensureGithubRemote('team/specs', 'private', true, gh.command).action, 'created'); assert.equal(gh.creates(), 1);
  assert.deepEqual(gh.post(), ['api', '--method', 'POST', 'orgs/team/repos', '-f', 'name=specs', '-f', 'visibility=private']);
  assert.equal(ensureGithubRemote('team/specs', 'private', true, gh.command).action, 'reused'); assert.equal(gh.creates(), 1);
  gh = ghProvider({ owner: 'user' }); assert.equal(ensureGithubRemote('team/specs', 'private', true, gh.command).action, 'created');
  assert.deepEqual(gh.post(), ['api', '--method', 'POST', 'user/repos', '-f', 'name=specs', '-F', 'private=true']);
  gh = ghProvider({ owner: 'user', visibility: 'public' }); assert.equal(ensureGithubRemote('team/specs', 'public', true, gh.command).action, 'created');
  assert.deepEqual(gh.post().slice(-2), ['-F', 'private=false']);
  gh = ghProvider({ owner: 'user' }); assert.throws(() => ensureGithubRemote('team/specs', 'internal', true, gh.command), /Enterprise/); assert.equal(gh.creates(), 0);
  gh = ghProvider(); assert.throws(() => ensureGithubRemote('team/specs', 'internal', true, gh.command), /Enterprise/); assert.equal(gh.creates(), 0);
  gh = ghProvider({ plan: 'enterprise', visibility: 'internal' }); assert.equal(ensureGithubRemote('team/specs', 'internal', true, gh.command).action, 'created'); assert.equal(gh.post().at(-1), 'visibility=internal');
  gh = ghProvider({ denied: true }); assert.throws(() => ensureGithubRemote('team/specs', 'private', true, gh.command), /403/); assert.equal(gh.creates(), 0);
  gh = ghProvider({ invisible: true }); assert.throws(() => ensureGithubRemote('team/specs', 'private', true, gh.command), /inaccessible/); assert.equal(gh.creates(), 0);
  gh = ghProvider({ race: true }); assert.equal(ensureGithubRemote('team/specs', 'private', true, gh.command).action, 'reused'); assert.equal(gh.creates(), 0);
  gh = ghProvider({ uncertain: true }); assert.equal(ensureGithubRemote('team/specs', 'private', true, gh.command).action, 'reconciled'); assert.equal(gh.creates(), 1);
  // Access probes distinguish read, write, admin/create and merge request visibility without mutating anything.
  const glab = (responses) => (bin, args) => {
    const key = bin === 'git' ? args.includes('push') ? 'push' : 'ls-remote' : args.join(' ');
    assert(!args.includes('POST') && !args.includes('--force'), 'probes never mutate');
    const value = responses[key]; if (value instanceof Error) throw value; assert.notEqual(value, undefined, `unexpected probe ${key}`); return value;
  };
  const notFound = new Error('glab: 404 Project Not Found (HTTP 404)');
  let access = probeAccess({ remote: 'https://git.example/team/specs', checkout: root, gitlab: 'team/specs' }, glab({ 'ls-remote': '', push: Object.assign(new Error('x'), { stderr: 'remote: You are not allowed to push code to this project. 403' }), 'api projects/team%2Fspecs': JSON.stringify({ permissions: { project_access: null, group_access: { access_level: 20 } } }), 'api projects/team%2Fspecs/merge_requests?per_page=1': JSON.stringify([]) }));
  assert.deepEqual([access.read, access.write, access.admin, access.mergeRequests, access.exists], [true, false, false, true, true]);
  assert.deepEqual(access.missing, ['write: false', 'admin: false']);
  access = probeAccess({ gitlab: 'team/specs' }, glab({ 'api projects/team%2Fspecs': JSON.stringify({ permissions: { project_access: { access_level: 40 }, group_access: { access_level: 30 } } }), 'api projects/team%2Fspecs/merge_requests?per_page=1': JSON.stringify([]) }));
  assert.deepEqual([access.write, access.admin, access.missing.length], [true, true, 0]); // the higher of project and group access counts
  const group = (level, creation) => glab({ 'api projects/team%2Fsub%2Fspecs': notFound, 'api namespaces/team%2Fsub': JSON.stringify({ kind: 'group' }), 'api groups/team%2Fsub': JSON.stringify({ project_creation_level: creation }), 'api user': JSON.stringify({ id: 5, username: 'Me' }), 'api groups/team%2Fsub/members/all/5': JSON.stringify({ state: 'active', access_level: level }) });
  access = probeAccess({ gitlab: 'team/sub/specs' }, group(30, 'maintainer')); // a Developer where Maintainers create
  assert.deepEqual([access.exists, access.create], ['unknown', false]);
  access = probeAccess({ gitlab: 'team/sub/specs' }, group(40, 'maintainer'));
  assert.deepEqual([access.create, access.missing.includes('exists: unknown')], [true, true]);
  assert.equal(probeAccess({ gitlab: 'team/sub/specs' }, group(50, 'noone')).create, false);
  access = probeAccess({ gitlab: 'me/specs' }, glab({ 'api projects/me%2Fspecs': notFound, 'api namespaces/me': JSON.stringify({ kind: 'user' }), 'api user': JSON.stringify({ id: 5, username: 'Me' }) }));
  assert.equal(access.create, true);
  const ghNotFound = new Error('gh: Not Found (HTTP 404)');
  access = probeAccess({ remote: 'https://git.example/team/specs', checkout: root, github: 'team/specs' }, glab({ 'ls-remote': '', push: Object.assign(new Error('x'), { stderr: 'remote: Permission denied 403' }), 'api repos/team/specs': JSON.stringify({ permissions: { admin: false, push: false, pull: true } }), 'api repos/team/specs/pulls?per_page=1': JSON.stringify([]) }));
  assert.deepEqual([access.read, access.write, access.admin, access.mergeRequests, access.exists], [true, false, false, true, true]);
  assert.deepEqual(access.missing, ['write: false', 'admin: false']);
  access = probeAccess({ github: 'team/specs' }, glab({ 'api repos/team/specs': JSON.stringify({ permissions: { admin: true, push: true } }), 'api repos/team/specs/pulls?per_page=1': JSON.stringify([]) }));
  assert.deepEqual([access.write, access.admin, access.missing.length], [true, true, 0]);
  const org = (role, state, canCreate) => glab({ 'api repos/team/specs': ghNotFound, 'api user': JSON.stringify({ login: 'me' }), 'api orgs/team': JSON.stringify({ members_can_create_repositories: canCreate }), 'api orgs/team/memberships/me': JSON.stringify({ state, role }) });
  access = probeAccess({ github: 'team/specs' }, org('member', 'active', false));
  assert.deepEqual([access.exists, access.create], ['unknown', false]);
  assert.equal(probeAccess({ github: 'team/specs' }, org('member', 'active', true)).create, true);
  assert.equal(probeAccess({ github: 'team/specs' }, org('admin', 'active', false)).create, true);
  assert.equal(probeAccess({ github: 'team/specs' }, org('admin', 'pending', true)).create, false);
  access = probeAccess({ github: 'Me/specs' }, glab({ 'api repos/Me/specs': ghNotFound, 'api user': JSON.stringify({ login: 'me' }) }));
  assert.equal(access.create, true);
  const cli = (...args) => { try { return JSON.parse(execFileSync('node', [new URL('../skills/beerfac_2e_handoff-refinement/scripts/workspace.mjs', import.meta.url).pathname, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] })); } catch (error) { return { error: error.stderr }; } };
  writeFileSync(join(root, 'inventory.json'), JSON.stringify(inventory));
  const checked = cli('check', join(root, 'inventory.json'));
  assert.deepEqual([checked.schemaValid, checked.remoteVerified, checked.teamReady], [true, false, false]);
  assert.match(cli('access', '--bogus=1').error, /Usage: access/);
  console.log('delivery-workspace: portable inventory, real Git collaboration/worktrees, intake routing and mocked remote lifecycle passed');
} finally { rmSync(root, { recursive: true, force: true }); }
