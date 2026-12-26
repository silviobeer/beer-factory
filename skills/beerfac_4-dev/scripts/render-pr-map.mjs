// Delivery compares immutable commits. One-shot selects only the writers' paths.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, realpathSync, renameSync, writeFileSync } from "node:fs";
import { randomUUID } from "node:crypto";
import { basename, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { projectsRoot } from "./projects-root.mjs";

const escape = text => text.replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;");
const labels = { A:"Added", D:"Deleted", M:"Modified", R:"Renamed", T:"Type changed" };

function changes(cwd, base, head, paths) {
  const git = (...args) => execFileSync("git", args, { cwd, encoding:"utf8", maxBuffer:32*1024*1024 })
    .split("\0").filter(Boolean);
  const diff = format => git("diff","--no-ext-diff","--no-textconv",format,"-z","-M",base,...(head ? [head] : []),"--");
  const fields = diff("--name-status");
  const stats = diff("--numstat"), counts = new Map();
  for (let i=0; i<stats.length;) {
    const [added,removed,...name] = stats[i++].split("\t");
    // With -z, renames have an empty name followed by two separate paths.
    let file = name.join("\t");
    if (!file) { i++; file = stats[i++]; }
    counts.set(file, added === "-" ? "Binary" : "+" + added + " / −" + removed);
  }
  const rows = [];
  for (let i=0; i<fields.length;) {
    const kind = fields[i++][0], before = fields[i++], after = kind === "R" ? fields[i++] : before;
    if (paths && !paths.has(before) && !paths.has(after)) continue;
    if (!labels[kind]) throw Error("Resolve unexpected Git status " + kind);
    if (paths && (!paths.has(before) || !paths.has(after))) throw Error("Include both rename paths");
    rows.push({ kind, before, after, count:counts.get(after) });
  }
  if (paths) {
    for (const file of git("ls-files","--others","--exclude-standard","-z")) {
      if (paths.has(file)) rows.push({kind:"A",before:file,after:file});
    }
    const seen = new Set(rows.flatMap(row => [row.before,row.after]));
    for (const file of paths) if (!seen.has(file)) throw Error("No visible change for " + file);
  }
  return rows;
}

function diagrams(flows, rows) {
  const pending = new Set(rows.map(row => row.after));
  if (!Array.isArray(flows)) throw Error("Expected a change map array");
  const html = flows.map(({title,before,after,files}) => {
    if (![title,before,after].every(s => typeof s === "string" && s.trim()) ||
        !Array.isArray(files) || !files.length) throw Error("Incomplete change map");
    for (const file of files) {
      if (!pending.delete(file)) throw Error("Unknown or repeated change map path: "+file);
    }
    return `<article><strong>${escape(title)}</strong>
      <div class="flow"><div><small>BEFORE</small><br>${escape(before)}</div><span>→</span>
      <div><small>AFTER</small><br>${escape(after)}</div></div>
      <small>${files.map(escape).join(" · ")}</small></article>`;
  }).join("");
  if (pending.size) throw Error("Missing change map paths: "+[...pending].join(", "));
  return html;
}

function page(title, base, target, rows, flows) {
  const groups = Map.groupBy(rows, row => dirname(row.after));
  const counts = Object.entries(labels).map(([kind,label]) => {
    const n = rows.filter(row => row.kind === kind).length;
    return n ? `<b class="${kind}">${n} ${label}</b>` : "";
  }).join("");
  const overview = [...groups].map(([folder,items],index) => {
    const before = items.filter(item => item.kind !== "A").length;
    const after = items.filter(item => item.kind !== "D").length;
    return `<a href="#group-${index}"><span>${before}</span><strong>${escape(folder)}</strong><span>${after}</span></a>`;
  }).join("");
  const sections = [...groups].map(([folder,items],index) => `
    <details id="group-${index}" open><summary>${escape(folder)} <small>· ${items.length}</small></summary>
    ${items.map(({kind,before,after,count}) => `<div class="row">
      <code>${kind==="A" ? "—" : escape(before)}</code>
      <b class="${kind}">${labels[kind]} →${count ? "<br>"+escape(count) : ""}</b>
      <code>${kind==="D" ? "—" : escape(after)}</code></div>`).join("")}</details>`).join("");
  return `<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>Change map · ${escape(title)}</title>
<style>
body{margin:4vw auto;padding:0 4vw;max-width:1050px;background:#f4f6fa;color:#172944;font:16px/1.55 system-ui}
small,footer{color:#536580}h1{margin:.25em 0;line-height:1.2}body{overflow-wrap:anywhere}
article{background:white;border-radius:12px;padding:16px;margin:14px 0}
.flow{display:grid;grid-template-columns:1fr auto 1fr;align-items:center;gap:10px;margin:10px 0}
.flow div{padding:12px;border-radius:8px;background:#f1f4fa;align-self:stretch}
.flow div:last-child{background:#e1f5ee}
@media(max-width:620px){.flow{grid-template-columns:1fr}.flow span{justify-self:center;transform:rotate(90deg)}}
nav{padding:14px 0}nav a{display:grid;grid-template-columns:3em 1fr 3em;align-items:center;text-align:center;background:linear-gradient(#9cb1cc,#9cb1cc) center/95% 2px no-repeat;color:inherit;text-decoration:none;margin:8px 0}
nav span,nav strong{background:#fff;border:1px solid #bbcae0;padding:6px;border-radius:9px}
nav strong{justify-self:center;max-width:83%}nav a:hover strong,details:target{outline:2px solid #235aac}
details{margin:12px 0;background:white;border:1px solid #dce3ed;border-radius:12px}
summary{cursor:pointer;font-weight:650;padding:14px 20px}
.row,header{display:grid;grid-template-columns:1fr 9em 1fr;align-items:center;gap:10px;padding:12px 20px}
.row{border-top:1px solid #edf0f6}header{margin-top:24px;color:white;background:#193457;border-radius:12px;text-align:center}
code{white-space:pre-wrap}b{display:inline-block;text-align:center;font-size:13px;background:#e5edff;color:#204a98;padding:4px 10px;border-radius:8px;margin:3px}
.A{background:#d7f5e7;color:#075837}.D{background:#ffe7e4;color:#95281c}.R{background:#f0e6ff;color:#623994}
@media(max-width:620px){.row,header{grid-template-columns:1fr;text-align:left}.row b{justify-self:start}}
</style><main><small>CHANGE MAP / ${rows.length} paths · ${groups.size} folders</small>
<h1>${escape(title)}</h1><p>${counts}</p>
<header><span>Before · ${escape(base.slice(0,12))}</span>→<span>After · ${escape(target==="Local working tree" ? target : target.slice(0,12))}</span></header>
${diagrams(flows,rows)}
${overview ? `<nav aria-label="Changed paths per folder"><small>Changed paths before and after · Choose a folder to inspect</small>${overview}</nav>` : ""}
${sections || "<p>No file changes.</p>"}
<footer>Grouped by destination folder. Select a folder to collapse or expand it. File changes only, without source contents.</footer></main></html>\n`;
}

export function renderMap({cwd,base,head,paths,title,output,flows}) {
  const html = page(title,base,head ?? "Local working tree",changes(cwd,base,head,paths),flows);
  const tmp = output + "." + randomUUID();
  writeFileSync(tmp,html,{flag:"wx"});
  renameSync(tmp,output);
  return output;
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [project, separator, ...files] = process.argv.slice(2);
  if (!/^PROJ-\d+-[^/]+$/.test(project) || separator !== "--" || !files.length)
    throw Error("Usage: factory render pr-map PROJ-X-theme -- <changed paths...> (JSON array on stdin)");
  const root = realpathSync(projectsRoot()), dir = join(root,project);
  const progress = join(dir,"5_progress");
  if (realpathSync(dir) !== dir) throw Error("Unexpected project link");
  mkdirSync(progress,{recursive:true});
  if (realpathSync(progress) !== progress) throw Error("Unexpected progress link");
  const cwd = process.cwd();
  if (execFileSync("git",["rev-parse","--show-prefix"],{encoding:"utf8"}).trim())
    throw Error("Run from the repository root");
  const base = execFileSync("git",["rev-parse","HEAD"],{encoding:"utf8"}).trim();
  console.log(renderMap({cwd,base,paths:new Set(files),title:project+" / "+basename(cwd),
    flows:JSON.parse(readFileSync(0,"utf8")), output:join(progress,"one-shot-"+base+".html")}));
}
