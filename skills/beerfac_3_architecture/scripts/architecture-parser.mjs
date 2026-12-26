// Pure architecture reader. Line numbers always refer to the original source.
import { fenceMask, tableRows } from "./document-parser.mjs";

export const ITEM_SECTIONS = { "Cross-Cutting Tech Decisions": "Decision", "Key Flows": "Flow" };

export function parseArchitecture(text) {
  const lines = text.split(/\r?\n/);
  const fenced = fenceMask(lines);
  const sections = [];
  lines.forEach((line, i) => {
    if (fenced[i]) return;
    if (line.startsWith("## ")) sections.push({ heading: line.slice(3).trim(), line: i + 1, lines: [], positions: [], items: [] });
    else if (sections.length) {
      sections.at(-1).lines.push(line);
      sections.at(-1).positions.push(i + 1);
    }
  });
  return sections;
}

// The compiler's existing local rules, shared with the stricter document gate.
export function validateArchitectureItems(sections, file) {
  const fail = (line, message) => { throw new Error(`${file}:${line}: ${message}`); };
  return sections.map(section => {
    const { heading, lines, positions } = section;
    const kind = Object.entries(ITEM_SECTIONS).find(([h]) => heading.startsWith(h))?.[1];
    if (!kind) return section;
    const items = [];
    lines.forEach((line, i) => {
      if (line.startsWith("### ")) {
        const head = line.match(new RegExp(`^### (${kind} \\d+):\\s*(.*)$`));
        if (!head) fail(positions[i], `'${line}' under ## ${heading} must read '### ${kind} N: <title>'`);
        items.push({ id: head[1], title: head[2].trim(), line: positions[i], fields: {} });
        return;
      }
      const field = line.match(/^\*\*(Affects|Summary|Changes baseline):\*\*\s*(.*)$/);
      if (!field) return;
      if (!items.length) fail(positions[i], `**${field[1]}:** under ## ${heading} appears before any '### ${kind} N: <title>' item`);
      const key = field[1] === "Changes baseline" ? "baseline" : field[1].toLowerCase();
      const item = items.at(-1);
      if (item[key] !== undefined) fail(positions[i], `${item.id} has two **${field[1]}:** lines`);
      item[key] = field[2].trim();
      item.fields[key] = positions[i];
      if (key === "baseline" && !item[key]) fail(positions[i], `${item.id} **Changes baseline:** must be nonempty`);
    });
    const uncommented = lines.join("\n").replace(/<!--[\s\S]*?-->/g, "").trim();
    if (!items.length && uncommented)
      fail(section.line, `## ${heading} has content but no '### ${kind} N: <title>' items — implementers would get none of it`);
    for (const d of items) {
      if (!d.title) fail(d.line, `${d.id} needs a title`);
      if (!d.summary || !d.affects) fail(d.line, `${d.id} needs both an **Affects:** and a **Summary:** line`);
      if (!/\ball\b/i.test(d.affects) && !/PRD-\d+/.test(d.affects))
        fail(d.fields.affects, `${d.id} **Affects:** names no PRD-n and not 'all' — it would reach no wave`);
    }
    return { ...section, items };
  });
}

// `## Release Plan`: one row per step, `Step | Phase | Where | Action | Owner | Verify | Rollback`.
// `code` steps ship in the PROJ's own commits (wave plan tasks); the other phases are
// done around the deploy by their owner and reach the PR body as a checklist.
export const RELEASE_PHASES = ["code", "pre-deploy", "deploy", "post-deploy"];
export const RELEASE_COLUMNS = ["Step", "Phase", "Where", "Action", "Owner", "Verify", "Rollback"];
export function releasePlan(sections) {
  const section = sections.find(s => s.heading === "Release Plan");
  if (!section) return null;
  const steps = tableRows(section).map(({ line, cells }) => ({ line, cells, ...Object.fromEntries(RELEASE_COLUMNS.map((c, i) => [c.toLowerCase(), cells[i] ?? ""])) }));
  return { line: section.line, steps };
}
