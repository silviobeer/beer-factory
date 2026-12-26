// Publish only the verified commit. On restart rediscover the remote branch and
// request before doing anything that could duplicate a previous invocation.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { randomUUID } from "node:crypto";
import { renderMap } from "./render-pr-map.mjs";
import { dirtyWorktree } from "./dev-evidence.mjs";

function ensure(ok, reason) {
  if (!ok) throw new Error(reason);
}

export async function deliver({project, dir, workspace, mode = "local", factory, head, flows, draftOnly = false}) {
  const {id, path, branch, base} = workspace;
  const match = project.match(/^PROJ-(\d+)-(.+)$/);
  ensure(match, "Invalid project identifier: " + project);
  const [, x, theme] = match;
  const env = {...process.env, FACTORY_PROJECTS_DIR: dirname(dir), FACTORY_FORGE: mode,
    FACTORY_DEV_STRICT_CI: "1", GIT_TERMINAL_PROMPT: "0", GH_PROMPT_DISABLED: "1"};
  const run = (bin, ...args) => execFileSync(bin, args, {
    cwd: path, env, encoding: "utf8", timeout: bin === "bash" ? 1900000 : 120000,
    stdio: ["ignore", "pipe", "pipe"], maxBuffer: 16 * 1024 * 1024
  }).trimEnd();
  const git = (...args) => run("git", ...args);
  const call = (...args) => run("bash", factory, ...args);
  function verifyHead() {
    ensure(head && git("rev-parse", "HEAD") === head && git("symbolic-ref", "--short", "HEAD") === branch,
      "Delivery branch or head changed");
    git("merge-base", "--is-ancestor", base, head);
    ensure(!dirtyWorktree(path, env).length, "Uncommitted delivery changes");
  }
  verifyHead();
  const hosted = mode !== "local";
  if (hosted) ensure(["github", "gitlab"].includes(mode) && process.env.FACTORY_DEV_PUBLISH === mode,
    "Hosted delivery requires explicit FACTORY_DEV_PUBLISH=" + mode);
  ensure(/^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/.test(id), "Invalid delivery repository");
  const report = join(dir, "5_progress", "delivery-" + id + "-" + head + ".md");
  mkdirSync(dirname(report), {recursive: true});
  const body = call("render", "pr", x, theme);
  ensure(body.trim(), "Empty delivery report");
  const tmp = report + "." + randomUUID();
  writeFileSync(tmp, body + "\n", {flag: "wx"});
  renameSync(tmp, report);
  const map = renderMap({cwd:path, base, head, flows, title:project+" / "+id, output:report.replace(/\.md$/, ".html")});
  if (!hosted) return {mode, head, report, map, ready: false, ci: "not-run"};

  const plan = JSON.parse(readFileSync(join(dir, "3-4_plan", "dev.json"), "utf8"));
  const repo = plan.repos?.find(repo => repo.id === id);
  ensure(repo, "Repository missing from plan: " + id);
  ensure(repo.origin && git("remote","get-url","--all","origin") === repo.origin &&
    git("remote","get-url","--push","--all","origin") === repo.origin, "Unreviewed origin or push destination");
  const originMatch = /^(?:(?:https:\/\/|ssh:\/\/git@)([a-zA-Z0-9.-]+)(?::\d+)?\/|git@([a-zA-Z0-9.-]+):)([a-zA-Z0-9_.\/-]+)$/.exec(repo.origin.replace(/\.git$/, ""));
  ensure(originMatch && !originMatch[3].includes("..") && !originMatch[3].startsWith("/") && !originMatch[3].endsWith("/"), "Use a credential-free hosted origin");
  const destination = (originMatch[1] ?? originMatch[2]) + "/" + originMatch[3];
  env.GH_REPO = destination;
  env.GITLAB_REPO = destination;
  const target = repo.base.replace(/^(refs\/heads\/|refs\/remotes\/origin\/|origin\/)/, "");
  ensure(target && target !== branch && plan.delivery === mode, "Check reviewed delivery target");
  git("check-ref-format", "--branch", target);
  const remote = name => git("ls-remote", "--heads", "origin", "refs/heads/" + name).split("\t")[0];
  const github = mode === "github";
  const title = project + " (" + id + ")";
  function lookup() {
    const list = JSON.parse(github
      ? run("gh", "pr", "list", "--state", "all", "--head", branch, "--json",
        "number,url,body,state,isDraft,isCrossRepository,headRefName,headRefOid,baseRefName")
      : run("glab", "api", "projects/:id/merge_requests?scope=all&source_branch=" + encodeURIComponent(branch)));
    ensure(Array.isArray(list) && list.length <= 1, "Ambiguous request for " + branch);
    if (!list.length) return null;
    const item = list[0];
    ensure(github
      ? item.state === "OPEN" && item.isCrossRepository === false && item.headRefName === branch && item.baseRefName === target
      : item.state === "opened" && item.source_project_id && item.source_project_id === item.target_project_id &&
        item.source_branch === branch && item.target_branch === target, "Existing request is closed, foreign or targets another branch");
    const request = github ? {number: item.number, url: item.url, sha: item.headRefOid, body: item.body, draft: item.isDraft}
      : {number: item.iid, url: item.web_url, sha: item.sha, body: item.description, draft: item.draft};
    ensure(Number.isSafeInteger(request.number) && request.number > 0 && request.url &&
      typeof request.draft === "boolean" && request.sha, "Incomplete request metadata");
    return request;
  }

  // Exact target equality plus ancestry above proves a fast-forwardable range.
  ensure(remote(target) === base, "Remote target changed. Reintegrate and repeat validation.");
  const existing = lookup();
  const previous = remote(branch);
  if (previous !== head) {
    ensure(!existing || (existing.draft && existing.sha === previous), "Refuse to update a ready or changed request");
    if (previous) git("merge-base", "--is-ancestor", previous, head);
    git("push", "origin", head + ":refs/heads/" + branch);
  }
  if (!existing) {
    if (github) run("gh", "pr", "create", "--draft", "--head", branch, "--base", target, "--title", title, "--body-file", report);
    else run("glab", "mr", "create", "--draft", "--source-branch", branch, "--target-branch", target,
      "--title", title, "--description", body, "--remove-source-branch=false", "--yes");
  }
  const pr = lookup();
  ensure(pr?.sha === head && (!existing || existing.number === pr.number), "Draft revision changed or unavailable");
  const number = String(pr.number);
  // Refresh changed evidence after a repair, ignoring only the render clock.
  const stable = text => (text ?? "").replace(/\r\n/g, "\n").trimEnd().replace(/ at [0-9T:.Z-]+ — do not edit by hand\._$/, "");
  if (existing && stable(pr.body) !== stable(body)) {
    ensure(pr.draft, "Ready request body is stale. Return it to draft before refreshing evidence.");
    if (github) run("gh", "pr", "edit", number, "--body-file", report);
    else run("glab", "mr", "update", number, "--description", body);
  }
  call("check", "ci", number, "1800", head, "--proj", x, "--theme", theme);
  function verifyRemote() {
    verifyHead();
    const current = lookup();
    ensure(current?.sha === head && current.number === pr.number && stable(current.body) === stable(body) && remote(target) === base && remote(branch) === head,
      "Revision changed during delivery");
    return current;
  }
  let current = verifyRemote();
  if (!draftOnly && current.draft) {
    if (github) run("gh", "pr", "ready", number);
    else run("glab", "mr", "update", number, "--ready");
    current = verifyRemote();
    ensure(!current.draft, "Request is still a draft");
  }
  return {mode, head, report, map, number: pr.number, url: pr.url, ready: !current.draft, ci: "passed"};
}
