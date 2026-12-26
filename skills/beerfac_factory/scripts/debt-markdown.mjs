// The debt report templates need only a small Markdown subset. All source text,
// including raw HTML and link targets, stays inert in the standalone report.
function escape(text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}

function inline(text) {
  return escape(text).replace(/`([^`]+)`|\*\*([^*]+)\*\*|\*([^*]+)\*|!?\[([^\]]+)\]\(([^)]+)\)/g,
    (_, code, bold, italic, label, target) => {
      if (code) return '<code>' + code + '</code>';
      if (bold) return '<strong>' + bold + '</strong>';
      if (italic) return '<em>' + italic + '</em>';
      return label + ' (' + target + ')';
    });
}

function cells(line) {
  const row = line.trim().replace(/^\|/, '').replace(/(?<!\\)\|$/, '');
  return row.split(/(?<!\\)\|/).map(cell => cell.trim().replaceAll('\\|', '|'));
}

function table(header, rows) {
  const row = (line, tag) => '<tr>' + cells(line).map(cell =>
    '<' + tag + '>' + inline(cell) + '</' + tag + '>').join('') + '</tr>';
  return '<div class="table-scroll"><table><thead>' + row(header, 'th') +
    '</thead><tbody>' + rows.map(line => row(line, 'td')).join('') + '</tbody></table></div>';
}

const bullet = /^(\s*)([-+*]|\d+[.)])\s+(.*)$/;
const fence = /^\s*(`{3,}|~{3,})/;
const heading = /^\s*(#{1,6})\s+(.+)$/;
const quote = /^\s*> ?/;
const rule = /^\s*(?:-{3,}|\*{3,}|_{3,})\s*$/;

function blocks(lines, depth) {
  if (depth > 24) return '<pre>' + escape(lines.join('\n')) + '</pre>';
  let i = 0;
  const out = [];
  const isTable = () => lines[i].includes('|') && lines[i + 1]?.includes('|') &&
    cells(lines[i + 1]).every(cell => /^:?-+:?$/.test(cell));

  function list(first) {
    const indent = first[1].length;
    const ordered = /^\d/.test(first[2]);
    const tag = ordered ? 'ol' : 'ul';
    const start = ordered ? parseInt(first[2], 10) : 1;
    out.push(start === 1 ? '<' + tag + '>' : '<ol start="' + start + '">');
    while (i < lines.length) {
      const match = lines[i].match(bullet);
      if (!match || match[1].length !== indent || ordered !== /^\d/.test(match[2])) break;
      i++;
      const task = match[3].match(/^\[([xX ])\]\s+/);
      const body = [task ? match[3].slice(task[0].length) : match[3]];
      while (i < lines.length && (!lines[i].trim() || lines[i].search(/\S/) > indent)) {
        body.push(lines[i++].slice(indent + 1));
      }
      const mark = task ? (task[1] === ' ' ? '☐ ' : '☑ ') : '';
      const content = blocks(body, depth + 1).replace(/^<p>(.*?)<\/p>/, '$1');
      out.push((task ? '<li class="task">' : '<li>') + mark + content + '</li>');
    }
    out.push('</' + tag + '>');
  }

  while (i < lines.length) {
    const line = lines[i];
    const opening = line.match(fence);
    const title = line.match(heading);
    const item = line.match(bullet);
    if (!line.trim()) { i++; continue; }
    if (opening) {
      const end = new RegExp('^\\s*' + opening[1][0] + '{' + opening[1].length + ',}\\s*$');
      const start = ++i;
      while (i < lines.length && !end.test(lines[i])) i++;
      out.push('<pre><code>' + escape(lines.slice(start, i).join('\n')) + '</code></pre>');
      i++;
    } else if (title) {
      const tag = 'h' + (depth ? Math.max(3, title[1].length) : title[1].length);
      out.push('<' + tag + '>' + inline(title[2]) + '</' + tag + '>');
      i++;
    } else if (rule.test(line)) {
      out.push('<hr>');
      i++;
    } else if (quote.test(line)) {
      const body = [];
      while (i < lines.length && quote.test(lines[i])) body.push(lines[i++].replace(quote, ''));
      out.push('<blockquote>' + blocks(body, depth + 1) + '</blockquote>');
    } else if (item) {
      list(item);
    } else if (isTable()) {
      i += 2;
      const start = i;
      while (i < lines.length && lines[i].includes('|')) i++;
      out.push(table(line, lines.slice(start, i)));
    } else {
      const body = [inline(lines[i++])];
      while (i < lines.length && lines[i].trim() && !heading.test(lines[i]) &&
        !fence.test(lines[i]) && !bullet.test(lines[i]) && !quote.test(lines[i]) &&
        !rule.test(lines[i]) && !isTable()) body.push(inline(lines[i++]));
      out.push('<p>' + body.join('<br>') + '</p>');
    }
  }
  return depth === 0 ? out : out.join('\n');
}

export function renderBlocks(text) {
  return blocks(text.split(/\r\n?|\n/), 0);
}

export function renderMarkdown(text) {
  return renderBlocks(text).join('\n');
}
