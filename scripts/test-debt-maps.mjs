import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { symlinkSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Script } from 'node:vm';
import { PROVIDERS, renderedRoot } from './lib-rendered.mjs';

const root = mkdtempSync(join(tmpdir(), 'code debt-'));
const profiles = [
  ['code', 'C', 'architecture', 'architecture'],
  ['design', 'D', 'component-map', 'map'],
  ['tests', 'T', 'test-map', 'map'],
  ['security', 'S', 'control-map', 'map']
];
try {
  for (const provider of PROVIDERS) {
    const skills = join(renderedRoot(), provider, 'skills');
    for (const profile of profiles) testProfile(skills, ...profile);
  }
} finally {
  rmSync(root, { recursive: true });
}

function testProfile(skills, kind, prefix, file, reference) {
  const run = join(root, '_debt-collector-' + kind, prefix + 'DEBT-20261225-1200-test');
  mkdirSync(run, { recursive: true });
  const page = join(run, file + '.html');
  const guide = readFileSync(join(skills, 'beerfac_debt-collector_' + kind, 'references', reference + '.md'), 'utf8');
  const sources = ['pipeline-input', 'adr-candidates', 'fitness-functions', 'evidence-index'];
  if (kind === 'security') sources.push('threat-surface');
  if (kind === 'tests') sources.push('baseline', 'orientation');
  const urgent = kind === 'security' ? '## Urgent Active Findings\nRedacted handoff\n' : '';
  const register = ids => '## Refactoring register\n| Flag | Location |\n|---|---|\n' +
    ids.map(id=>'| '+id+' | cart.ts:1 |\n').join('');
  const reportFile = join(run, 'debt-collector-report.md');
  const report = '# Review\n' + urgent + '## Scores\n| ID | Score |\n|---|---|\n| 1 | 32 |\n' +
    (kind === 'code' ? register(['R1','R2']) : '') + guide.match(/## Opportunity 1: [^`\n]+/)[0] + '\n### Implementation\n1. Confirm behavior.\n' +
    '## Hand-off\n<script>unsafe()</script>\n~~~\n## Opportunity 1: Example only\n~~~';
  writeFileSync(join(run, 'debt-collector-report.md'), report);
  for (const name of sources) writeFileSync(join(run, name + '.md'), '# Source ' + name + '\n## Evidence\nContent from ' + name);
  writeFileSync(join(run, 'raw.md'), 'Never embed this');
  for (const name of ['packages','execution-report']) rmSync(join(run,name+'.md'),{force:true});
  const model = JSON.parse(guide.split('```json')[1].split('```')[0]);
  function render(input, error) {
    writeFileSync(join(run, file + '.json'), JSON.stringify(input));
    const result = spawnSync('bash', [join(skills, 'beerfac_factory/scripts/factory'), 'render', 'debt-' + kind, run], {
      encoding: 'utf8', env: { ...process.env, FACTORY_ENV: '/dev/null', FACTORY_PROJECTS_DIR: root }
    });
    if (error) {
      assert.notEqual(result.status, 0);
      assert.match(result.stderr, error);
      return;
    }
    assert.equal(result.status, 0, result.stderr);
    const html = readFileSync(page, 'utf8');
    new Script(html.match(/<script>([\s\S]*?)<\/script>/)[1]);
    return JSON.parse(html.match(/id="data">([\s\S]*?)<\/script>/)[1]);
  }
  model.title += '</script><script>alert(1)</script>$&';
  const data = render(model);
  assert.equal(data.title, model.title);
  assert.equal(data.kind, kind);
  const html = readFileSync(page, 'utf8');
  assert.equal(html.match(/<h1\b/g).length, 1);
  assert.match(html, /<h2>Next action<\/h2><h3>Source pipeline-input<\/h3>\s*<h4>Evidence/);
  assert.match(html, /id="opportunity-1"><h2>Opportunity 1:/);
  assert.match(html, /<table>.*32<\/td>/s);
  assert.match(html, /Confirm behavior/);
  assert.doesNotMatch(html, /<script>unsafe|Never embed this|id="packages"/);
  for (const name of sources) assert.ok(html.includes('Content from ' + name));
  if (urgent) assert.ok(html.includes('Redacted handoff') && html.indexOf('Redacted handoff') < html.indexOf('id="map"'));
  for (const name of ['packages','execution-report']) writeFileSync(join(run,name+'.md'), 'Verified ' + name);
  render(model);
  assert.match(readFileSync(page,'utf8'), /Verified packages.*Verified execution-report/s);
  rmSync(join(run,'pipeline-input.md'));
  render(model, /Missing or unsafe report source/);
  symlinkSync('raw.md',join(run,'pipeline-input.md'));
  render(model, /Missing or unsafe report source/);
  rmSync(join(run,'pipeline-input.md'));
  writeFileSync(join(run,'pipeline-input.md'), 'Content from pipeline-input');
  if (model.theme) assert.equal(data.theme.accent, model.theme.accent);
  render({ ...model, privateNotes: 'omitted' }, /unexpected field/);
  if (kind === 'design') {
    assert.ok(!data.current.nodes.some(node => node.id === 'retry'));
    assert.equal(data.proposed.nodes.find(node => node.id === 'retry').severity, 'unknown');
    assert.deepEqual(data.proposed.edges.filter(edge => edge.to === 'retry').map(edge => edge.from).sort(), ['orders', 'returns']);
    assert.ok(data.proposed.edges.some(edge => edge.from === 'retry' && edge.to === 'button'));
  }
  if (kind !== 'code') {
    assert.equal(data.current.nodes[0].issues[0].opportunity, 1);
    assert.equal(data.proposed.nodes[0].severity, "unknown");
    return;
  }
  assert.deepEqual(data.current.stats, { cycles: 1, depth: 0 });
  assert.deepEqual(data.proposed.stats, { cycles: 0, depth: 1 });
  const cart = data.current.nodes.find(node => node.id === 'cart');
  const proposedCart = data.proposed.nodes.find(node => node.id === 'cart');
  assert.equal(cart.issues[0].category, 'Data structure complexity');
  assert.equal(cart.metrics[0].label, proposedCart.metrics[0].label);
  assert.notEqual(cart.metrics[0].value, proposedCart.metrics[0].value);
  assert.equal(data.current.edges[1].calls[0].finding, 1);
  assert.equal(data.proposed.edges[0].calls[0].inputs, 'items, discount rate');
  const internal = structuredClone(model);
  internal.current.nodes[0].calls = [{ ...internal.current.edges[0].calls[0], callee: 'Cart.validate' }];
  assert.equal(render(internal).current.nodes[0].calls[0].callee, 'Cart.validate');
  internal.current.nodes[0].calls[0].finding = internal.current.nodes[0].issues.length + 1;
  render(internal, /invalid call finding/);
  delete internal.current.nodes[0].calls[0].outputs;
  render(internal, /missing text for outputs/);
  const legacy = structuredClone(model);
  for (const graph of [legacy.current,legacy.proposed]) for (const edge of graph.edges) delete edge.calls;
  delete legacy.current.nodes[0].issues[0].refactor;
  delete legacy.current.edges[1].issues[0].refactor;
  writeFileSync(reportFile, report.replace(register(['R1','R2']), ''));
  render(legacy);
  render(model, /Missing register entry/);
  for (const [ids,error] of [[['R1'],/Missing register entry R2/],[['R1','R2','R3'],/Unknown register entry/],[['R1','R2','R2'],/duplicate register entry/]]) {
    writeFileSync(reportFile, register(ids)+report.slice(report.indexOf('## Opportunity 1:')));
    render(model,error);
  }
  writeFileSync(reportFile, report);
  const extra = structuredClone(model);
  extra.proposed.nodes[0] = structuredClone(model.current.nodes[0]);
  extra.proposed.nodes[0].issues[0].refactor = 'R3';
  render(extra, /Unknown proposed flag/);
  const flags = structuredClone(model);
  const findings = flags.current.edges[1].issues;
  delete findings[0].opportunity;
  render(flags, /Unaddressed flag removed R2/);
  for (let n = 3; n <= 9; n++) findings.push({ ...findings[0], refactor: 'R' + n, problem: 'Local cleanup ' + n });
  delete flags.current.nodes[0].issues[0].opportunity;
  writeFileSync(reportFile, '# Review\n'+register(Array.from({length:9},(_,i)=>'R'+(i+1)))+'## Test-Debt Hand-Off\nNone');
  const unranked = render({ ...flags, changes: [], proposed: undefined });
  assert.equal(unranked.current.edges[1].issues.at(-1).refactor, 'R9');
  assert.equal(unranked.current.edges[1].issues.at(-1).opportunity, null);
  const noProposal = readFileSync(page,'utf8');
  assert.match(noProposal, /id="map".*id="refactoring-register".*id="flag-R9".*<h2>Test-Debt Hand-Off/s);
  assert.doesNotMatch(noProposal, /id="opportunity-1"/);
  writeFileSync(reportFile, report);
  findings[0].refactor = 'R1';
  render(flags, /duplicate refactor ID/);
  findings[0].refactor = 'R0';
  render(flags, /invalid or duplicate refactor ID/);
  render(model);
  const good = readFileSync(page);
  render({ ...model, changes: [] }, /graph differences/);
  render({ ...model, theme: { font: 'url(remote)' } }, /font/);
  render({ ...model, changes: [{ opportunity: 2, summary: 'Unsupported' }] }, /report opportunity/);
  const broken = structuredClone(model);
  broken.current.edges[0].to = 'missing';
  render(broken, /endpoint/);
  assert.deepEqual(readFileSync(page), good);
  writeFileSync(reportFile, '# Review\n## Refactoring register\nZero flags');
  const empty = render({ ...model, theme: undefined, changes: [], proposed: undefined, current: { nodes: [], edges: [] } });
  assert.deepEqual(empty.current, empty.proposed);
  assert.equal(empty.theme.source, 'Factory default');
}
