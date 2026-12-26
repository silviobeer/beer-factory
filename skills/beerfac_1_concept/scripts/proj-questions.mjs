// Open Questions of a whole PROJ folder: parse every carrier document, check the item grammar, the PROJ
// number, ID uniqueness across the PROJ and that the `ref` of every answered question resolves.
// Used by `factory check concept --profile proj`.
import fs from "node:fs";
import path from "node:path";
import { headingAnchors, isPrdFile, parseOpenQuestions } from "./document-parser.mjs";

const read = (file) => fs.readFileSync(file, "utf8").replace(/\r\n/g, "\n");

// The documents that may carry a `## Open Questions` block, relative to the PROJ folder, in stable order.
function carrierFiles(projDir, proj) {
  const out = [];
  const push = (rel) => { if (fs.existsSync(path.join(projDir, rel))) out.push(rel); };
  push("0_context/seed.md");
  push(`1_concept/PROJ-${proj}-concept.md`);
  push("1b_visual-companion/layout-decision.md");
  push("1d_prototypes/implementation-handoff.md");
  const prds = path.join(projDir, "2_PRDs");
  if (fs.existsSync(prds) && fs.statSync(prds).isDirectory()) {
    for (const file of fs.readdirSync(prds).filter(isPrdFile).sort()) {
      if (fs.statSync(path.join(prds, file)).isFile()) out.push(`2_PRDs/${file}`);
    }
  }
  return out;
}

// -> [{ code, severity: "error", file, line, message }]. With `requireConceptBlock` (profile proj) a concept
// without the block is an error. `texts` (optional) maps a relative path to its text, to avoid re-reading.
export function checkOpenQuestions(projDir, proj, { requireConceptBlock = false, texts = new Map() } = {}) {
  const findings = [];
  const add = (code, file, message, line) => findings.push({ code, severity: "error", file, line: line ?? 1, message });
  const seen = new Map();
  const items = [];
  const projNum = proj == null ? null : Number(proj);
  const rootDir = path.resolve(projDir);
  for (const rel of carrierFiles(projDir, proj)) {
    const text = texts.get(rel) ?? read(path.join(projDir, rel));
    const block = parseOpenQuestions(text);
    if (block.count > 1) add("OQ-BLOCK-DUPLICATE", rel, "more than one `## Open Questions` block", block.blocks[1]);
    if (!block.present) {
      if (requireConceptBlock && rel === `1_concept/PROJ-${proj}-concept.md`) add("OQ-BLOCK-MISSING", rel, "profile proj: the concept needs a `## Open Questions` block (use the line `None.` when there are no questions)");
      continue;
    }
    for (const stray of block.strayLines) add("OQ-STRAY-LINE", rel, `line in the Open Questions block is neither a question, a comment, a ### heading nor "None.": ${stray.text.slice(0, 60)}`, stray.line);
    if (!block.items.length && !block.none) add("OQ-BLOCK-EMPTY", rel, "empty Open Questions block: add questions or the line `None.`", block.blocks[0]);
    if (block.none && block.items.length) add("OQ-MALFORMED-LINE", rel, "`None.` must not be mixed with questions", block.noneLine);
    for (const item of block.items) {
      for (const p of item.problems) add(p.code, rel, p.message, item.line);
      if (!item.id) continue;
      if (projNum != null && !Number.isNaN(projNum) && item.proj !== projNum) add("OQ-PROJ-MISMATCH", rel, `${item.id} does not belong to PROJ-${proj}`, item.line);
      if (seen.has(item.id)) add("OQ-DUPLICATE-ID", rel, `${item.id} already used in ${seen.get(item.id)}`, item.line);
      else seen.set(item.id, rel);
      items.push({ ...item, file: rel });
    }
  }
  const anchorCache = new Map();
  for (const item of items) {
    if (!item.answered || !item.ref) continue;
    const ref = item.ref;
    if (ref === "withdrawn" || /^https:\/\/\S+$/.test(ref)) continue;
    if (/^Q-\d+-\d+$/.test(ref)) { if (!seen.has(ref)) add("OQ-REF-UNRESOLVED", item.file, `${item.id}: ref ${ref} does not exist`, item.line); continue; }
    const hash = ref.indexOf("#");
    const file = hash < 0 ? ref : ref.slice(0, hash);
    const anchor = hash < 0 ? null : ref.slice(hash + 1);
    const target = path.resolve(rootDir, file);
    const inside = target === rootDir || target.startsWith(rootDir + path.sep);
    if (!file || !inside || !fs.existsSync(target) || fs.statSync(target).isDirectory()) { add("OQ-REF-UNRESOLVED", item.file, `${item.id}: ref file ${file} not found in the PROJ folder`, item.line); continue; }
    if (anchor !== null) {
      if (!anchor) { add("OQ-REF-UNRESOLVED", item.file, `${item.id}: empty anchor in ref ${ref}`, item.line); continue; }
      if (file.endsWith(".md")) {
        const relTarget = path.relative(rootDir, target).split(path.sep).join("/");
        if (!anchorCache.has(target)) anchorCache.set(target, headingAnchors(texts.get(relTarget) ?? read(target)));
        if (!anchorCache.get(target).has(anchor)) add("OQ-REF-UNRESOLVED", item.file, `${item.id}: anchor #${anchor} not found in ${file}`, item.line);
      }
    }
  }
  return findings;
}
