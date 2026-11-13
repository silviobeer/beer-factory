#!/usr/bin/env node
// Read-only discovery by default; explicit clone/create commands never publish handoffs.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, realpathSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const run = (bin, args, cwd) => execFileSync(bin, args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const git = (cwd, ...args) => run('git', args, cwd);
const required = (condition, message) => { if (!condition) throw new Error(message); };
const object = (x) => x && typeof x === 'object' && !Array.isArray(x);
const keys = (x, allowed, label) => {
  required(object(x), `${label}: expected object`);
  required(Object.keys(x).every(k => allowed.includes(k)), `${label}: unknown fields (local bindings belong outside the inventory)`);
};
export function remoteIdentity(remote) {
  const scp = remote.match(/^(?:[^@/:]+@)?([^/:]+):([^/].*)$/);
  let url;
  try { url = new URL(scp && !remote.includes('://') ? `https://${scp[1]}/${scp[2]}` : remote); } catch { return null; }
  if (!['https:', 'http:', 'ssh:'].includes(url.protocol)) return null;
  return `https://${url.hostname.toLowerCase()}${url.port ? `:${url.port}` : ''}/${url.pathname.replace(/^\/+|\/+$/g, '').replace(/\.git$/, '')}`;
}
export function validateInventory(data) {
  keys(data, ['schemaVersion', 'mode', 'coordinationRepo', 'repositories'], 'inventory');
  required(data.schemaVersion === 1, 'unsupported workspace schemaVersion');
  required(['team', 'local-only'].includes(data.mode), 'choose team or explicit local-only mode');
  required(Array.isArray(data.repositories) && data.repositories.length, 'repositories required');
  const seen = new Set();
  for (const repo of data.repositories) {
    keys(repo, ['key', 'role', 'remote', 'planned', 'baseline'], 'repository');
    required(/^[a-z][a-z0-9-]*$/.test(repo.key) && !seen.has(repo.key), 'invalid or duplicate repository key');
    seen.add(repo.key);
    required(['coordination', 'implementation', 'both'].includes(repo.role), `${repo.key}: invalid role`);
    required(typeof repo.planned === 'boolean', `${repo.key}: planned must be boolean`);
    required(repo.remote === null || (typeof repo.remote === 'string' && remoteIdentity(repo.remote) === repo.remote && !new URL(repo.remote).username && !new URL(repo.remote).password && !new URL(repo.remote).search && !new URL(repo.remote).hash), `${repo.key}: remote must be a sanitized canonical HTTPS identity or null`);
    if (repo.baseline) {
      keys(repo.baseline, ['status', 'commit', 'evidence'], 'baseline');
      required(['accepted', 'local-sealed', 'proposed', 'partial', 'missing'].includes(repo.baseline.status), `${repo.key}: invalid baseline status`);
      if (['accepted', 'local-sealed', 'proposed'].includes(repo.baseline.status)) {
        required(/^[a-f0-9]{40}$/.test(repo.baseline.commit), `${repo.key}: immutable baseline commit required`);
        required(typeof repo.baseline.evidence === 'string' && /^(https:\/\/[^\s]+|[a-zA-Z0-9_-][^\s:]*\.md(?:#[^\s]*)?)$/.test(repo.baseline.evidence) && !repo.baseline.evidence.includes('..'), `${repo.key}: portable acceptance/seal evidence required`);
        if (repo.baseline.evidence.startsWith('https:')) {
          const url = new URL(repo.baseline.evidence);
          required(!url.username && !url.password && !url.search, `${repo.key}: credential-free evidence required`);
        }
      }
    }
  }
  const coordination = data.repositories.find(r => r.key === data.coordinationRepo);
  required(coordination && ['coordination', 'both'].includes(coordination.role) && !coordination.planned, 'coordinationRepo must identify an existing coordination repository');
  required(data.mode !== 'team' || coordination.remote, 'team mode requires a coordination remote');
  return data;
}
export function inspectCheckout(path) {
  if (!existsSync(path)) return { status: 'missing', next: 'Select or clone the intended checkout; do not guess a working directory.' };
  let root;
  try { root = git(path, 'rev-parse', '--show-toplevel'); } catch { return { status: 'not-git' }; }
  const remotes = git(root, 'remote').split('\n').filter(Boolean).map(name => ({ name, identity: remoteIdentity(git(root, 'remote', 'get-url', name)) }));
  return { status: 'present', root: realpathSync(root), remotes, dirty: Boolean(git(root, 'status', '--porcelain')), intakeBranches: git(root, 'for-each-ref', '--format=%(refname:short)', 'refs/heads', 'refs/remotes').split('\n').filter(s => /intake/i.test(s)), intakeDraft: existsSync(resolve(root, 'specs/intake')), productDocument: existsSync(resolve(root, 'docs/PRODUCT.md')) };
}
// Inspect committed trees, never treat a seal's existence as applicability at HEAD.
export function baselineApplicability(checkout, sealRevision, examinedRevision = 'HEAD', remoteAcceptance = null) {
  required(/^[a-f0-9]{40}$/.test(sealRevision), 'Full seal commit required');
  const examined = git(checkout, 'rev-parse', '--verify', `${examinedRevision}^{commit}`);
  let sealAvailable = true, ancestor = null;
  try { git(checkout, 'cat-file', '-e', `${sealRevision}^{commit}`); } catch { sealAvailable = false; }
  if (sealAvailable) {
    try { git(checkout, 'merge-base', '--is-ancestor', sealRevision, examined); ancestor = true; }
    catch (error) { if (error.status !== 1) throw error; ancestor = false; }
  }
  const requiredFiles = ['AGENTS.md', 'docs/PRODUCT.md', 'docs/ARCHITECTURE.md', 'docs/GUIDELINES.md', 'docs/security-baseline.md', 'docs/test-conventions.md'];
  const tree = revision => new Map(git(checkout, 'ls-tree', '-r', revision, '--', ...requiredFiles, 'docs/DESIGN-SYSTEM.md', 'docs/components.md', 'docs/architecture').split('\n').filter(Boolean).map(line => {
    const [metadata, name] = line.split('\t'); return [name, metadata.split(' ')[2]];
  }));
  const sealed = sealAvailable ? tree(sealRevision) : new Map(), current = tree(examined);
  const files = [...new Set([...requiredFiles, ...sealed.keys()])].sort().map(path => ({ path, sealPresent: sealed.has(path), examinedPresent: current.has(path), identical: sealed.has(path) && sealed.get(path) === current.get(path) }));
  if (remoteAcceptance !== null) required(object(remoteAcceptance) && typeof remoteAcceptance.verified === 'boolean' && /^[a-f0-9]{40}$/.test(remoteAcceptance.revision) && typeof remoteAcceptance.evidence === 'string' && remoteAcceptance.evidence.trim(), 'Remote acceptance needs verified flag, revision and probe evidence');
  return { sealRevision, examinedRevision: examined, sealAvailable, ancestor, files,
    curatedFilesPresent: files.every(f => f.examinedPresent),
    equivalent: sealAvailable && files.every(f => f.identical),
    remoteAcceptance: remoteAcceptance ?? { verified: false, revision: null, evidence: 'Not checked against the team remote' } };
}
export function discover(paths, identity) {
  const candidates = paths.map(inspectCheckout).filter(x => x.status === 'present');
  const unique = [...new Map(candidates.map(x => [x.root, x])).values()];
  const matches = identity ? unique.filter(x => x.remotes.some(r => r.identity === identity)) : unique.filter(x => existsSync(resolve(x.root, 'delivery-workspace.json')));
  const registered = [], drafts = [];
  for (const match of matches) {
    const marker = resolve(match.root, 'delivery-workspace.json');
    if (!existsSync(marker)) { registered.push(match); continue; }
    const inventory = validateInventory(JSON.parse(readFileSync(marker, 'utf8')));
    const coordination = inventory.repositories.find(r => r.key === inventory.coordinationRepo);
    // A team marker only counts where the checkout actually tracks the coordination remote; elsewhere it is a prepared draft.
    const bound = inventory.mode !== 'team' || match.remotes.some(r => r.identity === coordination.remote);
    (bound ? registered : drafts).push({ ...match, inventory, ...(bound ? {} : { status: 'draft' }) });
  }
  required(registered.length <= 1, 'Ambiguous coordination checkouts; select the owning checkout explicitly');
  if (registered[0]) return registered[0];
  if (drafts[0]) return { ...drafts[0], next: 'Prepared inventory without a checkout of its coordination remote: verify or create the remote, then register the marker through the team path.' };
  return { status: 'unidentified', next: 'Request the team repository address or inspect the selected organization; local absence does not establish remote absence.' };
}
export function cloneOrReuse(remote, destination) {
  if (existsSync(destination)) {
    const checkout = inspectCheckout(destination);
    required(checkout.status === 'present' && checkout.root === realpathSync(destination), 'Destination exists and is not the selected Git root; choose another path');
    const matches = git(destination, 'remote').split('\n').filter(Boolean).some(name => {
      const existing = git(destination, 'remote', 'get-url', name);
      return remoteIdentity(remote) ? remoteIdentity(existing) === remoteIdentity(remote) : existing === remote;
    });
    required(matches, 'Destination belongs to a different remote; choose another path');
    return { ...checkout, action: 'reused' };
  }
  // git clone refuses a concurrently populated target and preserves existing content.
  run('git', ['clone', '--', remote, destination]);
  return { ...inspectCheckout(destination), action: 'cloned' };
}

const attempt = (command, bin, args) => { try { return { ok: true, output: command(bin, args) }; } catch (error) { return { ok: false, reason: String(error.stderr || error.message).trim().split('\n').pop() }; } };

// Schema validity, verified remote existence and team readiness are three separate statements.
export function verifyInventory(data, command = run) {
  validateInventory(data);
  const remotes = data.repositories.filter(r => r.remote).map(r => ({ key: r.key, remote: r.remote, ...attempt(command, 'git', ['ls-remote', '--', r.remote]) })).map(({ output, ...r }) => r);
  const coordination = remotes.find(r => r.key === data.coordinationRepo);
  const remoteVerified = Boolean(coordination?.ok);
  return { schemaValid: true, mode: data.mode, remotes, remoteVerified, teamReady: data.mode === 'team' && remoteVerified,
    next: remoteVerified ? undefined : 'Coordination remote not verified: keep the inventory a draft; resolve access or create the remote before registering it.' };
}

const HTTP_404 = /HTTP 404/; // glab api: "glab: 404 Project Not Found (HTTP 404)"; gh api: "gh: Not Found (HTTP 404)"
const project = fullPath => `projects/${encodeURIComponent(fullPath)}`; // the API takes the full path URL-encoded
const split = fullPath => ({ namespace: fullPath.split('/').slice(0, -1).join('/'), name: fullPath.split('/').pop() });
// GitLab access levels: Developer 30 (push, merge requests), Maintainer 40 (project settings), Owner 50.
// A group's project_creation_level names the lowest role that may create a project in it;
// "noone" and "administrator" are not reachable through membership.
const CREATION_LEVEL = { developer: 30, maintainer: 40, owner: 50 };
function canCreateInGroup(groupPath, command) {
  const group = attempt(command, 'glab', ['api', `groups/${encodeURIComponent(groupPath)}`]);
  const me = attempt(command, 'glab', ['api', 'user']);
  if (!group.ok || !me.ok) return false;
  const needed = CREATION_LEVEL[JSON.parse(group.output).project_creation_level];
  const member = attempt(command, 'glab', ['api', `groups/${encodeURIComponent(groupPath)}/members/all/${JSON.parse(me.output).id}`]);
  const role = member.ok ? JSON.parse(member.output) : null;
  return Boolean(needed && role && role.state === 'active' && role.access_level >= needed);
}

// Read-only probes; each answer is evidence for the user-facing access report, not proof of authority.
const repoApi = fullPath => `repos/${fullPath}`;
// GitHub: org creation rights come from an active membership plus the org's members_can_create_repositories (admins always may).
function canCreateInOrg(org, command) {
  const info = attempt(command, 'gh', ['api', `orgs/${org}`]);
  const me = attempt(command, 'gh', ['api', 'user']);
  if (!info.ok || !me.ok) return false;
  const member = attempt(command, 'gh', ['api', `orgs/${org}/memberships/${JSON.parse(me.output).login}`]);
  const role = member.ok ? JSON.parse(member.output) : null;
  return Boolean(role && role.state === 'active' && (role.role === 'admin' || JSON.parse(info.output).members_can_create_repositories === true));
}

export function probeAccess({ remote, checkout, gitlab, github }, command = run) {
  const result = {};
  if (remote) {
    result.read = attempt(command, 'git', ['ls-remote', '--', remote]).ok;
    if (checkout) {
      const push = attempt(command, 'git', ['-C', checkout, 'push', '--dry-run', '--', remote, 'HEAD']);
      result.write = push.ok ? true : /denied|403|not permitted|read.only|authentication/i.test(push.reason) ? false : 'unknown';
    }
  }
  if (gitlab) {
    const repo = attempt(command, 'glab', ['api', project(gitlab)]);
    if (repo.ok) {
      const info = JSON.parse(repo.output);
      const level = Math.max(info.permissions?.project_access?.access_level ?? 0, info.permissions?.group_access?.access_level ?? 0);
      result.exists = true;
      result.admin = level >= 40;
      result.write ??= level >= 30;
      result.mergeRequests = attempt(command, 'glab', ['api', `${project(gitlab)}/merge_requests?per_page=1`]).ok;
    } else {
      result.exists = HTTP_404.test(repo.reason) ? 'unknown' : false;
      const { namespace } = split(gitlab);
      const owner = attempt(command, 'glab', ['api', `namespaces/${encodeURIComponent(namespace)}`]);
      const kind = owner.ok ? JSON.parse(owner.output).kind : undefined;
      if (kind === 'user') {
        const me = attempt(command, 'glab', ['api', 'user']);
        result.create = me.ok && JSON.parse(me.output).username?.toLowerCase() === namespace.toLowerCase();
      } else if (kind === 'group') result.create = canCreateInGroup(namespace, command);
      else result.create = false;
    }
  }
  if (github) {
    const repo = attempt(command, 'gh', ['api', repoApi(github)]);
    if (repo.ok) {
      const info = JSON.parse(repo.output);
      result.exists = true;
      result.admin = info.permissions?.admin === true;
      result.write ??= info.permissions?.push === true;
      result.mergeRequests = attempt(command, 'gh', ['api', `${repoApi(github)}/pulls?per_page=1`]).ok; // the PR list is readable
    } else {
      result.exists = HTTP_404.test(repo.reason) ? 'unknown' : false;
      const { namespace } = split(github);
      const me = attempt(command, 'gh', ['api', 'user']);
      if (me.ok && JSON.parse(me.output).login?.toLowerCase() === namespace.toLowerCase()) result.create = true;
      else result.create = canCreateInOrg(namespace, command);
    }
  }
  const missing = Object.entries(result).filter(([, v]) => v !== true).map(([k, v]) => `${k}: ${v}`);
  return { ...result, missing, next: missing.length ? 'Name each missing permission to the user; request grants through the provider, never credentials in chat.' : undefined };
}

export function ensureGitlabRemote(fullPath, visibility, authorized, command = run) {
  required(/^[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)+$/.test(fullPath), 'Specify group/name (subgroups allowed)');
  required(['private', 'internal', 'public'].includes(visibility), 'Explicit visibility required');
  const inspect = () => {
    try {
      const info = JSON.parse(command('glab', ['api', project(fullPath)]));
      required(info.path_with_namespace?.toLowerCase() === fullPath.toLowerCase(), 'Provider returned a different repository');
      required(info.visibility === visibility, 'Existing repository visibility differs from the selected target');
      const identity = remoteIdentity(info.http_url_to_repo);
      required(identity, 'Provider returned no usable repository identity');
      return { identity, visibility: info.visibility };
    } catch (error) {
      // A 404 may conceal a private project. Only an authenticated namespace-scoped absence check permits creation.
      if (HTTP_404.test(String(error.stderr ?? error.message))) return null;
      throw error;
    }
  };
  const existing = inspect();
  if (existing) return { ...existing, action: 'reused' };
  required(authorized === true, 'Remote creation requires authorization for this exact group/name, visibility and minimal initial content');
  // Reading the selected namespace distinguishes an accessible one from an unknown target.
  const { namespace, name } = split(fullPath);
  const owner = JSON.parse(command('glab', ['api', `namespaces/${encodeURIComponent(namespace)}`]));
  required(['group', 'user'].includes(owner.kind), 'Cannot verify target namespace');
  if (owner.kind === 'user') {
    const current = JSON.parse(command('glab', ['api', 'user']));
    required(current.username?.toLowerCase() === owner.full_path?.toLowerCase(), 'Cannot create in another personal namespace; verify owner/access');
  }
  const scope = owner.kind === 'group' ? `groups/${encodeURIComponent(namespace)}` : `users/${encodeURIComponent(namespace)}`;
  const listed = JSON.parse(command('glab', ['api', `${scope}/projects?search=${encodeURIComponent(name)}&simple=true&per_page=100`]));
  required(Array.isArray(listed), 'Could not verify repository inventory');
  required(!listed.some(r => r.path_with_namespace?.toLowerCase() === fullPath.toLowerCase()), 'Target exists but is inaccessible; resolve access');
  const raced = inspect();
  if (raced) return { ...raced, action: 'reused' };
  let creationError;
  // The API call creates an empty project and touches nothing local (glab repo create would add a remote here).
  try { command('glab', ['api', '--method', 'POST', 'projects', '-f', `name=${name}`, '-f', `path=${name}`, '-F', `namespace_id=${owner.id}`, '-f', `visibility=${visibility}`]); } catch (error) { creationError = error; }
  // Never retry mutation after an uncertain response: verify once, then report the blocker.
  const result = inspect();
  if (!result) throw creationError ?? new Error('Creation not confirmed; inspect target/access before retrying');
  return { ...result, action: creationError ? 'reconciled' : 'created' };
}

// GitHub has no subgroups: owner/name only. `internal` exists only for organizations on GitHub Enterprise.
export function ensureGithubRemote(fullPath, visibility, authorized, command = run) {
  required(/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(fullPath), 'Specify owner/name (GitHub has no subgroups)');
  required(['private', 'internal', 'public'].includes(visibility), 'Explicit visibility required');
  const inspect = () => {
    try {
      const info = JSON.parse(command('gh', ['api', repoApi(fullPath)]));
      required(info.full_name?.toLowerCase() === fullPath.toLowerCase(), 'Provider returned a different repository');
      required(info.visibility === visibility, 'Existing repository visibility differs from the selected target');
      const identity = remoteIdentity(info.clone_url);
      required(identity, 'Provider returned no usable repository identity');
      return { identity, visibility: info.visibility };
    } catch (error) {
      // A 404 may conceal a private repository. Only an authenticated owner-scoped absence check permits creation.
      if (HTTP_404.test(String(error.stderr ?? error.message))) return null;
      throw error;
    }
  };
  const existing = inspect();
  if (existing) return { ...existing, action: 'reused' };
  required(authorized === true, 'Remote creation requires authorization for this exact owner/name, visibility and minimal initial content');
  const { namespace: ownerName, name } = split(fullPath);
  const owner = JSON.parse(command('gh', ['api', `users/${ownerName}`]));
  required(['User', 'Organization'].includes(owner.type), 'Cannot verify target namespace');
  const isOrg = owner.type === 'Organization';
  if (!isOrg) {
    const current = JSON.parse(command('gh', ['api', 'user']));
    required(current.login?.toLowerCase() === owner.login?.toLowerCase(), 'Cannot create in another personal namespace; verify owner/access');
    required(visibility !== 'internal', 'internal visibility exists only for organizations on GitHub Enterprise');
  } else if (visibility === 'internal') {
    const org = JSON.parse(command('gh', ['api', `orgs/${ownerName}`]));
    required(org.plan?.name === 'enterprise', 'internal visibility requires an organization on GitHub Enterprise');
  }
  const listed = JSON.parse(command('gh', ['api', '--paginate', '--slurp', isOrg ? `orgs/${ownerName}/repos?per_page=100` : 'user/repos?affiliation=owner&per_page=100'])).flat();
  required(Array.isArray(listed), 'Could not verify repository inventory');
  required(!listed.some(r => r.full_name?.toLowerCase() === fullPath.toLowerCase()), 'Target exists but is inaccessible; resolve access');
  const raced = inspect();
  if (raced) return { ...raced, action: 'reused' };
  let creationError;
  // The API call creates an empty repository (no auto_init) and touches nothing local (gh repo create could add a remote).
  const post = isOrg ? ['api', '--method', 'POST', `orgs/${ownerName}/repos`, '-f', `name=${name}`, '-f', `visibility=${visibility}`]
    : ['api', '--method', 'POST', 'user/repos', '-f', `name=${name}`, '-F', `private=${visibility === 'private'}`];
  try { command('gh', post); } catch (error) { creationError = error; }
  // Never retry mutation after an uncertain response: verify once, then report the blocker.
  const result = inspect();
  if (!result) throw creationError ?? new Error('Creation not confirmed; inspect target/access before retrying');
  return { ...result, action: creationError ? 'reconciled' : 'created' };
}

export function nextBaselineStep(repo, checkout, evidence = {}) {
  if (repo.role === 'coordination') return 'not-applicable';
  if (checkout.status !== 'present') return 'locate-checkout';
  if (evidence.activeIntake) return 'coordinate-existing-intake';
  if (repo.baseline && ['accepted', 'local-sealed', 'proposed'].includes(repo.baseline.status) && !evidence.applicability) return 'verify-baseline-applicability';
  if (evidence.applicability && (!evidence.applicability.curatedFilesPresent || !evidence.applicability.sealAvailable || (!evidence.applicability.ancestor && !evidence.applicability.equivalent))) return 'reconcile-baseline-applicability';
  if (evidence.drift) return 'propose-drift-audit';
  if (repo.baseline?.status === 'accepted' && evidence.acceptedRevisionVerified && evidence.sealVerified) return 'reuse-accepted';
  if (repo.baseline?.status === 'accepted') return 'verify-accepted-baseline';
  if (checkout.intakeBranches?.length) return 'coordinate-existing-intake';
  if (repo.baseline?.status === 'local-sealed' || repo.baseline?.status === 'proposed') return 'await-team-acceptance';
  if (checkout.intakeDraft || checkout.productDocument || repo.baseline?.status === 'partial') return 'resume-intake';
  return 'intake';
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    const [cmd, ...args] = process.argv.slice(2);
    let result;
    if (cmd === 'check' && args.length === 1) {
      validateInventory(JSON.parse(readFileSync(args[0], 'utf8')));
      result = { schemaValid: true, remoteVerified: false, teamReady: false, next: 'Schema only. Run `verify` to confirm the remotes exist before treating this inventory as a registered workspace.' };
    }
    else if (cmd === 'verify' && args.length === 1) result = verifyInventory(JSON.parse(readFileSync(args[0], 'utf8')));
    else if (cmd === 'access' && args.length) {
      const opts = {};
      for (const arg of args) { const [k, v] = arg.split('='); required(['remote', 'checkout', 'gitlab', 'github'].includes(k.replace(/^--/, '')) && v, `Usage: access --remote=<url> [--checkout=<path>] [--gitlab=<group/name>] [--github=<owner/name>]`); opts[k.replace(/^--/, '')] = v; }
      result = probeAccess(opts);
    }
    else if (cmd === 'baseline' && args.length >= 2 && args.length <= 4) result = baselineApplicability(args[0], args[1], args[2] ?? 'HEAD', args[3] ? JSON.parse(readFileSync(args[3], 'utf8')) : null);
    else if (cmd === 'inspect' && args.length === 1) result = inspectCheckout(args[0]);
    else if (cmd === 'discover' && args.length) result = discover(args);
    else if (cmd === 'clone' && args.length === 2) result = cloneOrReuse(...args);
    else if (cmd === 'ensure-gitlab' && args.length >= 2 && args.length <= 3 && (!args[2] || args[2] === '--authorized')) result = ensureGitlabRemote(args[0], args[1], args[2] === '--authorized');
    else if (cmd === 'ensure-github' && args.length >= 2 && args.length <= 3 && (!args[2] || args[2] === '--authorized')) result = ensureGithubRemote(args[0], args[1], args[2] === '--authorized');
    else throw new Error('Usage: workspace.mjs check inventory.json | verify inventory.json | access --remote=<url> [--checkout=<path>] [--gitlab=<group/name>] [--github=<owner/name>] | baseline checkout seal-commit [examined-revision] [remote-evidence.json] | inspect checkout | discover checkout... | clone remote destination | ensure-gitlab group/name visibility [--authorized] | ensure-github owner/name visibility [--authorized]');
    console.log(JSON.stringify(result, null, 2));
  } catch (error) { console.error(`workspace: ${error.message}`); process.exitCode = 1; }
}
