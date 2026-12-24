#!/usr/bin/env node
// Pure structural check. The supervisor compares coverage against reviewed PRDs.
import { readFileSync, realpathSync } from "node:fs";
import { isAbsolute, resolve } from "node:path";
import { fileURLToPath } from "node:url";

function requirePlan(ok, message) {
  if (!ok) throw new Error(message);
}

const text = value => typeof value === "string" && value.trim() && !value.includes("\0");
const token = value => text(value) && /^[A-Za-z0-9][A-Za-z0-9_.-]*$/.test(value);
const relative = value => text(value) && !isAbsolute(value) && !/[:\\*?\r\n]/.test(value)
  && value.split("/").every(part => part && ![".", "..", ".git"].includes(part.toLowerCase()));

function list(values, name, validate = text, allowEmpty = false) {
  requirePlan(Array.isArray(values) && (allowEmpty || values.length) && values.every(validate)
    && new Set(values).size === values.length, "invalid or duplicate " + name);
  return values;
}

function records(values, name) {
  requirePlan(Array.isArray(values) && values.length, "missing " + name);
  list(values.map(item => item?.id), name + " id", token);
  return values;
}

function checkCriterion(ac, story) {
  const id = ac.id;
  requirePlan(id.startsWith(story + "-AC-") && token(id.slice(story.length + 4)), id + ": wrong story");
  requirePlan(["unit", "integration", "native", "browser-mocked", "browser-live"].includes(ac.type), id + ": verification type");
  if (ac.proof !== undefined) {
    requirePlan(["journey", "persistence", "authorization"].includes(ac.proof), id + ": proof");
    requirePlan(ac.type === "browser-live" || (ac.type === "browser-mocked" && ac.proof === "journey"),
      id + ": browser claim requires appropriate browser evidence");
  }
  requirePlan(text(ac.command) && (ac.cwd === "." || relative(ac.cwd)), id + ": command or cwd");
  requirePlan(Number.isInteger(ac.timeout) && ac.timeout > 0 && ac.timeout <= 2147483, id + ": timeout in seconds");
  list(ac.tests, id + " tests");
  list(ac.env, id + " env", key => text(key) && /^[A-Za-z_][A-Za-z0-9_]*$/.test(key), true);
}

export function checkPlan(plan, {newPlan = false} = {}) {
  requirePlan(["small","standard","critical"].includes(plan?.risk ?? "standard"), "invalid risk");
  requirePlan(plan && (plan.delivery === undefined || ["local", "github", "gitlab"].includes(plan.delivery)), "invalid delivery");
  const repos = new Set();
  const roots = new Set();
  for (const repo of records(plan.repos, "repository")) {
    requirePlan(text(repo.path) && isAbsolute(repo.path) && !roots.has(resolve(repo.path)), repo.id + ": invalid or duplicate checkout");
    requirePlan(text(repo.base) && repo.base !== "@" && !/^[-/.]|[\x00-\x1f\x7f\s~^:?*\[\\]|\.\.|@\{|\/\/|\/\.|\.lock(?:\/|$)|[./]$/.test(repo.base), repo.id + ": base ref");
    if (plan.delivery && plan.delivery !== "local")
      requirePlan(text(repo.origin) && /^(?:(?:https:\/\/|ssh:\/\/git@)[a-zA-Z0-9.-]+(?::\d+)?\/|git@[a-zA-Z0-9.-]+:)[a-zA-Z0-9_.\/-]+$/.test(repo.origin) && !repo.origin.includes(".."), "Hosted plan requires credential-free origin");
    // Old sealed plans remain readable. New plans must account for every check.
    if (newPlan || repo.checks !== undefined) {
      for (const kind of ["build","typecheck","lint","regression"]) {
        const entry = repo.checks?.[kind];
        requirePlan(entry && typeof entry === "object" && !Array.isArray(entry) &&
          (Object.hasOwn(entry,"command") ? text(entry.command) && !Object.hasOwn(entry,"reason")
            : kind !== "regression" && text(entry.reason)), repo.id + ": missing or invalid check " + kind);
      }
    }
    repos.add(repo.id);
    roots.add(resolve(repo.path));
  }

  const used = new Set(), earlier = new Map(), owners = new Map(), stories = new Set();
  let project;
  for (const wave of records(plan.waves, "wave")) {
    const ancestors = new Set();
    for (const dep of list(wave.dependsOn, wave.id + " dependencies", token, true)) {
      requirePlan(earlier.has(dep), wave.id + ": dependency must be an earlier wave: " + dep);
      ancestors.add(dep);
      for (const ancestor of earlier.get(dep)) ancestors.add(ancestor);
    }
    list(wave.locks, wave.id + " locks", value => text(value) && value.trim() === value, true);
    for (const story of records(wave.stories, wave.id + " story")) {
      const match = /^(PROJ-\d+)-PRD-\d+-US-\d+$/.exec(story.id);
      requirePlan(match && (!project || project === match[1]) && !stories.has(story.id), story.id + ": invalid or duplicate story");
      project = match[1];
      if (story.releaseSteps !== undefined) list(story.releaseSteps, "release steps", step => /^R[0-9]+$/.test(step), true);
      stories.add(story.id);
      requirePlan(repos.has(story.repo), story.id + ": unknown repository");
      used.add(story.repo);
      for (const file of list(story.files, story.id + " files", relative)) {
        const key = story.repo + ":" + file;
        const previous = owners.get(key);
        requirePlan(!previous || ancestors.has(previous), story.id + ": conflicting ownership of " + key + " with wave " + previous);
        owners.set(key, wave.id);
      }
      for (const ac of records(story.criteria, story.id + " criterion")) checkCriterion(ac, story.id);
    }
    earlier.set(wave.id, ancestors);
  }
  if (plan.risk === "small") requirePlan(repos.size === 1 && stories.size <= 3, "small risk requires one repository and at most three stories");
  requirePlan(["routine","substantive"].includes(plan.docsRisk ?? "substantive"), "invalid documentation risk");
  requirePlan(used.size === repos.size, "repository without stories");
  return plan;
}

export function storyContext(plan, storyId) {
  for (const wave of checkPlan(plan).waves) {
    const story = wave.stories.find(item => item.id === storyId);
    if (story) return { repo: plan.repos.find(repo => repo.id === story.repo),
      wave: wave.id, dependsOn: wave.dependsOn, locks: wave.locks, story };
  }
  throw new Error("unknown story: " + storyId);
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [file, story, ...extra] = process.argv.slice(2);
  if (!file || extra.length) {
    console.error("usage: factory dev check <dev.json> [story-id]");
    process.exitCode = 64;
  } else {
    try {
      const plan = JSON.parse(readFileSync(file, "utf8"));
      console.log(JSON.stringify(story ? storyContext(plan, story) : { waves: checkPlan(plan,{newPlan:true}).waves.length }));
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  }
}
