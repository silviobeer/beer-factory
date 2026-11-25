// Pure document readers; importing this module performs no I/O.
export function slice(text, heading) {
  const lines = text.split("\n");
  const escaped = heading.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const own = new RegExp(`^## ${escaped}(?::|\\s|$)`);
  const starts = [];
  let fence = null, end = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].replace(/\r$/, "");   // CRLF plans: match without the CR, output stays byte-exact
    // CommonMark: a fence closes only on the same char, at least as long, bare.
    const [, marker, info] = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/) ?? [];
    if (marker && !fence) fence = marker;
    else if (marker && marker[0] === fence[0] && marker.length >= fence.length && !info.trim()) { fence = null; continue; }
    if (fence || !line.startsWith("## ")) continue;
    if (own.test(line)) starts.push(i);
    else if (starts.length === 1 && end === null) end = i;
  }
  if (starts.length !== 1) {
    throw Object.assign(new Error(`${heading} has ${starts.length} sections (need exactly 1)`), { count: starts.length });
  }
  return lines.slice(starts[0], end ?? lines.length).join("\n").replace(/\s*$/, "\n");
}

const clean = (value) => value.trim().replace(/^`|`$/g, "");
export function fenceMask(lines) {
  let fence = null;
  return lines.map((line) => {
    const [, indent, marker, info] = line.match(/^( {0,3})(`{3,}|~{3,})(.*)$/) ?? [];
    if (marker && !fence) { fence = { marker, indent: indent.length }; return fence; }
    if (marker && marker[0] === fence?.marker[0] && marker.length >= fence.marker.length && !info.trim()) { const closed = fence; fence = null; return closed; }
    return fence ?? false;
  });
}

// Data rows of a Markdown table inside a section ({ lines, positions }), with their source
// line. The header row (the one above a |---| separator) and the separators are skipped.
// Cells split on unescaped pipes only; `\\|` inside a cell reads as a literal `|`.
export function tableRows(section) {
  const rows = section.lines.map((text, i) => ({ text: text.trim(), line: section.positions[i] })).filter(r => r.text.startsWith("|"));
  const separator = (r) => /^\|(\s*:?-{3,}:?\s*\|)+$/.test(r?.text ?? "");
  return rows.filter((r, i) => !separator(r) && !separator(rows[i + 1]))
    .map(r => ({ line: r.line, cells: r.text.replace(/^\|/, "").replace(/(?<!\\)\|$/, "").split(/(?<!\\)\|/).map(c => c.trim().replace(/\\\|/g, "|")) }));
}

const cells = (line) => line.trim().replace(/^\||\|$/g, "").split("|").map((cell) => cell.trim());

// Rows of the `## User Stories in this Wave` table with raw (trimmed) cells, or null
// without such a table. Columns resolve by header name; a missing column is undefined.
// The lower-cased header names are on the (non-enumerable) `columns` property.
export function parseStoryTable(text) {
  const lines = text.split(/\r?\n/);
  const fenced = fenceMask(lines);
  const live = (i) => !fenced[i];
  const heading = lines.findIndex((line, i) => live(i) && /^## User Stories in this Wave\s*$/.test(line));
  if (heading < 0) return null;
  let head = heading + 1;
  while (head < lines.length && !(live(head) && /^(\||## )/.test(lines[head]))) head++;
  if (!lines[head]?.startsWith("|") || !live(head + 1) || !/^\|?[\s:|-]*-[\s:|-]*$/.test(lines[head + 1] ?? "")) return null;
  const names = cells(lines[head]).map((name) => name.toLowerCase().replace(/\s+/g, " "));
  const column = (name) => names.indexOf(name);
  const col = { id: column("us id"), scope: column("scope"), agentType: column("agent type"), complexity: column("complexity"), canStart: column("can start when") };
  const rows = Object.defineProperty([], "columns", { value: names });
  for (let i = head + 2; i < lines.length && live(i) && lines[i].startsWith("|"); i++) {
    const row = cells(lines[i]);
    const pick = (index) => (index < 0 ? undefined : row[index]);
    rows.push({ id: pick(col.id), scope: pick(col.scope), agentType: pick(col.agentType), complexity: pick(col.complexity), canStart: pick(col.canStart), line: i + 1 });
  }
  return rows;
}

const PLAN_FORMAT = {
  story: /^## (PROJ-[A-Za-z0-9-]+-(?:PRD-\d+|ENG)-US-\d+)(?::|\s|$)/,
  ac: /^- \[.\] ([A-Za-z0-9][A-Za-z0-9._-]*AC-[A-Za-z0-9._-]+):\s*(.*)$/,
};
// A PRD file in 2_PRDs/: every Markdown file except beerfac_review-reconcile's records there
// (`<stem>-review-decisions.md`, per PRD or per round, and `review-changelog.md`).
export const isPrdFile = name => name.endsWith(".md") && !name.endsWith("-review-decisions.md") && name !== "review-changelog.md";

// PRDs (beerfac_2_requirements-engineer template): `### US-<Z>: …` (or `## US-<Z> — …`), `- [ ] AC-<N>: …`.
export const PRD_FORMAT = {
  story: /^#+ (US-\d+)(?!\d)/,
  ac: /^- \[.\] (AC-[A-Za-z0-9._-]+):\s*(.*)$/,
};

// Product and declared external engineering story sections (default: `## PROJ-<X>-PRD-<Y>-US-<Z>`) with Scope/Agent, Split and ACs, raw and in
// file order. A section ends at the next heading of the same or a higher level; an AC runs until the
// next AC line, heading, `**Label:**` line, `---` rule or unindented code fence. A fence indented by
// two or more spaces belongs to the list item and stays part of the AC text.
export function parseStories(text, format = PLAN_FORMAT) {
  const rawLines = text.split("\n");
  const lines = rawLines.map(line => line.replace(/\r$/, ""));
  const fenced = fenceMask(lines);
  const stories = [];
  let story = null, ac = null, literal = null;
  const closeAc = () => {
    if (ac && !ac.externalLiteral) ac.text = ac.text.replace(/\n+$/, "");
    ac = null;
  };
  lines.forEach((line, i) => {
    if (literal) {
      const marker = line.match(/^ {0,3}(`{3,}|~{3,})\s*$/)?.[1];
      if (marker && marker[0] === literal.marker[0] && marker.length >= literal.marker.length) {
        ac.text = rawLines.slice(literal.start, i).join("\n");
        ac.literalEndLine = i + 1;
        literal = null;
        closeAc();
      }
      return;
    }
    const marker = format === PLAN_FORMAT && ac && i === ac.line && ac.text === "" && line.match(/^(`{3,}|~{3,})external-ac\s*$/)?.[1];
    if (marker) {
      ac.externalLiteral = true;
      literal = { marker, start: i + 1 };
      return;
    }
    if (fenced[i]) {
      if (ac && fenced[i].indent >= 2) ac.text += `\n${line.replace(/\s+$/, "")}`;
      else closeAc();
      return;
    }
    const level = line.match(/^(#+)\s/)?.[1].length;
    const id = level && line.match(format.story)?.[1];
    if (id || (story && level <= story.level)) {
      closeAc();
      story = id ? { id, heading: line.replace(/^#+\s*/, "").trim(), line: i + 1, level, scope: null, agent: null, split: null, acs: [] } : null;
      if (story) stories.push(story);
      return;
    }
    if (!story) return;
    const acMatch = line.match(format.ac);
    if (acMatch) {
      closeAc();
      ac = { id: acMatch[1], text: acMatch[2].replace(/\s+$/, ""), line: i + 1 };
      story.acs.push(ac);
      return;
    }
    const boundary = /^#|^\*\*[^*]+:\*\*|^---+\s*$/.test(line);
    if (boundary) closeAc();
    const scope = line.match(/^\*\*Scope:\*\*\s*(.*)$/);
    if (scope && story.scope === null) {
      const [name, ...agent] = scope[1].split(/→|->/);
      story.scope = name.trim();
      story.agent = agent.length ? agent.join("→").trim() : null;
    }
    const split = line.match(/^\*\*Split:\*\*\s*`?([^\s+`]+)/);
    if (split && story.split === null) story.split = split[1];
    if (ac && !boundary) ac.text += `\n${line.replace(/\s+$/, "")}`;
  });
  if (literal) throw new Error(`unterminated external-ac literal at line ${literal.start}`);
  closeAc();
  return stories;
}

const ROLES = ["implementer", "frontend-implementer", "backend-implementer"];
const ROLE_ALIASES = { "fullstack-implementer": "implementer", "full-stack-implementer": "implementer" };
const SIMPLE_SCOPES = ["frontend", "backend", "full-stack"];
const SPLITS = ["none", "contract", "fan-out"];
const normalizeRole = (value) => {
  const role = clean(value).replace(/^skillchain-/, "");
  return ROLE_ALIASES[role] ?? role;
};

// One record per story of a wave plan: the worker role comes from the table's
// `Agent Type` column (normalized), checked fail-closed against the story
// sections. A plan without that column (legacy) maps every story to
// `implementer` with `fallback: true`. Throws an Error naming story and plan.
export function resolveStories(text, planFile) {
  const fail = (id, message) => { throw new Error(`${planFile}: ${id}: ${message}`); };
  const stories = parseStories(text);
  const sections = new Map();
  for (const story of stories) {
    if (sections.has(story.id)) fail(story.id, `duplicate story section (lines ${sections.get(story.id).line} and ${story.line})`);
    sections.set(story.id, story);
  }
  const splitOf = (story) => {
    const split = story.split === null ? "none" : clean(story.split).toLowerCase();
    if (!SPLITS.includes(split)) fail(story.id, `unsupported **Split:** '${story.split}' (expected ${SPLITS.join("|")})`);
    return split;
  };
  const rows = parseStoryTable(text);
  if (!rows?.columns.includes("agent type")) {
    if (stories.length === 0) fail("-", "no story table with an Agent Type column and no story section");
    return stories.map((story) => {
      const row = rows?.find((entry) => clean(entry.id ?? "") === story.id);
      return { id: story.id, scope: story.scope, role: "implementer", agentType: null, complexity: row?.complexity ?? null, canStart: row?.canStart ?? null, split: splitOf(story), fallback: true };
    });
  }
  const resolved = new Map();
  for (const row of rows) {
    const id = clean(row.id ?? "");
    if (resolved.has(id)) fail(id, `duplicate row in the story table (line ${row.line})`);
    const section = sections.get(id);
    if (!section) fail(id, `story table row (line ${row.line}) has no story section`);
    const role = normalizeRole(row.agentType ?? "");
    if (!ROLES.includes(role)) fail(id, `unsupported Agent Type '${row.agentType ?? "(missing cell)"}' (one of ${ROLES.join(", ")}, optional skillchain- prefix)`);
    // Only the first token after the arrow is the agent; trailing prose
    // ("→ implementer. Backend scope shipped in Wave 2.") is not compared.
    const sectionRole = section.agent === null ? null : normalizeRole(section.agent.split(/[\s.(,;]/)[0]);
    if (ROLES.includes(sectionRole) && sectionRole !== role)
      fail(id, `Agent Type '${row.agentType}' contradicts the section's **Scope:** agent '${section.agent}'`);
    const tableScope = clean(row.scope ?? "").toLowerCase();
    const sectionScope = (section.scope ?? "").toLowerCase();
    if (SIMPLE_SCOPES.includes(tableScope) && SIMPLE_SCOPES.includes(sectionScope) && tableScope !== sectionScope)
      fail(id, `table Scope '${tableScope}' contradicts the section's **Scope:** '${sectionScope}'`);
    const split = splitOf(section);
    if (split === "contract" && [tableScope, sectionScope].some((scope) => scope === "frontend" || scope === "backend"))
      fail(id, `Split: contract contradicts the single-sided Scope '${[tableScope, sectionScope].find((scope) => scope === "frontend" || scope === "backend")}'`);
    resolved.set(id, { id, scope: clean(row.scope ?? "") || section.scope, role, agentType: clean(row.agentType), complexity: row.complexity ?? null, canStart: row.canStart ?? null, split });
  }
  for (const story of stories) if (!resolved.has(story.id)) fail(story.id, "story section has no row in the story table");
  return stories.map((story) => resolved.get(story.id));
}

// ---------------------------------------------------------------------------------------------
// Markdown headings, anchors and the `## Open Questions` block (item format: beerfac_1_concept/SKILL.md,
// "Open Questions"). Pure readers like the functions above: text in, data out, no I/O.
// ---------------------------------------------------------------------------------------------

// GitHub-style slug of rendered heading text: drop a trailing `{#anchor}`, link syntax, `*` and
// backticks; lower-case; keep letters, marks, numbers, `_`, space and `-`; each space becomes `-`.
export function slugify(title) {
  return title
    .replace(/\s*\{#[a-z0-9-]+\}\s*$/, "")
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/[*`]/g, "")
    .trim().toLowerCase()
    .replace(/[^\p{L}\p{M}\p{N}\p{Pc} -]/gu, "")
    .replace(/ /g, "-");
}

// Headings outside fenced code: [{ level, title, line (1-based), end }]; `end` is the last line of the
// section (the line before the next heading of the same or a higher level, else the last line).
export function parseHeadings(text) {
  const lines = text.split("\n").map(line => line.replace(/\r$/, ""));
  const fenced = fenceMask(lines);
  const found = [];
  lines.forEach((line, i) => {
    if (fenced[i]) return;
    const match = line.match(/^(#{1,6}) (.*?)\s*$/);
    if (match) found.push({ level: match[1].length, title: match[2], line: i + 1 });
  });
  found.forEach((heading, k) => {
    const next = found.slice(k + 1).find(other => other.level <= heading.level);
    heading.end = next ? next.line - 1 : lines.length;
  });
  return found;
}

// Anchors a link `file.md#anchor` can name: heading slugs (repeated slugs get -1, -2, ...), explicit
// `{#anchor}` ids, and the lower-case ID of every question item (`q-17-04`).
export function headingAnchors(text) {
  const seen = new Map(), anchors = new Set();
  for (const heading of parseHeadings(text)) {
    const explicit = heading.title.match(/\{#([a-z0-9-]+)\}\s*$/);
    if (explicit) { anchors.add(explicit[1]); continue; }
    const base = slugify(heading.title);
    const count = seen.get(base) ?? 0;
    seen.set(base, count + 1);
    anchors.add(count === 0 ? base : `${base}-${count}`);
  }
  for (const match of text.matchAll(/^- \[[ x]\] (Q-\d+-\d+)\b/gm)) anchors.add(match[1].toLowerCase());
  return anchors;
}

// The closed list of `ask:` roles of an open question.
export const OPEN_QUESTION_ROLES = ["product-owner", "stakeholder", "customer-success", "developer", "ux", "qa", "security", "ops"];
// The closed list of the optional `via:` field: how the question gets resolved.
export const OPEN_QUESTION_VIAS = ["research", "prototype", "grill", "task"];

// The `## Open Questions` block of one document. The heading must match exactly: `slice(text, "Open
// Questions")` would also take `## Open Questions About The Existing State`.
// Returns { present, count, blocks, items, strayLines, none, noneLine }:
//   count      number of blocks (a second one is a finding of the caller)
//   items      one record per question of the FIRST block: { line, raw, box, id, proj, nn, role, via, text,
//              answered, date, ref, anchor, problems }; `via` is null when the optional field is absent;
//              `problems` lists { code, message } for the grammar rules (OQ-MALFORMED-LINE, OQ-BAD-ID,
//              OQ-MISSING-ASK, OQ-UNKNOWN-ROLE, OQ-UNKNOWN-VIA, OQ-MISSING-TEXT, OQ-ANSWERED-INCOMPLETE);
//              the checks that need the PROJ number or other files are the caller's
//   strayLines lines that are neither item, continuation, comment, `###` heading nor `None.` (every line of
//              a fenced code block inside the block counts)
//   none       the block holds the line `None.`
export function parseOpenQuestions(text) {
  const lines = text.split("\n").map(line => line.replace(/\r$/, ""));
  const fenced = fenceMask(lines);
  const starts = [];
  lines.forEach((line, i) => { if (!fenced[i] && /^## Open Questions\s*$/.test(line)) starts.push(i); });
  const result = { present: starts.length > 0, count: starts.length, blocks: starts.map(i => i + 1), items: [], strayLines: [], none: false, noneLine: null };
  if (!starts.length) return result;
  let end = lines.length;
  for (let i = starts[0] + 1; i < lines.length; i++) if (!fenced[i] && /^#{1,2} /.test(lines[i])) { end = i; break; }
  const raws = [];
  let comment = false, current = null;
  const flush = () => { if (current) { raws.push(current); current = null; } };
  for (let i = starts[0] + 1; i < end; i++) {
    const line = lines[i];
    if (fenced[i]) { flush(); result.strayLines.push({ line: i + 1, text: line }); continue; } // the block is data: no code fences
    if (comment) { if (line.includes("-->")) comment = false; continue; }
    if (/^\s*<!--/.test(line)) { flush(); if (!line.includes("-->")) comment = true; continue; }
    if (!line.trim()) { flush(); continue; }
    if (/^### /.test(line)) { flush(); continue; }
    if (/^None\.\s*$/.test(line)) { flush(); result.none = true; result.noneLine = i + 1; continue; }
    if (/^- /.test(line)) { flush(); current = { text: line.trimEnd(), line: i + 1 }; continue; }
    if (current && /^ {2,}\S/.test(line)) { current.text += " " + line.trim(); continue; }
    flush();
    result.strayLines.push({ line: i + 1, text: line });
  }
  flush();
  result.items = raws.map(parseQuestionItem);
  return result;
}

const SEPARATOR = " · ";
function parseQuestionItem(raw) {
  const item = { line: raw.line, raw: raw.text, box: null, id: null, proj: null, nn: null, role: null, via: null, text: null, answered: false, date: null, ref: null, anchor: null, problems: [] };
  const problem = (code, message) => item.problems.push({ code, message });
  const box = raw.text.match(/^- \[(.)\] (.*)$/);
  if (!box || !" x".includes(box[1])) { problem("OQ-MALFORMED-LINE", "checkbox must be `[ ]` or `[x]` (lower-case x)"); return item; }
  if (raw.text.includes("\t")) { problem("OQ-MALFORMED-LINE", "tabs are not allowed in a question line"); return item; }
  item.box = box[1];
  item.answered = box[1] === "x";
  const parts = box[2].split(SEPARATOR);
  const idMatch = parts[0].match(/^Q-([1-9]\d*)-(\d+)$/);
  if (!idMatch) {
    const separator = parts[0].match(/^Q-[1-9]\d*-\d+\s+\S/);
    if (separator) problem("OQ-MALFORMED-LINE", `fields are separated by " · " (U+00B7 with one space on each side): ${parts[0].slice(0, 60)}`);
    else problem("OQ-BAD-ID", `bad question id (need Q-<proj>-<nn>, e.g. Q-17-04): ${parts[0].slice(0, 60)}`);
    return item;
  }
  const nn = Number(idMatch[2]);
  if (nn < 1 || idMatch[2] !== String(nn).padStart(2, "0")) { problem("OQ-BAD-ID", `number must be >= 1 and zero-padded to at least two digits, no longer: ${parts[0]}`); return item; }
  item.proj = Number(idMatch[1]);
  item.nn = nn;
  item.id = parts[0];
  item.anchor = parts[0].toLowerCase();
  if (parts.length < 2 || !/^ask:/.test(parts[1])) { problem("OQ-MISSING-ASK", `${item.id}: missing \`ask: <role>\` field`); return item; }
  const role = parts[1].replace(/^ask:\s*/, "").trim();
  item.role = role;
  if (!role) problem("OQ-MISSING-ASK", `${item.id}: empty ask role`);
  else if (!OPEN_QUESTION_ROLES.includes(role)) problem("OQ-UNKNOWN-ROLE", `${item.id}: role "${role}" is not in the closed list (${OPEN_QUESTION_ROLES.join(", ")})`);
  let next = 2;
  if (/^via:/.test(parts[2] ?? "")) {
    item.via = parts[2].replace(/^via:\s*/, "").trim();
    if (!OPEN_QUESTION_VIAS.includes(item.via)) problem("OQ-UNKNOWN-VIA", `${item.id}: via "${item.via}" is not in the closed list (${OPEN_QUESTION_VIAS.join(", ")})`);
    next = 3;
  }
  item.text = parts[next]?.trim() ?? "";
  if (!item.text) problem("OQ-MISSING-TEXT", `${item.id}: missing question text`);
  const tail = parts.slice(next + 1);
  if (item.answered) {
    const answered = tail[0]?.match(/^answered: (\d{4}-\d{2}-\d{2})$/);
    const ref = tail[1]?.match(/^ref: (\S.*)$/);
    if (!answered || !ref || tail.length !== 2) problem("OQ-ANSWERED-INCOMPLETE", `${item.id}: an answered question needs exactly \`answered: YYYY-MM-DD · ref: <target>\` after the text`);
    else {
      const parsed = new Date(`${answered[1]}T00:00:00Z`);
      if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== answered[1]) problem("OQ-ANSWERED-INCOMPLETE", `${item.id}: invalid date ${answered[1]}`);
      else { item.date = answered[1]; item.ref = ref[1].trim(); }
    }
  } else if (tail.length) problem("OQ-MALFORMED-LINE", `${item.id}: an open question ends after its text (answered/ref only on [x] items)`);
  return item;
}
