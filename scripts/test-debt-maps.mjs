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
  const report = '# Review\n' + urgent + '## Scores\n| ID | Score |\n|---|---|\n| 1 | 32 |\n' +
    guide.match(/## Opportunity 1: [^`\n]+/)[0] + '\n### Implementation\n1. Confirm behavior.\n' +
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
  const good = readFileSync(page);
  render({ ...model, changes: [] }, /graph differences/);
  render({ ...model, theme: { font: 'url(remote)' } }, /font/);
  render({ ...model, changes: [{ opportunity: 2, summary: 'Unsupported' }] }, /report opportunity/);
  const broken = structuredClone(model);
  broken.current.edges[0].to = 'missing';
  render(broken, /endpoint/);
  assert.deepEqual(readFileSync(page), good);
  const empty = render({ ...model, theme: undefined, changes: [], proposed: undefined, current: { nodes: [], edges: [] } });
  assert.deepEqual(empty.current, empty.proposed);
  assert.equal(empty.theme.source, 'Factory default');
}
