import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { renderMap } from "../skills/beerfac_4-dev/scripts/render-pr-map.mjs";

const root = mkdtempSync(join(tmpdir(),"pr-map-"));
const project = "PROJ-911-demo", cwd = join(root,"repo"), projects = join(root,"projects");
const env = {...process.env, FACTORY_ENV:"/dev/null", FACTORY_PROJECTS_DIR:projects};
const git = (...args) => execFileSync("git",args,{cwd,env,encoding:"utf8"}).trim();
try {
  mkdirSync(join(projects,project),{recursive:true});
  mkdirSync(cwd);
  git("init","-q");
  git("config","user.name","Test");
  git("config","user.email","test@example.com");
  const write = (file,text) => writeFileSync(join(cwd,file),text);
  write("old","moved"); write("gone","deleted"); write("edit","private text\n"); write("other","outside");
  git("add","."); git("commit","-qm","base");
  const base = git("rev-parse","HEAD");
  git("mv","old","new name"); git("rm","gone");
  write("edit","secret\nnext\n"); write("other","unrelated"); write("<img>.js","secret");
  const flow = {title:"<flow>",before:"Old",after:"New",files:["edit","gone","new name"]};
  const output = join(root,"map.html");
  for (const provider of ["claude","codex","antigravity"]) {
    const factory = process.env.FACTORY_RENDERED
      ? join(process.env.FACTORY_RENDERED,provider,"skills/beerfac_factory/scripts/factory")
      : fileURLToPath(new URL("../skills/beerfac_factory/scripts/factory",import.meta.url));
    const render = (...paths) => execFileSync("bash",[factory,"render","pr-map",project,"--",...paths],
      {cwd,env,encoding:"utf8",stdio:"pipe",input:JSON.stringify([{...flow,files:[...flow.files,"<img>.js"]}])}).trim();
    const map = render("old","new name","edit","gone","<img>.js");
    assert.equal(map,join(projects,project,"5_progress","one-shot-"+base+".html"));
    const html = readFileSync(map,"utf8");
    for (const text of ["&lt;flow&gt;","Renamed","Deleted","Added","Modified","new name","&lt;img&gt;.js","+2 / −1"])
      assert.ok(html.includes(text),text);
    assert.doesNotMatch(html,/secret|private text|<img>|other/);
    assert.throws(()=>render("missing"));
    assert.throws(()=>render("old"));
  }
  git("add","edit"); git("commit","-qm","head");
  const args = {cwd,base,head:git("rev-parse","HEAD"),title:project,output};
  assert.throws(()=>renderMap({...args,flows:[]}),/Missing/);
  assert.throws(()=>renderMap({...args,flows:[flow,flow]}),/repeated/);
  renderMap({...args,flows:[flow]});
  const html = readFileSync(output,"utf8");
  assert.match(html,/Renamed/);
  assert.doesNotMatch(html,/other|&lt;img|secret/);
  console.log("test-pr-map: ok");
} finally { rmSync(root,{recursive:true,force:true}); }
