import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Script } from 'node:vm';
import { PROVIDERS, renderedRoot } from './lib-rendered.mjs';

const root = mkdtempSync(join(tmpdir(), 'code debt-'));
const run = join(root, '_debt-collector-code', 'CDEBT-20261225-1200-test');
mkdirSync(run, { recursive: true });
writeFileSync(join(run, 'debt-collector-report.md'), '## Opportunity 1: Centralize pricing\n');
const page = join(run, 'architecture.html');
try {
  for (const provider of PROVIDERS) {
    const skills = join(renderedRoot(), provider, 'skills');
    const guide = readFileSync(join(skills, 'beerfac_debt-collector_code/references/architecture.md'), 'utf8');
    const model = JSON.parse(guide.split('```json')[1].split('```')[0]);
    function render(input, error) {
      writeFileSync(join(run, 'architecture.json'), JSON.stringify(input));
      const result = spawnSync('bash', [join(skills, 'beerfac_factory/scripts/factory'), 'render', 'debt-code', run], {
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
    assert.equal(data.theme.accent, model.theme.accent);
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
} finally {
  rmSync(root, { recursive: true });
}
