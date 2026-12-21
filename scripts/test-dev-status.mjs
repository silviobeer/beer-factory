import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const path = rel => fileURLToPath(new URL("../skills/" + rel, import.meta.url));
const script = path("beerfac_status/scripts/dev-status.mjs");
const cwd = mkdtempSync(join(tmpdir(),"dev-status-"));
const env = {PATH:process.env.PATH, HOME:cwd, FACTORY_ENV:"/dev/null", FACTORY_PROJECTS_DIR:join(cwd,"projects")};
const id = "PROJ-903-demo";
const dir = join(env.FACTORY_PROJECTS_DIR,id);
const state = (verb,...args) => execFileSync("bash", [path("beerfac_factory/scripts/factory"),"state",verb,"903","demo",...args], {cwd, env});
function run(code, args = [id], file = script) {
  const p = spawnSync(process.execPath,[file,...args],{cwd,env,encoding:"utf8"});
  assert.equal(p.status,code,p.stderr + p.stdout);
  return JSON.parse(p.stdout);
}
const snapshot = () => readdirSync(dir,{recursive:true,withFileTypes:true}).filter(f=>f.isFile())
  .map(f => [f.name,readFileSync(join(f.parentPath,f.name),"utf8")]);
try {
  assert.match(run(64,[]).error,/Usage/);
  assert.match(run(1,["PROJ-903"]).error,/full/);
  mkdirSync(dir,{recursive:true});
  state("init");
  const before = snapshot();
  assert.equal(run(0).action,"checkpoint");
  cpSync(script,join(cwd,"dev-status.mjs"));
  for (const name of ["dev-next.mjs","projects-root.mjs"]) cpSync(path("beerfac_4-dev/scripts/"+name),join(cwd,name));
  assert.deepEqual(run(0,[id],join(cwd,"dev-status.mjs")),run(0));
  assert.deepEqual(snapshot(),before);
  state("transition","CP1","running");
  const legacy = snapshot();
  assert.match(run(1).error,/original version/);
  assert.deepEqual(snapshot(),legacy);
  console.log("test-dev-status: ok");
} finally { rmSync(cwd,{recursive:true,force:true}); }
