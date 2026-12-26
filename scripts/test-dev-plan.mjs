import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { checkPlan, storyContext } from "../skills/beerfac_4-dev/scripts/dev-plan-check.mjs";

process.env.FACTORY_ENV = "/dev/null";
const root = mkdtempSync(join(tmpdir(), "plan-"));
const script = fileURLToPath(new URL("../skills/beerfac_4-dev/scripts/dev-plan-check.mjs", import.meta.url));
const run = (...args) => spawnSync(process.execPath, [script, ...args], {encoding: "utf8"});
function story(n, repo = "app") {
  const id = "PROJ-902-PRD-1-US-" + n;
  return {id, repo, files: ["src/filter.js"], criteria: [{
    id: id + "-AC-1", type: "unit", env: [], cwd: ".", command: "npm test", timeout: 60, tests: ["filter"]
  }]};
}
const plan = {
  repos: ["app", "api"].map(id => ({id, checks:{build:{reason:"No compiler"},typecheck:{reason:"Plain JS"},lint:{reason:"No linter"},regression:{command:"node --test"}}, path: join(root, id), base: "origin/main"})),
  waves: [
    {id: "w1", dependsOn: [], locks: ["db"], stories: [story(1), story(2, "api")]},
    {id: "w2", dependsOn: ["w1"], locks: [], stories: [story(3)]}
  ]
};
try {
  checkPlan(plan);
  assert.throws(()=>checkPlan({...plan,risk:"small"}),/one repository/);
  assert.throws(()=>checkPlan({...plan,risk:"none"}),/invalid risk/);
  assert.throws(()=>checkPlan({...plan,docsRisk:"skip"}),/documentation risk/);
  const legacy = structuredClone(plan);
  delete legacy.repos[0].checks;
  checkPlan(legacy);
  assert.throws(()=>checkPlan(legacy,{newPlan:true}),/invalid check build/);
  legacy.repos[0].checks = {...plan.repos[0].checks, regression:{reason:"skip"}};
  assert.throws(()=>checkPlan(legacy,{newPlan:true}),/invalid check regression/);
  const slice = storyContext(plan, story(1).id);
  assert.deepEqual(slice.story, story(1));
  assert.equal(JSON.stringify(slice).includes(story(2).id), false);
  assert.throws(() => storyContext(plan, "missing"), /unknown/);
  for (const change of [
    p => p.delivery = "push", p => p.repos[0].base = "--help", p => p.repos[0].path = ".",
    p => p.repos[1].path = p.repos[0].path, p => p.waves[0].dependsOn.push("w2"),
    p => p.waves[1].dependsOn = [], p => p.waves[0].locks.push("db"),
    p => p.waves[0].stories.push(story(4)), p => p.waves[1].stories = [story(1)],
    p => p.waves[0].stories[1].repo = "missing",
    p => p.waves[0].stories[0].files = ["../other"], p => p.waves[0].stories[0].criteria = []
  ]) {
    const copy = structuredClone(plan);
    change(copy);
    assert.throws(() => checkPlan(copy), String(change));
  }
  for (const change of [
    {type:"other"}, {cwd:"/tmp"}, {timeout:0}, {env:["TOKEN=secret"]}, {command:" "},
    {tests:[]}, {id:story(2).id + "-AC-1"}, {type:"browser-mocked", proof:"persistence"},
    {type:"browser-mocked", proof:"authorization"}, {type:"unit", proof:"journey"}
  ]) {
    const copy = structuredClone(plan);
    Object.assign(copy.waves[0].stories[0].criteria[0], change);
    assert.throws(() => checkPlan(copy), JSON.stringify(change));
  }
  const file = join(root, "dev.json");
  writeFileSync(file, JSON.stringify(plan));
  assert.equal(run().status, 64);
  assert.equal(run(file).status, 0);
  assert.deepEqual(JSON.parse(run(file, story(1).id).stdout), slice);
  assert.equal(run(file, "missing").status, 1);
  console.log("test-dev-plan: ok");
} finally {
  rmSync(root, {recursive:true, force:true});
}
