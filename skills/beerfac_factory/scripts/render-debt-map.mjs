import { existsSync, lstatSync, readFileSync, realpathSync, renameSync, writeFileSync } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import { renderBlocks, renderMarkdown } from './debt-markdown.mjs';
import { graphStats } from './debt-graph.mjs';

function check(ok, message) {
  if (!ok) throw new Error(message);
}
// Reject unrecognized fields so hidden notes cannot travel inside the offline page.
function shape(record, allowed, where) {
  const keys = allowed.split(' ');
  check(record && typeof record === 'object' && !Array.isArray(record), where + ': expected an object');
  check(Object.keys(record).every(key => keys.includes(key)), where + ': unexpected field');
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
  shape(theme, 'accent font radius source', 'theme');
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
  shape(graph, 'nodes edges', name);
  const ids = new Set(), pairs = new Set();
  for (const node of list(graph.nodes, name + '.nodes')) {
    shape(node, 'id label description files metrics severity issues', name);
    fields(node, 'id label description', name);
    check(/^[a-z][a-z0-9_-]*$/.test(node.id) && !ids.has(node.id), 'Invalid or duplicate id ' + node.id);
    ids.add(node.id);
    node.files ??= [];
    node.metrics ??= [];
    for (const file of list(node.files, node.id)) fields({ file }, 'file', node.id);
    for (const metric of list(node.metrics, node.id)) {
      shape(metric, 'label value', node.id);
      fields(metric, 'label value', node.id);
    }
  }
  for (const edge of list(graph.edges, name + '.edges')) {
    shape(edge, 'from to label evidence severity issues', name);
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
      shape(issue, 'category problem evidence action opportunity', key);
      fields(issue, 'category problem evidence action', key);
      issue.opportunity ??= null;
      check(issue.opportunity === null || opportunities.has(issue.opportunity), key + ': unknown opportunity');
    }
  }
  graph.stats = graphStats(graph);
}

const profiles = new Map([
  ['code', ['C', 'architecture']],
  ['design', ['D', 'component-map']],
  ['tests', ['T', 'test-map']],
  ['security', ['S', 'control-map']]
]);

// Embed only the run's documented deliverables. Never collect raw logs, scanner
// output or other neighboring files. Source text is escaped by renderMarkdown.
function reportSections(kind, read) {
  const sources = [
    ['pipeline-input', 'Next action'],
    ...(kind === 'tests' ? [['baseline', 'Test baseline'], ['orientation', 'Test environment']] : []),
    ...(kind === 'security' ? [['threat-surface', 'Threat surface']] : []),
    ['adr-candidates', 'Proposed decisions'],
    ['fitness-functions', 'Verification checks'],
    ['evidence-index', 'Evidence and measurements'],
    ['packages', 'Implementation packages', true],
    ['execution-report', 'Execution results', true]
  ];
  const opportunities = new Set();
  const parts = [];
  for (const block of renderBlocks(read('debt-collector-report.md'))) {
    if (!parts.length || block.startsWith('<h2>')) parts.push([]);
    parts.at(-1).push(block);
  }
  let urgent = '', summary = '', details = '';
  for (const [index, blocks] of parts.entries()) {
    const part = blocks.join('\n');
    const match = part.match(/^<h2>Opportunity (\d+):/);
    if (match) {
      const id = Number(match[1]);
      check(Number.isSafeInteger(id) && id > 0 && !opportunities.has(id), 'Invalid or duplicate opportunity ' + id);
      opportunities.add(id);
      details += chapter('opportunity-' + id, '', part);
    } else if (kind === 'security' && /^<h2>Urgent Active Findings\s*<\/h2>/i.test(part)) {
      urgent += part;
    } else if (opportunities.size) {
      details += chapter('notes-' + index, '', part);
    } else summary += part;
  }
  check(kind !== 'security' || urgent, 'Missing ## Urgent Active Findings in security report');
  for (const [id, title, optional] of sources) {
    const markdown = read(id + '.md', optional);
    if (markdown) details += chapter(id, title, renderMarkdown(markdown));
  }
  const overview = (urgent ? chapter('urgent', '', urgent) : '') +
    (summary ? chapter('summary', 'Review summary', summary) : '');
  return { overview, details, opportunities };
}

function chapter(id, title, content) {
  // The page owns h1. Keep source titles and nest their sections under the chapter.
  const offset = content.includes('<h1>') ? 2 : 1;
  content = content.replace(/<(\/?)h([1-6])>/g, (_, slash, level) => {
    const depth = title ? Number(level) + offset : Math.max(2, Number(level));
    return '<' + slash + 'h' + Math.min(6, depth) + '>';
  });
  return '<section class="panel chapter" id="' + id + '">' +
    (title ? '<h2>' + title + '</h2>' : '') + content + '</section>\n';
}

async function render(kind, run) {
  check(profiles.has(kind) && run && process.argv.length === 4, 'Usage: factory render debt-{code,design,tests,security} <run-folder>');
  const [prefix, file] = profiles.get(kind);
  // Synced repositories keep the helper beside this script. Installed skills share it.
  const local = new URL('./projects-root.mjs', import.meta.url);
  const { projectsRoot } = await import(existsSync(local) ? local : '../../beerfac_4-dev/scripts/projects-root.mjs');
  const root = realpathSync(projectsRoot());
  const folder = realpathSync(run);
  check(dirname(folder) === join(root, '_debt-collector-' + kind) && basename(folder).startsWith(prefix) && /^[CDTS]DEBT-\d{8}-\d{4}-.+/.test(basename(folder)), 'Expected a matching debt run in the projects folder');
  function read(name, optional = false) {
    const path = join(folder, name);
    const stat = lstatSync(path, { throwIfNoEntry: false });
    if (!stat && optional) return null;
    check(stat?.isFile(), 'Missing or unsafe report source: ' + name);
    const source = readFileSync(path, 'utf8');
    check(source.trim(), 'Empty report source: ' + name);
    return source;
  }
  const { overview, details, opportunities } = reportSections(kind, read);
  const data = JSON.parse(read(file + '.json'));
  shape(data, 'title scope limitations theme current proposed changes', file);
  fields(data, 'title scope limitations', file);
  data.kind = kind;
  data.theme = design(data.theme);
  validateGraph(data.current, 'current', opportunities);
  for (const change of list(data.changes, 'changes')) {
    shape(change, 'opportunity summary', 'change');
    fields(change, 'summary', 'change');
    check(opportunities.has(change.opportunity), 'Change needs a report opportunity');
  }
  if (data.proposed == null) data.proposed = data.current;
  else validateGraph(data.proposed, 'proposed', opportunities);
  check(isDeepStrictEqual(data.current, data.proposed) === !data.changes.length, 'Explain graph differences through changes or omit the unchanged proposal');
  const template = readFileSync(new URL('debt-view.html', import.meta.url), 'utf8');
  const slots = { overview, details, data: JSON.stringify(data).replaceAll('<', '\\u003c') };
  const html = template.replace(/__(overview|details|data)__/g, (_, key) => slots[key]);
  const output = join(folder, file + '.html');
  const temp = output + '.' + process.pid;
  writeFileSync(temp, html, { flag: 'wx' });
  renameSync(temp, output);
  console.log(output);
}

try { await render(...process.argv.slice(2)); }
catch (error) { console.error(error.message); process.exitCode = 1; }
