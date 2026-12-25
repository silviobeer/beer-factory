import { existsSync, readFileSync, realpathSync, renameSync, writeFileSync } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import { graphStats } from './debt-graph.mjs';

function check(ok, message) {
  if (!ok) throw new Error(message);
}
function fields(record, names, where) {
  for (const key of names.split(' ')) {
    check(typeof record?.[key] === 'string' && record[key].trim(), where + ': missing text for ' + key);
  }
}
function list(value, name) {
  check(Array.isArray(value), name + ' must be an array');
  return value;
}

function design(theme = {}) {
  const { accent = '#235aac', font = 'system-ui', radius = 12, source = 'Factory default' } = theme;
  fields({ accent, font, source }, 'accent font source', 'theme');
  check(/^#[a-f0-9]{6}$/i.test(accent), 'Expected #RRGGBB accent');
  check(/^[a-z0-9 ,_-]+$/i.test(font), 'Use local font names only');
  check(Number.isFinite(radius) && radius >= 0 && radius <= 24, 'Radius must be 0–24');
  // White foreground on a brand accent needs a contrast ratio of at least 4.5.
  const [r,g,b] = accent.slice(1).match(/../g).map(hex => {
    const x = parseInt(hex, 16) / 255;
    return x <= .04045 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4;
  });
  check(1.05 / (.2126*r + .7152*g + .0722*b + .05) >= 4.5, 'Choose a darker repository accent for white text');
  return { accent, font, radius, source };
}

function validateGraph(graph, name, opportunities) {
  const ids = new Set(), pairs = new Set();
  for (const node of list(graph.nodes, name + '.nodes')) {
    fields(node, 'id label description', name);
    check(/^[a-z][a-z0-9_-]*$/.test(node.id) && !ids.has(node.id), 'Invalid or duplicate id ' + node.id);
    ids.add(node.id);
    node.files ??= [];
    node.metrics ??= [];
    for (const file of list(node.files, node.id)) fields({ file }, 'file', node.id);
    for (const metric of list(node.metrics, node.id)) fields(metric, 'label value', node.id);
  }
  for (const edge of list(graph.edges, name + '.edges')) {
    fields(edge, 'from to label evidence', name);
    const pair = edge.from + ' → ' + edge.to;
    check(ids.has(edge.from) && ids.has(edge.to), 'Missing endpoint ' + pair);
    check(!pairs.has(pair), 'Combine duplicate dependencies ' + pair);
    pairs.add(pair);
  }
  for (const item of [...graph.nodes, ...graph.edges]) {
    const key = name + ' / ' + item.label;
    const flagged = ['low', 'medium', 'high'].includes(item.severity);
    check(flagged || ['unknown', 'healthy'].includes(item.severity), key + ': invalid severity');
    item.issues ??= [];
    check((list(item.issues, key).length > 0) === flagged, key + ': severity and issues disagree');
    for (const issue of item.issues) {
      fields(issue, 'category problem evidence action', key);
      issue.opportunity ??= null;
      check(issue.opportunity === null || opportunities.has(issue.opportunity), key + ': unknown opportunity');
    }
  }
  graph.stats = graphStats(graph);
}

async function render(run) {
  check(run && process.argv.length === 3, 'Usage: factory render debt-code <run-folder>');
  // Synced repositories keep the helper beside this script. Installed skills share it.
  const local = new URL('./projects-root.mjs', import.meta.url);
  const { projectsRoot } = await import(existsSync(local) ? local : '../../beerfac_4-dev/scripts/projects-root.mjs');
  const root = realpathSync(projectsRoot());
  const folder = realpathSync(run);
  check(dirname(folder) === join(root, '_debt-collector-code') && /^CDEBT-\d{8}-\d{4}-.+/.test(basename(folder)), 'Expected a code debt run in the projects folder');
  const read = file => readFileSync(join(folder, file), 'utf8');
  const report = read('debt-collector-report.md');
  const opportunities = new Set(Array.from(report.matchAll(/^## Opportunity (\d+):/gm), m => Number(m[1])));
  const data = JSON.parse(read('architecture.json'));
  fields(data, 'title scope limitations', 'architecture');
  data.theme = design(data.theme);
  validateGraph(data.current, 'current', opportunities);
  for (const change of list(data.changes, 'changes')) {
    fields(change, 'summary', 'change');
    check(opportunities.has(change.opportunity), 'Change needs a report opportunity');
  }
  data.proposed ??= data.current;
  validateGraph(data.proposed, 'proposed', opportunities);
  check(isDeepStrictEqual(data.current, data.proposed) === !data.changes.length, 'Explain graph differences through changes or omit the unchanged proposal');
  const template = readFileSync(new URL('debt-view.html', import.meta.url), 'utf8');
  const html = template.replace('__DATA__', () => JSON.stringify(data).replaceAll('<', '\\u003c'));
  const output = join(folder, 'architecture.html');
  const temp = output + '.' + process.pid;
  writeFileSync(temp, html, { flag: 'wx' });
  renameSync(temp, output);
  console.log(output);
}

try { await render(process.argv[2]); }
catch (error) { console.error(error.message); process.exitCode = 1; }
