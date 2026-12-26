import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import { join } from "node:path";
import { execFileSync } from "node:child_process";
import { setup, cleanup, verify } from "../skills/beerfac_4-dev/scripts/dev-worktree.mjs";

const home = fs.realpathSync(fs.mkdtempSync(join(os.tmpdir(), "factory-tree-")));
Object.assign(process.env, { HOME: home, FACTORY_ENV: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" });
for (const key of ["FACTORY_PROJECTS_DIR", "FACTORY_DOCS_DIR", "FACTORY_WORKTREE_ROOT"]) delete process.env[key];
const project = "PROJ-905-example";
const git = (cwd, ...args) => execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore","pipe","pipe"] }).trim();
function init(id) {
  const path = join(home, id);
  fs.mkdirSync(path);
  git(path, "init", "-b", "main");
  git(path, "config", "user.name", "Fixture");
  git(path, "config", "user.email", "fixture@example.invalid");
  git(path, "commit", "--allow-empty", "-m", "base");
  return { id, path, base: "main" };
}

try {
  const a = init("first"), b = init("second");
  const one = setup(project, a);
  assert.throws(() => setup(project, { ...b, base: "absent" }));
  fs.writeFileSync(join(one.path, "local"), "unfinished");
  assert.deepEqual(setup(project, a), one);
  assert.throws(() => setup(project, { ...a, id: "other" }), /ownership/);
  const two = setup(project, b);
  assert.throws(() => verify(project, { ...one, path: two.path }), /ownership/);
  assert.throws(() => cleanup(project, one), /confirmed/);
  assert.throws(() => cleanup(project, { ...one, mergedHead: one.base }), /local files/);
  git(one.path, "add", "local");
  git(one.path, "commit", "-m", "code");
  const mergedHead = git(one.path, "rev-parse", "HEAD");
  assert.throws(() => cleanup(project, { ...one, mergedHead: one.base }), /mismatch/);
  assert.throws(() => cleanup(project, { ...one, mergedHead }));
  git(a.path, "merge", "--ff-only", one.branch);
  cleanup(project, { ...one, mergedHead });
  cleanup(project, { ...one, mergedHead });
  assert.equal(fs.existsSync(one.path), false);
  assert.equal(git(a.path, "rev-parse", one.branch), mergedHead);
  verify(project, two);
  const other = "PROJ-906-test";
  git(b.path, "branch", "proj/" + other);
  assert.throws(() => setup(other, b), /unowned/);
  git(two.path, "switch", "--detach");
  assert.throws(() => setup(project, b));
  console.log("dev-worktree: ok");
} finally {
  fs.rmSync(home, { force: true, recursive: true });
}
