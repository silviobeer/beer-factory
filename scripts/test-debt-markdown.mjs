import assert from 'node:assert/strict';
import { renderBlocks, renderMarkdown } from '../skills/beerfac_factory/scripts/debt-markdown.mjs';

const report = renderMarkdown([
  '# Report',
  'Scope & findings',
  '## Opportunity 1: Preserve the rule',
  '**Risk:** low',
  '**Evidence:** `a.ts:14`',
  '### Plan',
  '1. First',
  '   - [x] Tested',
  '   - [ ] Review',
  '2. Second',
  '> **Important**',
  '> ## No top-level heading',
  '---',
  'Suite | Result',
  ':--- | ---:',
  'Unit | pass \\| retried',
  '',
  '| Target | Cost |',
  '| --- | --- |',
  '| `x` | *small* |',
].join('\r\n'));
assert.match(report, /^<h1>Report<\/h1>\n<p>Scope &amp; findings<\/p>/);
assert.deepEqual(report.match(/^<h2>.*$/gm), ['<h2>Opportunity 1: Preserve the rule</h2>']);
assert.match(report, /<strong>Risk:<\/strong> low<br><strong>Evidence:<\/strong> <code>a.ts:14<\/code>/);
assert.match(report, /<ol>\s*<li>First\s*<ul>\s*<li class="task">☑ Tested<\/li>\s*<li class="task">☐ Review<\/li>\s*<\/ul><\/li>\s*<li>Second<\/li>\s*<\/ol>/);
assert.match(report, /<blockquote><p><strong>Important<\/strong>/);
assert.match(report, /<hr>/);
assert.match(report, /<th>Suite<\/th><th>Result<\/th>/);
assert.match(report, /<td>Unit<\/td><td>pass \| retried<\/td>/);
assert.match(report, /<td><code>x<\/code><\/td><td><em>small<\/em><\/td>/);
assert.equal(renderMarkdown('4. Do it'), '<ol start="4">\n<li>Do it</li>\n</ol>');

const hostile = renderMarkdown([
  '[guide](javascript:alert(1)) ![img](https://example.org/image)',
  '<img src=x onerror=alert(1)>',
  '````html',
  '</script> **literal**',
  '```',
  '````',
  '## Next',
  '~~~',
  '<script>foo()</script>',
].join('\n'));
assert.doesNotMatch(hostile, /<(?:a |img|script|\/script)/i);
assert.match(hostile, /guide \(javascript:alert\(1\)\)/);
assert.match(hostile, /<pre><code>&lt;\/script&gt; \*\*literal\*\*\n```<\/code><\/pre>\n<h2>Next<\/h2>/);
assert.match(hostile, /&lt;script&gt;foo\(\)&lt;\/script&gt;<\/code><\/pre>$/);
assert.match(renderMarkdown('>'.repeat(10000) + '<img>'), /&lt;img&gt;/);
assert.equal(renderMarkdown(''), '');

assert.deepEqual(renderBlocks('## Opportunity 1: A\n---\n> ## Note'), [
  '<h2>Opportunity 1: A</h2>', '<hr>', '<blockquote><h3>Note</h3></blockquote>'
]);
