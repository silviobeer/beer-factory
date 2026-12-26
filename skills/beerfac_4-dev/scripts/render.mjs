#!/usr/bin/env node
// render.mjs — deterministic document rendering from state.json, findings.json
// and the plan's gate config (CONCEPT.md §7, §8). Pure render: the only files
// written are the report documents; no check is run, and prerequisite
// declarations are not acceptance evidence.
//
//   render.mjs pr <proj-x> <theme> [template-path]
//     Prints the PR body (P8). The template defaults to templates/pr-body.md.tmpl,
//     then the copy shipped with the skills.
//   render.mjs pr --selftest
//   render.mjs report morning [projects-dir]
//     Scans <specs-dir>/PROJ-*/state.json, writes <specs-dir>/morning-report-<date>.md
//     and prints the one-liner for the best-effort push notification.
//   render.mjs report stop <proj-x> <theme> --reason "<text>" [--error-file <path>]
//     Writes specs/PROJ-<X>-<theme>/5_progress/stop-report.md.
//
// The report resume command names the phase runner: FACTORY_RUNNER_DIR, else the
// runner shipped next to the installed skills; without one the report says to resume through P8.
// Exit: 0 ok · 1 render failed · 2 required input missing · 64 usage
import { readFileSync, writeFileSync, existsSync, readdirSync, mkdirSync, realpathSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { readFindings } from "./findings-store.mjs";
import { projectsRoot, projDir } from "./projects-root.mjs";
import { parseArchitecture, releasePlan, RELEASE_PHASES } from "./architecture-parser.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const [kind, ...args] = process.argv.slice(2);

const usage = () => {
  console.error(
    "Usage: render.mjs pr <proj-x> <theme> [template-path] | pr --selftest\n" +
    "       render.mjs report morning [projects-dir]\n" +
    "       render.mjs report stop <proj-x> <theme> --reason <text> [--error-file <path>]",
  );
  process.exit(64);
};

// ---- shared ---------------------------------------------------------------
const readJson = (p) => JSON.parse(readFileSync(p, "utf8"));
const findingsFor = readFindings;
const gateConfigPath = (base) => {
  const path = join(base, "3-4_plan", "wave-gate-config.json");
  return existsSync(path) ? path : undefined;
};
// One line per declared external prerequisite: a declaration, never a pass.
const externalPrerequisites = (base) => {
  const configPath = gateConfigPath(base);
  if (!configPath) return [];
  return Object.entries(readJson(configPath).waves ?? {}).flatMap(([wave, value]) =>
    (value.ac_commands ?? []).filter((ac) => ac.external_dependency).map((ac) => {
      const d = ac.external_dependency;
      return `- External prerequisite (declaration, not a pass): ${ac.id} / wave ${wave} — ${d.reason}; decided by ${d.decided_by} at ${d.decided_at}. Readiness: \`${d.check_command}\`; evidence: 5_progress/ralph-wave-${wave}.json.`;
    }));
};
const degradedLine = (s) => `⚠ Provider degradation: ${s.degraded_reason ?? "reason not recorded"}`;
// First existing copy: the project's templates/, next to a synchronized or installed render.mjs, the beerfac_4-dev skill's.
const templateFile = (name) => {
  const found = ["templates", join(here, "..", "templates"), join(here, "..", "..", "beerfac_4-dev", "templates")]
    .map((dir) => join(dir, name)).find(existsSync);
  if (!found) { console.error(`render.mjs: template ${name} not found`); process.exit(2); }
  return found;
};
const fill = (template, values) => {
  const missing = new Set();
  const out = template.replace(/\{\{([A-Z_]+)\}\}/g, (match, key) => {
    if (Object.hasOwn(values, key)) return String(values[key]);
    missing.add(match);
    return match;
  });
  if (missing.size) { console.error(`render.mjs: unreplaced placeholders: ${[...missing].join(", ")}`); process.exit(1); }
  return out;
};
const devWaves = (base, s, repoId = null) => {
  try {
    const plan = readJson(join(base, "3-4_plan", "dev.json"));
    const waves = Array.isArray(plan?.waves) ? plan.waves : [];
    const stories = waves.flatMap((wave, i) => (wave.stories ?? [])
      .filter((st) => !repoId || st.repo === repoId)
      .map((st) => [st.id, { wave: i + 1, status: s.dev.qa ? "verified" : (s.dev.finished?.includes(st.id) ? "done" : "pending") }]));
    return {
      plan,
      waves: { current: Math.min((s.dev.wave ?? 0) + 1, waves.length), total: waves.length, stories: Object.fromEntries(stories) },
    };
  } catch { return null; }
};

// ---- pr -------------------------------------------------------------------
// The architecture's ## Release Plan as the checklist for whoever merges and deploys:
// `code` steps ship in this PR and are only listed; every other step is a checkbox, in phase order.
const releaseChecklist = (file) => {
  const plan = existsSync(file) ? releasePlan(parseArchitecture(readFileSync(file, "utf8"))) : null;
  if (!plan?.steps.length) return "none";
  const code = plan.steps.filter((s) => s.phase === "code").map((s) => s.step);
  const lines = code.length ? [`Shipped in this PR: ${code.join(", ")}.`, ""] : [];
  for (const phase of RELEASE_PHASES.filter((p) => p !== "code"))
    for (const s of plan.steps.filter((x) => x.phase === phase))
      lines.push(`- [ ] **${s.step}** ${phase} · ${s.where} · ${s.owner}: ${s.action} — verify: ${s.verify}; rollback: ${s.rollback}`);
  return lines.join("\n").trim();
};
const storySummary = (metadata) => {
  if (!metadata || typeof metadata !== "object") return String(metadata ?? "unknown");
  return [metadata.title, metadata.status, Number.isInteger(metadata.wave) ? `wave ${metadata.wave}` : null]
    .filter((value) => typeof value === "string" && value.length > 0)
    .join(" — ") || "status unknown";
};

// ---- pr: summary, evidence, merge danger ------------------------------------
// Inline code that survives any backtick run in the value; newlines collapse so one record stays one line.
const code = (value) => {
  const text = String(value).replace(/\s*[\r\n]+\s*/g, " ").trim();
  const longest = Math.max(0, ...(text.match(/`+/g) ?? []).map((run) => run.length));
  const fence = "`".repeat(longest + 1);
  return `${fence}${longest ? ` ${text} ` : text}${fence}`;
};

// Files the PROJ branch changed since its base commit: [{path, add, del}], or null when the diff cannot be read.
function changedFiles(state) {
  if (!state.base_sha) return null;
  const git = (args) => execFileSync("git", args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
  try {
    let ref = "HEAD";
    try { if (state.branch) { git(["rev-parse", "--verify", "--quiet", `${state.branch}^{commit}`]); ref = state.branch; } } catch { /* branch not local: HEAD */ }
    return git(["diff", "--numstat", "--no-renames", "-z", state.base_sha, ref]).split("\0").filter(Boolean).map((entry) => {
      const [add, del, ...rest] = entry.split("\t");
      return { path: rest.join("\t"), add: Number(add) || 0, del: Number(del) || 0 };
    });
  } catch { return null; }
}

// Shallow tree of the changed files; above COLLAPSE_AT files, directories below the top level are summed up.
const COLLAPSE_AT = 25;
function changedTree(files) {
  const root = { children: new Map(), add: 0, del: 0, files: 0 };
  for (const { path, add, del } of files) {
    const parts = path.split("/");
    let node = root;
    root.add += add; root.del += del; root.files++;
    parts.forEach((part, i) => {
      if (i === parts.length - 1) { node.children.set(part, { add, del }); return; }
      if (!node.children.has(part)) node.children.set(part, { children: new Map(), add: 0, del: 0, files: 0 });
      node = node.children.get(part);
      node.add += add; node.del += del; node.files++;
    });
  }
  const collapse = files.length > COLLAPSE_AT;
  const lines = [`${files.length} file${files.length === 1 ? "" : "s"} changed, +${root.add} −${root.del}`];
  const walk = (node, prefix, depth) => {
    const entries = [...node.children.entries()].map(([name, child]) => {
      let label = name, n = child;
      while (n.children?.size === 1) { // a chain of single-child directories reads as one path
        const [[key, only]] = n.children;
        if (!only.children) break;
        label += `/${key}`; n = only;
      }
      return [label, n];
    }).sort(([a], [b]) => a.localeCompare(b));
    entries.forEach(([label, n], i) => {
      const last = i === entries.length - 1;
      const branch = prefix + (last ? "└── " : "├── ");
      if (!n.children) lines.push(`${branch}${label}  # +${n.add} −${n.del}`);
      else if (collapse && depth >= 1) lines.push(`${branch}${label}/  # ${n.files} files, +${n.add} −${n.del}`);
      else { lines.push(`${branch}${label}/`); walk(n, prefix + (last ? "    " : "│   "), depth + 1); }
    });
  };
  walk(root, "", 0);
  return lines;
}

// Diff paths that make a merge harder to undo or wider in reach: a hint for the reviewer, never a verdict.
const DANGER_SIGNALS = [
  { key: "migration", oneWay: true, label: "database migration — hard to roll back", test: /(^|\/)(migrations?|migrate)\// },
  { key: "contract", label: "API contract — consumers may break", test: /(^|\/)(api-contracts\.md|openapi[^/]*\.(ya?ml|json))$/i },
  { key: "dependencies", label: "dependency manifest or lockfile", test: /(^|\/)(package\.json|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|Cargo\.(toml|lock)|requirements[^/]*\.txt|go\.(mod|sum))$/ },
  { key: "config", label: "pipeline, container or environment config", test: /^\.github\/workflows\/|(^|\/)\.gitlab-ci\.yml$|(^|\/)Dockerfile[^/]*$|(^|\/)\.env\.example$/ },
];
const dangerSignals = (files) => DANGER_SIGNALS
  .map((signal) => ({ ...signal, paths: files.filter((f) => signal.test.test(f.path)).map((f) => f.path) }))
  .filter((signal) => signal.paths.length > 0);

const DOORS = ["one-way", "two-way"];
function renderMergeDanger(state, files) {
  const danger = state.merge_danger;
  if (danger != null && (typeof danger !== "object" || danger === null || Array.isArray(danger))) throw new Error(".merge_danger must be an object");
  if (danger?.door !== undefined && !DOORS.includes(danger.door)) throw new Error(`.merge_danger.door must be one-way or two-way, got ${JSON.stringify(danger.door)}`);
  const signals = files ? dangerSignals(files) : [];
  const lines = [
    `- **Door:** ${danger?.door ?? "not assessed"}`,
    `- **Blast radius:** ${danger?.blast_radius ?? "not assessed"}`,
  ];
  const out = [lines.join("\n")];
  if (danger?.notes) out.push(danger.notes);
  if (signals.length) {
    const shown = (paths) => paths.slice(0, 3).map((p) => `\`${p}\``).join(", ") + (paths.length > 3 ? ` (+${paths.length - 3} more)` : "");
    out.push(["Signals from the diff:", ...signals.map((s) => `- ${s.label}: ${shown(s.paths)}`)].join("\n"));
    if (danger?.door === "two-way" && signals.some((s) => s.oneWay)) {
      out.push("⚠ Recorded as two-way, but the diff touches migrations — confirm the rollback path.");
    }
  }
  if (!danger) out.push("_Assess it with `factory state set <X> <theme> .merge_danger …` and re-render._");
  return out.join("\n\n");
}

function renderEvidence(state) {
  const evidence = state.evidence;
  if (evidence == null || (Array.isArray(evidence) && evidence.length === 0)) return "_no before/after evidence recorded_";
  if (!Array.isArray(evidence)) throw new Error(".evidence must be an array");
  return evidence.map((entry, i) => {
    for (const key of ["claim", "before", "after"]) {
      if (typeof entry?.[key] !== "string" || !entry[key].trim()) throw new Error(`.evidence[${i}].${key} must be a non-empty string`);
    }
    return [`- **${entry.claim.replace(/\s*[\r\n]+\s*/g, " ")}**`,
      `  - Before: ${code(entry.before)}`,
      `  - After: ${code(entry.after)}`,
      ...(entry.ref ? [`  - Evidence: ${code(entry.ref)}`] : [])].join("\n");
  }).join("\n");
}

function renderSummaryBody(state, files) {
  const parts = [state.summary ?? "_no summary recorded in state.json_"];
  const visual = state.summary_visual;
  if (visual != null) {
    if (typeof visual !== "string" || !/^(`{3,}|~{3,})[^\n]*\n[\s\S]*\n(`{3,}|~{3,})\s*$/.test(visual.trim())) {
      throw new Error(".summary_visual must be one fenced code block");
    }
    if (visual.trim().split("\n").length > 40) throw new Error(".summary_visual is longer than 40 lines; pick a smaller view");
    parts.push(visual.trim());
  }
  parts.push(files ? ["```text", ...changedTree(files), "```"].join("\n") : "_changed files unavailable: no readable diff from `base_sha` in state.json_");
  return parts.join("\n\n");
}

function pr([projX, theme, templateArg]) {
  if (projX === "--selftest") {
    if (storySummary("complete") !== "complete") throw new Error("string story metadata changed");
    if (storySummary({ status: "complete", wave: 2 }) !== "complete — wave 2") throw new Error("object story metadata failed");
    if (storySummary({ title: "Register", status: "complete" }) !== "Register — complete") throw new Error("story title failed");
    console.log("✓ render pr story metadata self-test");
    return;
  }
  if (!projX || !theme) usage();

  const base = projDir(projX, theme);
  const templatePath = templateArg ?? templateFile("pr-body.md.tmpl");
  for (const f of [`${base}/state.json`, templatePath]) {
    if (!existsSync(f)) { console.error(`render.mjs: ${f} missing`); process.exit(2); }
  }

  const state = readJson(`${base}/state.json`);
  if (state.dev?.version === 1) {
    const cwd = realpathSync(process.cwd());
    const sameDir = (p) => { try { return realpathSync(p) === cwd; } catch { return p === cwd; } };
    const space = (state.dev.spaces ?? []).find((s) => s?.path && sameDir(s.path));
    if (!space) throw Error("Render the PR from the affected worktree");
    const { plan, waves } = devWaves(base, state, space.id) ?? { plan: readJson(join(base, "3-4_plan", "dev.json")), waves: null };
    state.branch = space.branch;
    state.base_sha = space.base;
    state.worktree = space;
    state.summary ??= state.dev.qa?.summary;
    state.docs_changed = state.dev.docs?.find(d=>d.id===space.id)?.files ?? [];
    state.merge_danger ??= plan.merge_danger;
    if (waves) state.waves = waves;
  }
  const files = changedFiles(state);
  const findings = findingsFor(base);
  const count = (pred) => findings.filter(pred).length;
  const stories = Object.entries(state.waves?.stories ?? {});

  const storiesBlock = stories.length
    ? stories.map(([us, metadata]) => `- ${us}: ${storySummary(metadata)}`).join("\n")
    : "_no per-story status recorded_";

  const gateSummary = [
    `- Waves: ${state.waves?.current ?? "?"}/${state.waves?.total ?? "?"} complete`,
    `- Findings: ${findings.length} total — ` +
      `${count((f) => f.status === "fixed")} fixed, ` +
      `${count((f) => f.status === "deferred")} deferred, ` +
      `${count((f) => f.status === "false-positive")} false-positive, ` +
      `${count((f) => f.status === "open")} open`,
    `- Open blocking (critical/high): ${count((f) => f.status === "open" && (f.severity === "critical" || f.severity === "high"))}`,
  ].join("\n");

  const gaps = externalPrerequisites(base);
  const knownGaps = gaps.length ? gaps.join("\n") : "none";

  const debt = findings.filter((f) => f.status === "deferred");
  const debtSection = debt.length
    ? ["| ID | Severity | File | Summary |", "|---|---|---|---|",
       ...debt.map((f) => `| ${f.id} | ${f.severity} | ${f.file ?? "—"} | ${f.summary.replaceAll("|", "\\|").replace(/\r\n|\r|\n/g, "<br>")} |`),
      ].join("\n")
    : "none";

  const releaseBlock = releaseChecklist(`${base}/3-4_plan/PROJ-${projX}-architecture.md`);

  const docChanges = (state.docs_changed ?? []).length
    ? state.docs_changed.map((d) => `- ${d}`).join("\n")
    : "—";

  const worktreeIsolation = state.worktree
    ? `dependencies: ${state.worktree.dependency_install ?? "unknown"}; ` +
      `.env.local: ${state.worktree.env_link_status ?? "unknown"}; ` +
      `database/auth infrastructure: shared; dev port: ${state.worktree.dev_port ?? "—"}`
    : "no PROJ worktree recorded";

  const worktreeCleanup = state.worktree
    ? `${state.worktree.cleanup_status ?? "pending"}` +
      (state.worktree.cleanup_reason ? ` — ${state.worktree.cleanup_reason}` : "")
    : "not applicable";

  process.stdout.write(fill(readFileSync(templatePath, "utf8"), {
    PROJ: state.proj,
    THEME: theme,
    BRANCH: state.branch ?? `proj/PROJ-${projX}`,
    BASE_SHA: state.base_sha ?? "—",
    SUMMARY_BODY: renderSummaryBody(state, files),
    EVIDENCE: renderEvidence(state),
    MERGE_DANGER: renderMergeDanger(state, files),
    STORIES: storiesBlock,
    GATE_SUMMARY: gateSummary,
    KNOWN_GAPS: knownGaps,
    RELEASE_PLAN: releaseBlock,
    DEBT_SECTION: debtSection,
    DEGRADATIONS: state.degraded ? degradedLine(state) : "none",
    WORKTREE_ISOLATION: worktreeIsolation,
    WORKTREE_CLEANUP: worktreeCleanup,
    DOC_CHANGES: docChanges,
    RENDERED_AT: new Date().toISOString(),
  }));
}

// ---- report ---------------------------------------------------------------
const today = new Date().toISOString().slice(0, 10);
const now = new Date().toISOString();
const shellQuote = (value) => `'${String(value).replaceAll("'", `'"'"'`)}'`;
const runnerScript = () => {
  const dirs = [process.env.FACTORY_RUNNER_DIR, join(here, "..", "runner"), join(here, "..", "..", "..", "runner")];
  const dir = dirs.find((d) => d && existsSync(join(d, "run-phase.sh")));
  return dir ? join(dir, "run-phase.sh") : null;
};
const safeP8Resume = (s) => {
  if (!s.worktree?.path) return null;
  const projX = String(s.proj ?? "").replace(/^PROJ-/, "");
  const runner = runnerScript();
  if (!runner || !/^\d+$/.test(projX) || typeof s.theme !== "string") return null;
  return `(cd ${shellQuote(s.worktree.path)} && ${shellQuote(runner)} P8 ${shellQuote(projX)} ${shellQuote(s.theme)})`;
};
const cleanupDisplay = (wt) =>
  wt?.cleanup_status === "removed" && existsSync(wt.path)
    ? "removal sealed; awaiting guarded cleanup"
    : (wt?.cleanup_status ?? "pending");

function morning([specsArg]) {
  const specsDir = specsArg ?? projectsRoot();
  if (!existsSync(specsDir)) { console.error(`render.mjs: ${specsDir} missing`); process.exit(2); }

  const projDirs = readdirSync(specsDir)
    .filter((d) => /^PROJ-\d+-/.test(d) && existsSync(join(specsDir, d, "state.json")))
    .sort();
  if (projDirs.length === 0) { console.error(`render.mjs: no PROJ-*/state.json under ${specsDir}`); process.exit(2); }

  let prs = 0, stops = 0, done = 0;
  const blocks = projDirs.map((dir) => {
    const base = join(specsDir, dir);
    const s = readJson(join(base, "state.json"));
    const f = findingsFor(base);
    const deferred = f.filter((x) => x.status === "deferred");
    const openBlocking = f.filter((x) => x.status === "open" && (x.severity === "critical" || x.severity === "high"));
    const wt = s.worktree;
    const isDev = s.dev?.version === 1;
    const devDeliveries = isDev && Array.isArray(s.dev.deliveries) ? s.dev.deliveries.filter((d) => d?.url) : [];
    const devSpaces = isDev && Array.isArray(s.dev.spaces) ? s.dev.spaces : [];
    const waves = s.waves ?? (isDev ? devWaves(base, s)?.waves : null);
    if (s.pr?.url || devDeliveries.length) prs++;
    if (s.status === "blocked") stops++;
    else if ((s.phase === "P8" && s.status === "done") || s.phase === "done") done++;

    const prLine = s.pr?.url
      ? `- **PR:** ${s.pr.url} (CI: ${s.pr.ci ?? "unknown"})`
      : devDeliveries.length
        ? `- **PR:** ${devDeliveries.map((d) => `${devDeliveries.length > 1 ? `${d.id}: ` : ""}${d.url} (CI: ${d.ci ?? "unknown"})`).join("; ")}`
        : "- **PR:** not created";
    const wtLine = wt
      ? `- **Worktree:** \`${wt.path}\` (${cleanupDisplay(wt)}${wt.cleanup_reason ? ` — ${wt.cleanup_reason}` : ""})`
      : devSpaces.length
        ? `- **Worktree${devSpaces.length > 1 ? "s" : ""}:** ${devSpaces.map((sp) => `\`${sp.path}\` (${sp.id}, branch \`${sp.branch}\`)`).join("; ")}`
        : "- **Worktree:** not recorded";

    const lines = [
      `## ${s.proj} (${s.theme}) — ${s.phase}:${s.status}`,
      "",
      prLine,
      `- **Waves:** ${waves?.current ?? "—"}/${waves?.total ?? "—"}`,
      "- **Wave-gate scope:** current ACs plus each wave's declared broad regressions; earlier AC commands are not implicitly rerun",
      `- **Findings:** ${f.length} total · ${openBlocking.length} open blocking · ${deferred.length} deferred debt`,
      ...externalPrerequisites(base),
      wtLine,
      wt
        ? `- **Isolation:** dependencies ${wt.dependency_install ?? "unknown"}; .env.local ${wt.env_link_status ?? "unknown"}; database/auth infrastructure shared; dev port ${wt.dev_port ?? "—"}`
        : "- **Isolation:** not recorded",
      s.degraded ? `- **Degradation:** ${degradedLine(s)}` : "- **Degradation:** none",
    ];
    if (s.status === "blocked") {
      lines.push(`- **STOPPED:** ${s.stop?.reason ?? "unknown"} — report: ${s.stop?.report ?? "missing"}`);
      if (s.stop?.rescue_branch) lines.push(`- **Cleanup:** rescue branch \`${s.stop.rescue_branch}\` to inspect/merge/delete`);
    }
    if (wt?.cleanup_status === "retained") {
      const retry = safeP8Resume(s);
      lines.push(retry
        ? `- **Safe cleanup resume (reseals, pushes, and re-polls exact HEAD):** \`${retry}\``
        : "- **Cleanup:** resume through P8 and obtain final green CI before running the guarded worktree helper");
    }
    if (deferred.length) {
      lines.push("", "  Deferred debt (decide at CP2):");
      for (const d of deferred) lines.push(`  - ${d.id} [${d.severity}] ${d.file ?? ""} — ${d.summary}`);
    }
    return lines.join("\n");
  });

  const oneliner = `${projDirs.length} PROJ(s): ${done} done, ${prs} PR(s) open, ${stops} stop report(s)`;
  const out = fill(readFileSync(templateFile("morning-report.md.tmpl"), "utf8"), {
    DATE: today,
    ONELINER: `**${oneliner}**`,
    PROJS: blocks.join("\n\n"),
  });
  const outPath = join(specsDir, `morning-report-${today}.md`);
  writeFileSync(outPath, out);
  console.log(oneliner);
  console.log(`report: ${outPath}`);
}

function stop(rest) {
  const [projX, theme] = rest;
  if (!projX || !theme) usage();
  const reasonIdx = rest.indexOf("--reason");
  if (reasonIdx < 0 || !rest[reasonIdx + 1]) usage();
  const reason = rest[reasonIdx + 1];
  const errIdx = rest.indexOf("--error-file");
  const errFile = errIdx >= 0 ? rest[errIdx + 1] : null;

  const base = projDir(projX, theme);
  if (!existsSync(join(base, "state.json"))) { console.error(`render.mjs: ${base}/state.json missing`); process.exit(2); }
  const s = readJson(join(base, "state.json"));
  const isDev = s.dev?.version === 1;
  const devSpaces = isDev && Array.isArray(s.dev.spaces) ? s.dev.spaces : [];
  const waves = s.waves ?? (isDev ? devWaves(base, s)?.waves : null);

  let errorOutput = "(no captured output)";
  if (errFile && existsSync(errFile)) {
    const raw = readFileSync(errFile, "utf8").split("\n");
    errorOutput = raw.slice(-120).join("\n").trim() || errorOutput;
  }

  const lanes = (s.lanes ?? []).slice(-4).map(
    (l) => `- lane ${l.provider}/${l.role} (${l.phase}): exit ${l.exit_code ?? "running?"} — output: ${l.output_file ?? "—"}`,
  );
  const branchLine = s.branch || s.base_sha || !devSpaces.length
    ? `- Branch: \`${s.branch ?? "—"}\` (base ${s.base_sha ?? "—"})`
    : `- Branch${devSpaces.length > 1 ? "es" : ""}: ${devSpaces.map((sp) => `${devSpaces.length > 1 ? `${sp.id}: ` : ""}\`${sp.branch ?? "—"}\` (base ${sp.base ?? "—"})`).join("; ")}`;
  const worktreeLine = s.worktree
    ? `- Worktree: \`${s.worktree.path}\` from control \`${s.worktree.control_path}\` (${cleanupDisplay(s.worktree)}${s.worktree.cleanup_reason ? ` — ${s.worktree.cleanup_reason}` : ""})`
    : devSpaces.length
      ? `- Worktree${devSpaces.length > 1 ? "s" : ""}: ${devSpaces.map((sp) => `\`${sp.path}\`${devSpaces.length > 1 ? ` (${sp.id})` : ""} from control \`${sp.control}\``).join("; ")}`
      : "- Worktree: not recorded";
  const stateSummary = [
    `- Phase/status: ${s.phase}:${s.status}`,
    branchLine,
    worktreeLine,
    s.worktree
      ? `- Isolation: dependencies ${s.worktree.dependency_install ?? "unknown"}; .env.local ${s.worktree.env_link_status ?? "unknown"}; database/auth infrastructure shared; dev port ${s.worktree.dev_port ?? "—"}`
      : null,
    `- Waves: ${waves?.current ?? "—"}/${waves?.total ?? "—"}; stories: ${
      Object.entries(waves?.stories ?? {}).map(([us, st]) => `${us}=${storySummary(st)}`).join(", ") || "—"
    }`,
    ...lanes,
    ...externalPrerequisites(base),
  ].filter(Boolean).join("\n");

  const cleanup = [
    s.stop?.rescue_branch ? `- Rescue branch \`${s.stop.rescue_branch}\`: inspect, salvage, delete` : null,
    `- Lane output files under \`${base}/5_progress/lanes/\`: review, then remove`,
    s.worktree?.path
      ? (safeP8Resume(s)
          ? `- Retained PROJ worktree \`${s.worktree.path}\`: after resolving the stop, resume P8 (reseal, push, exact-head CI, guarded cleanup) with \`${safeP8Resume(s)}\``
          : `- Retained PROJ worktree \`${s.worktree.path}\`: resume through P8 and obtain final green CI before running \`scripts/factory worktree cleanup\``)
      : devSpaces.length
        ? `- Retained dev worktree${devSpaces.length > 1 ? "s" : ""} (${devSpaces.map((sp) => `\`${sp.path}\``).join(", ")}): evidence, do not delete before reading`
        : "- Open worktrees / dev servers (if any): documented above — evidence, do not delete before reading",
  ].filter(Boolean).join("\n");

  const nextAction = isDev
    ? `Fix the stop cause, then inspect with \`bash scripts/factory dev next ${s.proj}-${s.theme}\` ` +
      `and resume with \`bash scripts/factory dev run ${s.proj}-${s.theme}\`.`
    : `Fix the stop cause, then resume with ` +
      `\`bash scripts/factory state transition ${projX} ${theme} ${s.phase} running\` ` +
      `and re-run \`runner/run-phase.sh ${s.phase} ${projX} ${theme}\`.`;

  const out = fill(readFileSync(templateFile("stop-report.md.tmpl"), "utf8"), {
    PROJ: s.proj,
    THEME: s.theme,
    DATE: now,
    PHASE_STATUS: `${s.phase}:${s.status}`,
    REASON: reason,
    ERROR_OUTPUT: errorOutput,
    STATE_SUMMARY: stateSummary,
    CLEANUP: cleanup,
    NEXT_ACTION: nextAction,
  });

  mkdirSync(join(base, "5_progress"), { recursive: true });
  const outPath = join(base, "5_progress", "stop-report.md");
  writeFileSync(outPath, out);
  console.log(`stop report: ${outPath}`);
}

try {
  if (kind === "pr") pr(args);
  else if (kind === "report" && args[0] === "morning") morning(args.slice(1));
  else if (kind === "report" && args[0] === "stop") stop(args.slice(1));
  else usage();
} catch (error) {
  console.error(`render.mjs: ${error.message}`);
  process.exitCode = 1;
}
