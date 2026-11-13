#!/usr/bin/env node
// chain proto sitemap <proj-dir>
//
// Writes <proj-dir>/1d_prototypes/sitemap.html from sitemap.json, deterministically: the same JSON gives
// the same bytes, there are no timestamps and no external requests. The page carries
// <meta name="sitemap-source-sha256"> with the SHA-256 of the canonical JSON of sitemap.json (keys sorted
// recursively, array order kept, serialised without whitespace), which `chain check proto` compares to
// find a stale sitemap.html. sitemap.html is generated: never edit it by hand.
// Exit 0: written (or already current), 1: sitemap.json invalid, 2: cannot read/write, 64: usage.
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { loadSitemapSchema, schemaErrors } from "./sitemap-schema.mjs";

export const GENERATOR_VERSION = 1;

export function sortKeysDeep(v) {
  if (Array.isArray(v)) return v.map(sortKeysDeep);
  if (v && typeof v === "object") return Object.fromEntries(Object.keys(v).sort().map((k) => [k, sortKeysDeep(v[k])]));
  return v;
}
export const sitemapHash = (json) => crypto.createHash("sha256").update(JSON.stringify(sortKeysDeep(json)), "utf8").digest("hex");

const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const PLATFORMS = ["web", "mobile", "legacy"];

export function renderSitemapHtml(json) {
  const byId = new Map(json.nodes.map((n) => [n.id, n]));
  const kids = (id) => json.nodes.filter((n) => n.parent === id);
  const li = (n) => {
    const tags = [...n.roles.map((r) => `<span class="role">${esc(r)}</span>`), ...n.states.map((s) => `<span class="state">${esc(s)}</span>`)].join(" ");
    const group = n.kind === "group";
    const head = group
      ? `<strong>${esc(n.title)}</strong>`
      : `<a href="#${esc(n.id)}">${esc(n.title)}</a> <code>${esc(n.route)}</code> <small>${esc(n.source)}</small>`;
    const c = kids(n.id);
    return `<li data-node-id="${esc(n.id)}" data-platform="${esc(n.platform)}" id="${esc(n.id)}">${head} ${tags}${c.length ? `\n<ul>\n${c.map(li).join("\n")}\n</ul>` : ""}</li>`;
  };
  const trees = PLATFORMS.filter((p) => json.nodes.some((n) => n.platform === p))
    .map((p) => `<section data-platform="${p}">\n<h2>${p}</h2>\n<ul>\n${json.nodes.filter((n) => n.platform === p && n.parent == null).map(li).join("\n")}\n</ul>\n</section>`).join("\n");
  const row = (e) => {
    const cross = byId.get(e.from)?.platform !== byId.get(e.to)?.platform;
    const state = (id, s) => (s ? `${esc(id)} <small>(${esc(s)})</small>` : esc(id));
    return `<tr class="${cross ? "cross" : ""}" data-edge-from="${esc(e.from)}" data-edge-to="${esc(e.to)}"><td>${state(e.from, e.fromState)}</td><td>${esc(e.label)}</td><td>${state(e.to, e.toState)}</td><td>${cross ? "cross-platform" : ""}</td></tr>`;
  };
  const table = (edges) => `<table>\n<tr><th>From</th><th>Label</th><th>To</th><th></th></tr>\n${edges.map(row).join("\n")}\n</table>`;
  const flows = (json.flows ?? []).map((f) => {
    const edges = json.edges.filter((e) => e.flow === f.id);
    return `<section data-flow="${esc(f.id)}">\n<h3>${esc(f.title)}</h3>\n${f.description ? `<p>${esc(f.description)}</p>\n` : ""}${edges.length ? table(edges) : "<p>No steps.</p>"}\n</section>`;
  }).join("\n");
  const loose = json.edges.filter((e) => !e.flow);
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="generator" content="chain proto sitemap ${GENERATOR_VERSION}">
<meta name="sitemap-source-sha256" content="${sitemapHash(json)}">
<title>PROJ-${json.proj} Sitemap</title>
<style>body{font:15px/1.45 sans-serif;margin:0 auto;max-width:960px;padding:16px}.cross{background:#fff3cd}.role,.state{border:1px solid #ccc;border-radius:9px;padding:0 6px;font-size:11px}table{border-collapse:collapse;width:100%}td,th{border:1px solid #ccc;padding:4px 8px;text-align:left}</style>
</head>
<body>
<!-- GENERATED from sitemap.json by chain proto sitemap. Do not edit. -->
<h1>PROJ-${json.proj} Sitemap - ${esc(json.theme)}</h1>
${trees}
<section id="flows">
<h2>Flows</h2>
${flows ? `${flows}\n` : ""}${loose.length ? `<section data-flow="">\n<h3>${flows ? "Steps without a flow" : "All steps"}</h3>\n${table(loose)}\n</section>\n` : ""}${json.edges.length ? "" : "<p>No flows between screens.</p>\n"}</section>
</body>
</html>
`;
}

function main(args) {
  if (args.length !== 1 || args[0].startsWith("--")) { console.error("usage: proto-sitemap.mjs <proj-dir>"); return 64; }
  const dir = path.resolve(args[0]);
  const source = path.join(dir, "1d_prototypes", "sitemap.json");
  let json;
  try { json = JSON.parse(fs.readFileSync(source, "utf8")); }
  catch (error) { console.error(`${source}:1: cannot read input: ${error.message}`); return 2; }
  const errors = schemaErrors(loadSitemapSchema(), json);
  if (errors.length) {
    console.error(`${source}:1: sitemap.json does not validate against the schema, not generating (run chain check proto):\n${errors.slice(0, 8).map((e) => `  ${e.path || "/"} ${e.message}`).join("\n")}`);
    return 1;
  }
  const dangling = [...json.edges.flatMap((e) => [e.from, e.to])].filter((id) => !json.nodes.some((n) => n.id === id));
  if (dangling.length) { console.error(`${source}:1: edges name unknown nodes (${[...new Set(dangling)].join(", ")}), not generating (run chain check proto)`); return 1; }
  const target = path.join(dir, "1d_prototypes", "sitemap.html");
  const html = renderSitemapHtml(json);
  try {
    if (fs.existsSync(target) && fs.readFileSync(target, "utf8") === html) { console.log(`sitemap.html already current: ${target}`); return 0; }
    const tmp = `${target}.tmp-${process.pid}`;
    fs.writeFileSync(tmp, html);
    fs.renameSync(tmp, target);
  } catch (error) { console.error(`${target}:1: cannot write output: ${error.message}`); return 2; }
  console.log(`sitemap.html written: ${target}`);
  return 0;
}

const isMain = () => { try { return fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) process.exitCode = main(process.argv.slice(2));
