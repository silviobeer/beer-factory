#!/usr/bin/env node
// Real-writer end-to-end telemetry replay & validation suite.
// Drives ONLY the real current writers via `skills/beerfac_factory/scripts/factory` (no hand-written events.jsonl lines
// for events that real writers produce) plus anonymized real-format provider transcripts (Claude subagents & Codex rollouts),
// then validates every emitted event against validateEvent() and verifies `factory timeline` reports across both a completed
// run (PROJ-950) and an interrupted/blocked/dropped run (PROJ-951).
process.env.FACTORY_ENV = "/dev/null";
delete process.env.FACTORY_PROJECTS_DIR;

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const FACTORY = path.join(ROOT, "skills/beerfac_factory/scripts/factory");
const LOG_MJS = path.join(ROOT, "skills/beerfac_5_implementing/scripts/log.mjs");
const QA_SCRIPTS = path.join(ROOT, "skills/beerfac_6_qa/scripts");

const temp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "factory-telemetry-replay-")));
const repo = path.join(temp, "repo");
const binDir = path.join(temp, "bin");
const claudeDir = path.join(temp, "claude-projects");
const codexDir = path.join(temp, "codex-sessions");

function baseEnv(extra = {}) {
  const env = { ...process.env };
  delete env.FACTORY_PROJECTS_DIR;
  delete env.FACTORY_RUN_ID;
  delete env.FACTORY_LOG;
  delete env.FACTORY_GATE_ROUND_ID;
  return {
    ...env,
    FACTORY_ENV: "/dev/null",
    FACTORY_LOG_STRICT: "1",
    CLAUDE_CONFIG_DIR: path.join(temp, "isolated-claude-home"),
    CODEX_HOME: path.join(temp, "isolated-codex-home"),
    PATH: `${binDir}:${env.PATH ?? ""}`,
    ...extra,
  };
}

function runCmd(cmd, args, { cwd = repo, env = {}, input, expectStatus = 0 } = {}) {
  const res = spawnSync(cmd, args, { cwd, encoding: "utf8", input, env: baseEnv(env) });
  if (expectStatus !== null && res.status !== expectStatus) {
    throw new Error(
      `command failed (expected rc=${expectStatus}, got rc=${res.status}): ${cmd} ${args.join(" ")}\n` +
      `--- stdout ---\n${res.stdout}\n--- stderr ---\n${res.stderr}`,
    );
  }
  return res;
}

const factory = (args, opts = {}) => runCmd("bash", [FACTORY, ...args], opts);
const git = (args, opts = {}) => runCmd("git", args, opts);

function writeFile(relPath, content) {
  const full = path.join(repo, relPath);
  fs.mkdirSync(path.dirname(full), { recursive: true });
  fs.writeFileSync(full, content);
  return full;
}

function readJson(relPath) {
  return JSON.parse(fs.readFileSync(path.join(repo, relPath), "utf8"));
}

function readEventLines(projX, theme) {
  const file = path.join(repo, `specs/PROJ-${projX}-${theme}/logs/events.jsonl`);
  assert.ok(fs.existsSync(file), `events.jsonl missing for PROJ-${projX}-${theme}`);
  const raw = fs.readFileSync(file, "utf8");
  assert.equal(raw.includes(temp), false, `absolute temp path leaked into PROJ-${projX}-${theme} events.jsonl`);
  return raw.split("\n").filter(Boolean).map((line) => JSON.parse(line));
}

function setupBaseRepo() {
  fs.mkdirSync(repo, { recursive: true });
  fs.mkdirSync(binDir, { recursive: true });
  fs.mkdirSync(path.join(repo, "scripts"), { recursive: true });

  // Stub coderabbit CLI (returns clean valid JSONL status line, exit 0)
  const crStub = path.join(binDir, "coderabbit");
  fs.writeFileSync(crStub, '#!/usr/bin/env bash\nprintf \'{"type":"status","message":"reviewing"}\\n\'\nexit 0\n', { mode: 0o755 });

  // Copy real findings ledger helpers into repo/scripts so wave-gate.sh enables LEDGER_AVAILABLE=true
  for (const name of ["findings.mjs", "findings-store.mjs", "projects-root.mjs", "log.mjs"]) {
    fs.copyFileSync(path.join(QA_SCRIPTS, name), path.join(repo, "scripts", name));
  }

  // Minimal docs/ baseline required by compile-context.mjs
  writeFile("docs/PRODUCT.md", "# Product\nReplay test product baseline.\n");
  writeFile("docs/ARCHITECTURE.md", "# Architecture\n## Invariants\n- All endpoints validate input.\n");
  writeFile("docs/GUIDELINES.md", "# Guidelines\n- Keep handlers thin and typed.\n");
  writeFile("docs/test-conventions.md", "# Test Conventions\n- One deterministic test per AC.\n");
  writeFile("docs/DESIGN-SYSTEM.md", "# Design System\n- Use semantic surface tokens.\n");
  writeFile("docs/security-baseline.md", "# Security Baseline\n- Enforce authentication on every mutating route.\n");
  writeFile("docs/review-checklist.md", "## Antipatterns\n- Avoid unvalidated input.\n## Known Debt\n- None.\n");
  writeFile("docs/components.md", "# Components\n- Button: primary action button\n");
  writeFile(".gitignore", ".scannerwork/\n");

  git(["init", "-q"]);
  git(["config", "user.email", "replay@example.invalid"]);
  git(["config", "user.name", "Telemetry Replay"]);
  git(["add", "-A"]);
  git(["commit", "-qm", "chore: initial repo baseline"]);
}

function archDoc(projX, theme, prds) {
  const prdList = prds.map((p) => `- PROJ-${projX}-${p}: scope ${p}`).join("\n");
  const decisions = prds.map((p, idx) =>
    `### Decision ${idx + 1}: Deterministic ${p} contract\n` +
    `**Affects:** ${p}\n` +
    `**Summary:** Keep ${p} state changes explicit and verifiable.\n` +
    `Detailed rationale for ${p} lives here and is omitted from the implementer view.\n`,
  ).join("\n");
  return [
    `# PROJ-${projX} Architecture — ${theme}`,
    "",
    "## Overview",
    `End-to-end replay architecture for PROJ-${projX}.`,
    "",
    "## PRDs Covered",
    prdList,
    "",
    "## Repositories Touched",
    "| Repository | Change | PRDs | Baseline | Depends on |",
    "|---|---|---|---|---|",
    `| replay-app | Feature implementation | ${prds.join(", ")} | own | - |`,
    "",
    "## Implementation on the Current System",
    `### ${prds[0]}: core`,
    "- **Builds on:** existing service module",
    "",
    "## System Boundaries",
    "```mermaid",
    "flowchart LR",
    "  UI-->API",
    "```",
    "",
    "## Quality Attributes",
    "| Lens | Applies | Risks | Answer |",
    "|---|---|---|---|",
    "| Security | no | - | n/a: internal fixture |",
    "",
    "## Data Model",
    `- ReplayRecord: owned by ${prds[0]}`,
    "",
    "## Key Flows",
    "### Flow 1: Request lifecycle",
    `**Affects:** ${prds[0]}`,
    "**Summary:** Validate payload, persist record, and emit response.",
    "",
    "## Cross-Cutting Tech Decisions",
    decisions,
    "### Decision 99: Auth on every route",
    "**Affects:** all",
    "**Changes baseline:** docs/ARCHITECTURE.md § Invariants",
    "**Summary:** Every route verifies the session before mutating state.",
    "",
    "## UI Implementation Constraints",
    "- Render loading and empty states explicitly.",
    "",
  ].join("\n");
}

try {
  const { validateEvent, collectUsage } = await import(pathToFileURL(LOG_MJS).href);
  setupBaseRepo();

  // =================================================================================================================
  // SCENARIO 1: Completed PROJ (PROJ-950-replay-complete)
  // =================================================================================================================
  const env950 = { FACTORY_RUN_ID: "run-replay-950" };
  const p950 = "specs/PROJ-950-replay-complete";
  fs.mkdirSync(path.join(repo, p950, "3-4_plan"), { recursive: true });
  fs.mkdirSync(path.join(repo, p950, "5_progress"), { recursive: true });

  writeFile(`${p950}/3-4_plan/PROJ-950-architecture.md`, archDoc(950, "replay-complete", ["PRD-1"]));
  writeFile(
    `${p950}/3-4_plan/PROJ-950-wave-1-plan.md`,
    [
      "# Wave 1",
      "",
      "**PRDs involved:** PROJ-950-PRD-1",
      "",
      "## User Stories in this Wave",
      "",
      "| US ID | Scope | Agent Type | Complexity | Can start when |",
      "|---|---|---|---|---|",
      "| PROJ-950-PRD-1-US-1 | backend | backend-implementer | sonnet | immediately |",
      "| PROJ-950-PRD-1-US-2 | full-stack | implementer | opus | immediately |",
      "",
      "## PROJ-950-PRD-1-US-1: Persist replay record",
      "**Scope:** backend → backend-implementer",
      "",
      "- [ ] PROJ-950-PRD-1-US-1-AC-1: Stores validated record",
      "",
      "## PROJ-950-PRD-1-US-2: Display and update replay status",
      "**Scope:** full-stack → implementer",
      "**Split:** `contract`",
      "",
      "- [ ] PROJ-950-PRD-1-US-2-AC-1: Updates status across API and UI",
      "",
    ].join("\n"),
  );
  writeFile(
    `${p950}/3-4_plan/wave-gate-config.json`,
    JSON.stringify(
      {
        coderabbit: { enabled: true },
        build_cmd: "true",
        lint_cmd: "true",
        timeouts: { ac_seconds: 10, build_seconds: 10, coderabbit_seconds: 10, browser_seconds: 10 },
        waves: {
          "1": {
            advisory_severities: [],
            ac_commands: [
              {
                id: "PROJ-950-PRD-1-US-1-AC-1",
                task: "T-US1",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/us1.test.ts"],
                auth_consuming: false,
              },
              {
                id: "PROJ-950-PRD-1-US-2-AC-1",
                task: "T-US2",
                command: "if [[ -f src/us2-fixed.ts ]]; then printf 'Running 1 test\\n1 passed\\n'; else printf 'Running 1 test\\n'; exit 2; fi",
                test_files: ["tests/us2.test.ts"],
                auth_consuming: false,
              },
            ],
            regression_commands: [
              {
                label: "broad",
                command: "printf 'Running 2 tests\\n2 passed\\n'",
                test_files: ["tests/regression.test.ts"],
                auth_consuming: false,
                require_non_empty_selection: true,
              },
            ],
          },
        },
      },
      null,
      2,
    ) + "\n",
  );
  writeFile(`${p950}/5_progress/PROJ-950-progress.md`, "# Progress — PROJ-950\n");
  writeFile("tests/us1.test.ts", "// US-1 acceptance test\n");
  writeFile("tests/us2.test.ts", "// US-2 acceptance test\n");
  writeFile("tests/regression.test.ts", "// Wave 1 regression test\n");

  const baseSha950 = git(["rev-parse", "HEAD"]).stdout.trim();

  // 1. State init and transitions CP1 -> P0 -> P5
  factory(["state", "init", "950", "replay-complete"], { env: env950 });
  factory(["state", "set", "950", "replay-complete", ".base_sha", JSON.stringify(baseSha950)], { env: env950 });
  for (const [phase, status] of [
    ["CP1", "running"],
    ["CP1", "approved"],
    ["P0", "running"],
    ["P0", "done"],
    ["P5", "running"],
  ]) {
    factory(["state", "transition", "950", "replay-complete", phase, status], { env: env950 });
  }
  factory(
    [
      "state",
      "set",
      "950",
      "replay-complete",
      ".waves",
      JSON.stringify({ current: 1, total: 1, stories: { "PROJ-950-PRD-1-US-1": "done", "PROJ-950-PRD-1-US-2": "done" } }),
    ],
    { env: env950 },
  );

  // 2. Compile context for wave 1
  factory(["render", "context", "compile", "950", "replay-complete", "--wave", "1"], { env: env950 });
  assert.ok(fs.existsSync(path.join(repo, p950, "context/workers/wave-1/PROJ-950-PRD-1-US-1.md")));
  assert.ok(fs.existsSync(path.join(repo, p950, "context/workers/wave-1/PROJ-950-PRD-1-US-2.backend.md")));
  assert.ok(fs.existsSync(path.join(repo, p950, "context/workers/wave-1/PROJ-950-PRD-1-US-2.frontend.md")));
  const ctxLoad950 = readJson(`${p950}/5_progress/context-load.json`);
  assert.match(ctxLoad950.waves["1"].compile_id, /^cmp_\d+_[0-9a-f]{8}$/);
  assert.equal(ctxLoad950.waves["1"].wave_id, "PROJ-950-w1");
  assert.ok(ctxLoad950.waves["1"].workers.every((w) => w.preamble_duplicated_tokens > 0));

  // Commit setup + compiled context so wave-gate.sh sees a clean worktree, then tag wave-1 base
  git(["add", "-A"]);
  git(["commit", "-qm", "chore(PROJ-950): prepare wave 1"]);
  git(["tag", "-f", "wave-1-start-PROJ-950"]);

  // 3. Log real worker lifecycle events (4 workers across claude, codex, gemini)
  const us1Start = JSON.parse(
    factory(
      [
        "log", "worker", "950", "replay-complete", "start",
        "--wave", "1", "--id", "PROJ-950-PRD-1-US-1", "--role", "backend-implementer",
        "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
        "--mode", "parallel", "--session-id", "claude-sess-us1", "--echo",
      ],
      { env: env950 },
    ).stdout.trim(),
  );
  const us1Attempt = us1Start.data.attempt_id;
  assert.match(us1Attempt, /^att_\d+_[0-9a-f]{8}$/, "Worker 1 should get an auto-generated attempt_id");
  factory(
    [
      "log", "worker", "950", "replay-complete", "end",
      "--wave", "1", "--id", "PROJ-950-PRD-1-US-1", "--role", "backend-implementer",
      "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
      "--mode", "parallel", "--attempt", us1Attempt, "--session-id", "claude-sess-us1", "--outcome", "ok",
    ],
    { env: env950 },
  );

  factory(
    [
      "log", "worker", "950", "replay-complete", "start",
      "--wave", "1", "--id", "PROJ-950-PRD-1-US-2.backend", "--role", "backend-implementer",
      "--provider", "codex", "--model", "gpt-5.1-codex", "--tier", "strong",
      "--mode", "parallel", "--attempt", "att-us2-be-1",
    ],
    { env: env950 },
  );
  factory(
    [
      "log", "worker", "950", "replay-complete", "end",
      "--wave", "1", "--id", "PROJ-950-PRD-1-US-2.backend", "--role", "backend-implementer",
      "--provider", "codex", "--model", "gpt-5.1-codex", "--tier", "strong",
      "--mode", "parallel", "--attempt", "att-us2-be-1", "--outcome", "ok",
    ],
    { env: env950 },
  );

  const us2FeStart = JSON.parse(
    factory(
      [
        "log", "worker", "950", "replay-complete", "start",
        "--wave", "1", "--id", "PROJ-950-PRD-1-US-2.frontend", "--role", "frontend-implementer",
        "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
        "--mode", "parallel", "--echo",
      ],
      { env: env950 },
    ).stdout.trim(),
  );
  const us2FeAttempt = us2FeStart.data.attempt_id;
  assert.match(us2FeAttempt, /^att_\d+_[0-9a-f]{8}$/, "Worker 3 should get an auto-generated attempt_id");
  factory(
    [
      "log", "worker", "950", "replay-complete", "end",
      "--wave", "1", "--id", "PROJ-950-PRD-1-US-2.frontend", "--role", "frontend-implementer",
      "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
      "--mode", "parallel", "--attempt", us2FeAttempt, "--outcome", "ok",
    ],
    { env: env950 },
  );

  const fixStart = JSON.parse(
    factory(
      [
        "log", "worker", "950", "replay-complete", "start",
        "--wave", "1", "--id", "F-PROJ-950-001", "--role", "micro-fixer", "--kind", "fix",
        "--provider", "gemini", "--model", "gemini-2.5-pro", "--tier", "standard",
        "--mode", "sequential", "--echo",
      ],
      { env: env950 },
    ).stdout.trim(),
  );
  factory(
    [
      "log", "worker", "950", "replay-complete", "end",
      "--wave", "1", "--id", "F-PROJ-950-001", "--role", "micro-fixer", "--kind", "fix",
      "--provider", "gemini", "--model", "gemini-2.5-pro", "--tier", "standard",
      "--mode", "sequential", "--attempt", fixStart.data.attempt_id, "--outcome", "ok",
    ],
    { env: env950 },
  );

  // 4. Real wave gate rounds:
  // Round 1 (--ac-only): US-1 passes, US-2 fails (exit 1)
  factory(["gate", "wave", "--ac-only", "1", "950", "replay-complete"], { env: env950, expectStatus: 1 });
  const ralph1AfterR1 = readJson(`${p950}/5_progress/ralph-wave-1.json`);
  assert.equal(ralph1AfterR1.rounds.length, 1);
  assert.deepEqual(ralph1AfterR1.rounds[0].acs.passed, ["PROJ-950-PRD-1-US-1-AC-1"]);
  assert.deepEqual(ralph1AfterR1.rounds[0].acs.failed, ["PROJ-950-PRD-1-US-2-AC-1"]);
  assert.deepEqual(ralph1AfterR1.rounds[0].acs.untested, []);

  // Recovery stage 1
  factory(
    [
      "log", "recovery", "950", "replay-complete",
      "--wave", "1", "--stage", "1", "--trigger", "ac_red",
      "--failed", "PROJ-950-PRD-1-US-2-AC-1", "--root-cause", "implementation", "--resolved", "true",
    ],
    { env: env950 },
  );

  // Fix US-2 and commit
  writeFile("src/us2-fixed.ts", "export const statusFixed = true;\n");
  git(["add", "src/us2-fixed.ts"]);
  git(["commit", "-qm", "fix(us2): satisfy US-2 AC-1"]);
  const fixSha950 = git(["rev-parse", "HEAD"]).stdout.trim();

  // Round 2 (--ac-only): passes -> closes outer_ralph
  factory(["gate", "wave", "--ac-only", "1", "950", "replay-complete"], { env: env950, expectStatus: 0 });

  // Round 3 (full wave gate): passes -> records wave build + closes wave_gate
  factory(["gate", "wave", "1", "950", "replay-complete"], { env: env950, expectStatus: 0 });

  // 5. Real findings add & set-status with attribution
  factory(
    [
      "findings", "add", "950", "replay-complete",
      "--wave", "1", "--story", "PROJ-950-PRD-1-US-2",
      "--author-role", "backend-implementer", "--author-model", "gpt-5.1-codex",
      "--axis", "spec", "--root-cause", "implementation",
    ],
    {
      env: env950,
      input: JSON.stringify({
        source: "review",
        severity: "medium",
        summary: "Ensure status transition validates enum value",
        file: "src/us2-fixed.ts",
        line: 1,
      }) + "\n",
    },
  );
  const findings950 = readJson(`${p950}/5_progress/findings.json`);
  assert.equal(findings950.findings.length, 1);
  const findingId950 = findings950.findings[0].id;
  factory(
    [
      "findings", "set-status", "950", "replay-complete",
      findingId950, "fixed", fixSha950, "--root-cause", "implementation",
    ],
    { env: env950 },
  );

  // 6. Real quality run (lint, complementing record-build already emitted by full wave gate)
  factory(["quality", "950", "replay-complete", "run", "lint"], { env: env950 });

  // 7. Record a realistic runner lane via state append + log emit lane.completed
  factory(
    [
      "state", "append", "950", "replay-complete", ".lanes",
      JSON.stringify({
        lane: "claude:implement",
        phase: "P5",
        provider: "claude",
        role: "lead",
        model: "claude-sonnet-4-6",
        exit_code: 0,
        session_id: "lane-sess-950",
        started_at: "2026-12-09T07:00:00Z",
        ended_at: "2026-12-09T07:05:00Z",
        tokens: 45000,
        cost_usd: 0.42,
      }),
    ],
    { env: env950 },
  );
  factory(
    [
      "log", "emit", "950", "replay-complete", "lane.completed",
      "--phase", "P5", "--status", "ok", "--duration-ms", "300000",
      "--actor", JSON.stringify({ kind: "runner", provider: "claude", model: "claude-sonnet-4-6" }),
      "--data", JSON.stringify({
        lane: "claude:implement",
        provider: "claude",
        role: "lead",
        model: "claude-sonnet-4-6",
        exit_code: 0,
        session_id: "lane-sess-950",
        tokens: 45000,
        tokens_in: 30000,
        tokens_out: 5000,
        cache_read_tokens: 8000,
        cache_creation_tokens: 2000,
        cost_usd: 0.42,
        num_turns: 6,
      }),
    ],
    { env: env950 },
  );

  // 8. Anonymized real-format provider transcripts + real `factory log collect-usage`
  const encodedRepo = repo.replace(/[^A-Za-z0-9]/g, "-");
  const claudeSubagents = path.join(claudeDir, encodedRepo, "session-950", "subagents");
  const codexDayDir = path.join(codexDir, "2026/12/09");
  fs.mkdirSync(claudeSubagents, { recursive: true });
  fs.mkdirSync(codexDayDir, { recursive: true });

  // Claude transcript 1 (US-1): split assistant message with shared message.id, verified Read, costUSD present -> matched by session-id
  fs.writeFileSync(
    path.join(claudeSubagents, "agent-claude-sess-us1.jsonl"),
    [
      JSON.stringify({
        type: "user",
        timestamp: "2026-12-09T07:01:00.000Z",
        message: { role: "user", content: "Implement PROJ-950-PRD-1-US-1." },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:01:01.000Z",
        message: {
          id: "msg_us1_t1",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [{ type: "text", text: "Reading worker brief." }],
          usage: { input_tokens: 10, cache_read_input_tokens: 6000, cache_creation_input_tokens: 2000, output_tokens: 15 },
        },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:01:01.500Z",
        costUSD: 0.0125,
        message: {
          id: "msg_us1_t1",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [
            {
              type: "tool_use",
              id: "toolu_us1_read",
              name: "Read",
              input: { file_path: `${repo}/${p950}/context/workers/wave-1/PROJ-950-PRD-1-US-1.md` },
            },
          ],
          usage: { input_tokens: 10, cache_read_input_tokens: 6000, cache_creation_input_tokens: 2000, output_tokens: 80 },
        },
      }),
      JSON.stringify({
        type: "user",
        timestamp: "2026-12-09T07:01:02.000Z",
        message: {
          role: "user",
          content: [{ type: "tool_result", tool_use_id: "toolu_us1_read", is_error: false, content: "(compiled brief)" }],
        },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:02:30.000Z",
        costUSD: 0.0215,
        message: {
          id: "msg_us1_t2",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [{ type: "text", text: "Brief: PROJ-950-PRD-1-US-1\nDone." }],
          usage: { input_tokens: 15, cache_read_input_tokens: 8000, cache_creation_input_tokens: 3500, output_tokens: 320 },
        },
      }),
    ].join("\n") + "\n",
  );
  fs.writeFileSync(
    path.join(claudeSubagents, "agent-claude-sess-us1.meta.json"),
    JSON.stringify({ agentType: "factory-backend-implementer", finished: true }),
  );

  // Claude transcript 2 (US-2.frontend): first Read fails (is_error: true), second Read succeeds, NO costUSD -> matched by worker-file, partial coverage
  fs.writeFileSync(
    path.join(claudeSubagents, "agent-claude-us2-fe.jsonl"),
    [
      JSON.stringify({
        type: "user",
        timestamp: "2026-12-09T07:01:10.000Z",
        message: { role: "user", content: "Implement frontend slice." },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:01:11.000Z",
        message: {
          id: "msg_fe_t1",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [
            {
              type: "tool_use",
              id: "toolu_fe_bad",
              name: "Read",
              input: { file_path: `${repo}/${p950}/context/workers/wave-1/PROJ-950-PRD-1-US-99.md` },
            },
          ],
          usage: { input_tokens: 8, cache_read_input_tokens: 5000, cache_creation_input_tokens: 1800, output_tokens: 40 },
        },
      }),
      JSON.stringify({
        type: "user",
        timestamp: "2026-12-09T07:01:11.200Z",
        message: {
          role: "user",
          content: [{ type: "tool_result", tool_use_id: "toolu_fe_bad", is_error: true, content: "ENOENT: no such file" }],
        },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:01:12.000Z",
        message: {
          id: "msg_fe_t2",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [
            {
              type: "tool_use",
              id: "toolu_fe_ok",
              name: "Read",
              input: { file_path: `${repo}/${p950}/context/workers/wave-1/PROJ-950-PRD-1-US-2.frontend.md` },
            },
          ],
          usage: { input_tokens: 12, cache_read_input_tokens: 6800, cache_creation_input_tokens: 400, output_tokens: 55 },
        },
      }),
      JSON.stringify({
        type: "user",
        timestamp: "2026-12-09T07:01:12.300Z",
        message: {
          role: "user",
          content: [{ type: "tool_result", tool_use_id: "toolu_fe_ok", is_error: false, content: "(compiled frontend brief)" }],
        },
      }),
      JSON.stringify({
        type: "assistant",
        timestamp: "2026-12-09T07:03:00.000Z",
        message: {
          id: "msg_fe_t3",
          role: "assistant",
          model: "claude-sonnet-4-6",
          content: [{ type: "text", text: "Implemented US-2 frontend view." }],
          usage: { input_tokens: 20, cache_read_input_tokens: 7200, cache_creation_input_tokens: 3800, output_tokens: 410 },
        },
      }),
    ].join("\n") + "\n",
  );
  fs.writeFileSync(
    path.join(claudeSubagents, "agent-claude-us2-fe.meta.json"),
    JSON.stringify({ agentType: "factory-frontend-implementer", finished: true }),
  );

  // Codex rollout (US-2.backend): duplicate token_count refresh must not double-count turns; Attempt: att-us2-be-1 -> matched by attempt-id
  fs.writeFileSync(
    path.join(codexDayDir, "rollout-2026-12-09T07-00-00-codex-sess-us2.jsonl"),
    [
      JSON.stringify({ timestamp: "2026-12-09T07:00:00.000Z", type: "session_meta", payload: { id: "codex-sess-us2", cwd: repo } }),
      JSON.stringify({ timestamp: "2026-12-09T07:00:00.100Z", type: "event_msg", payload: { type: "task_started" } }),
      JSON.stringify({ timestamp: "2026-12-09T07:00:00.200Z", type: "turn_context", payload: { cwd: repo, model: "gpt-5.1-codex" } }),
      JSON.stringify({
        timestamp: "2026-12-09T07:00:01.000Z",
        type: "response_item",
        payload: {
          type: "function_call",
          name: "exec_command",
          call_id: "call_us2_be_1",
          arguments: JSON.stringify({ cmd: `cat ${p950}/context/workers/wave-1/PROJ-950-PRD-1-US-2.backend.md` }),
        },
      }),
      JSON.stringify({
        timestamp: "2026-12-09T07:00:01.200Z",
        type: "response_item",
        payload: { type: "function_call_output", call_id: "call_us2_be_1", output: "(compiled backend brief)" },
      }),
      JSON.stringify({
        timestamp: "2026-12-09T07:00:01.500Z",
        type: "event_msg",
        payload: {
          type: "token_count",
          info: {
            total_token_usage: { input_tokens: 11000, cached_input_tokens: 3000, cache_write_input_tokens: 0, output_tokens: 180 },
            last_token_usage: { input_tokens: 11000, cached_input_tokens: 3000, cache_write_input_tokens: 0, output_tokens: 180 },
          },
        },
      }),
      // Duplicate rate-limit refresh (same total_token_usage) -> must NOT count as a second turn
      JSON.stringify({
        timestamp: "2026-12-09T07:00:01.600Z",
        type: "event_msg",
        payload: {
          type: "token_count",
          info: {
            total_token_usage: { input_tokens: 11000, cached_input_tokens: 3000, cache_write_input_tokens: 0, output_tokens: 180 },
            last_token_usage: { input_tokens: 11000, cached_input_tokens: 3000, cache_write_input_tokens: 0, output_tokens: 180 },
          },
        },
      }),
      JSON.stringify({
        timestamp: "2026-12-09T07:01:00.000Z",
        type: "response_item",
        payload: {
          type: "message",
          role: "assistant",
          content: [{ type: "output_text", text: "Attempt: att-us2-be-1\nBackend slice implemented." }],
        },
      }),
      JSON.stringify({
        timestamp: "2026-12-09T07:01:00.200Z",
        type: "event_msg",
        payload: {
          type: "token_count",
          info: {
            total_token_usage: { input_tokens: 28000, cached_input_tokens: 13000, cache_write_input_tokens: 0, output_tokens: 650 },
            last_token_usage: { input_tokens: 17000, cached_input_tokens: 10000, cache_write_input_tokens: 0, output_tokens: 470 },
          },
        },
      }),
      JSON.stringify({ timestamp: "2026-12-09T07:01:01.000Z", type: "event_msg", payload: { type: "task_complete" } }),
    ].join("\n") + "\n",
  );

  const collectOut = factory(
    [
      "log", "collect-usage", "950", "replay-complete",
      "--claude-dir", claudeDir, "--codex-dir", codexDir, "--worktree", repo,
    ],
    { env: env950 },
  ).stdout;
  assert.match(collectOut, /3 worker\.usage event\(s\) written; 0 already collected, 0 transcript\(s\) of no worker, 0 still running/);

  // Idempotency & by_provider check via CLI and in-process collectUsage API
  const collectAgain = factory(
    [
      "log", "collect-usage", "950", "replay-complete",
      "--claude-dir", claudeDir, "--codex-dir", codexDir, "--worktree", repo,
    ],
    { env: env950 },
  ).stdout;
  assert.match(collectAgain, /0 worker\.usage event\(s\) written; 3 already collected/);
  const prevCwd = process.cwd();
  process.chdir(repo);
  try {
    const summary = collectUsage("950", "replay-complete", { claudeDir, codexDir, worktree: repo });
    assert.deepEqual(summary.by_provider, {
      claude: { matched: 0, collected: 2, unmatched: 0, running: 0 },
      codex: { matched: 0, collected: 1, unmatched: 0, running: 0 },
    });
  } finally {
    process.chdir(prevCwd);
  }

  // 9. Transition P5:done -> P6 -> P7 -> P8:done
  for (const [phase, status] of [
    ["P5", "done"],
    ["P6", "running"],
    ["P6", "done"],
    ["P7", "running"],
    ["P7", "done"],
    ["P8", "running"],
    ["P8", "done"],
  ]) {
    factory(["state", "transition", "950", "replay-complete", phase, status], { env: env950 });
  }
  git(["branch", "-f", "proj/PROJ-950", "HEAD"]);
  factory(["state", "set", "950", "replay-complete", ".branch", '"proj/PROJ-950"'], { env: env950 });

  // Validate EVERY single line in PROJ-950 events.jsonl via validateEvent() and verify run_id
  const events950 = readEventLines(950, "replay-complete");
  assert.ok(events950.length >= 25, `expected rich real-writer event stream, got ${events950.length}`);
  for (const ev of events950) {
    assert.deepEqual(validateEvent(ev), [], `invalid event in PROJ-950: ${JSON.stringify(ev)}`);
    assert.equal(ev.run_id, "run-replay-950", `missing/wrong run_id on ${ev.type}: ${JSON.stringify(ev)}`);
  }

  // Verify worker.usage details directly from emitted events
  const usage950 = events950.filter((e) => e.type === "worker.usage");
  assert.equal(usage950.length, 3);
  const uUs1 = usage950.find((e) => e.data.worker_id === "PROJ-950-PRD-1-US-1");
  const uUs2Be = usage950.find((e) => e.data.worker_id === "PROJ-950-PRD-1-US-2.backend");
  const uUs2Fe = usage950.find((e) => e.data.worker_id === "PROJ-950-PRD-1-US-2.frontend");
  assert.equal(uUs1.data.matched_by, "session-id");
  assert.equal(uUs1.data.attempt_id, us1Attempt);
  assert.equal(uUs1.data.session_id, "claude-sess-us1");
  assert.equal(uUs1.data.totals.turns, 2, "split assistant lines with same message.id must count as 1 turn");
  assert.equal(uUs1.data.totals.cost_usd, 0.034);
  assert.equal(uUs1.data.turn1_context_tokens, 8010);
  assert.equal(uUs1.data.post_brief_context_tokens, 11515);

  assert.equal(uUs2Fe.data.matched_by, "worker-file");
  assert.equal(uUs2Fe.data.attempt_id, us2FeAttempt);
  assert.equal(uUs2Fe.data.session_id, "claude-us2-fe");
  assert.equal(uUs2Fe.data.totals.cost_usd, null, "Claude transcript without costUSD must keep cost_usd=null");
  assert.equal(uUs2Fe.data.post_brief_context_tokens, 11020, "failed first Read must be ignored in favor of second verified Read");

  assert.equal(uUs2Be.data.matched_by, "attempt-id");
  assert.equal(uUs2Be.data.attempt_id, "att-us2-be-1");
  assert.equal(uUs2Be.data.session_id, "codex-sess-us2");
  assert.equal(uUs2Be.data.totals.turns, 2, "duplicate Codex token_count refresh must not double-count turns");
  assert.equal(uUs2Be.data.totals.cost_usd, null);
  assert.equal(uUs2Be.data.turn1_context_tokens, 11000);
  assert.equal(uUs2Be.data.post_brief_context_tokens, 17000);

  // Timeline checks for PROJ-950 at two timestamps (shortly after delivery and 1 year later) + Markdown
  const nowShortlyAfter = new Date(Date.now() + 10 * 60 * 1000).toISOString();
  const nowOneYearLater = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString();
  const tl950T1 = JSON.parse(factory(["timeline", "950", "replay-complete", "--json", "--now", nowShortlyAfter]).stdout);
  const tl950T2 = JSON.parse(factory(["timeline", "950", "replay-complete", "--json", "--now", nowOneYearLater]).stdout);
  const tl950Md = factory(["timeline", "950", "replay-complete", "--format", "md", "--now", nowShortlyAfter]).stdout;

  assert.equal(tl950T1.status, "P8:done");
  assert.equal(tl950T1.wall, tl950T2.wall, "delivered P8:done wall must not grow with --now");
  assert.equal(tl950T1.idle, tl950T2.idle, "delivered P8:done idle must not grow with --now");
  assert.equal(tl950T1.running, tl950T2.running);
  assert.equal(tl950T1.blocked, tl950T2.blocked);
  assert.ok(tl950T1.phases.every((p) => p.open === false), "delivered P8:done must have no open phase");

  const byProv = tl950T1.telemetry.worker_totals.by_provider;
  assert.deepEqual(
    {
      claude: { workers: byProv.claude.workers, matched: byProv.claude.matched, partial: byProv.claude.partial, missing: byProv.claude.missing },
      codex: { workers: byProv.codex.workers, matched: byProv.codex.matched, partial: byProv.codex.partial, missing: byProv.codex.missing, cost_usd: byProv.codex.cost_usd },
      gemini: { workers: byProv.gemini.workers, matched: byProv.gemini.matched, partial: byProv.gemini.partial, missing: byProv.gemini.missing, tokens: byProv.gemini.tokens, cost_usd: byProv.gemini.cost_usd },
    },
    {
      claude: { workers: 2, matched: 1, partial: 1, missing: 0 },
      codex: { workers: 1, matched: 0, partial: 1, missing: 0, cost_usd: null },
      gemini: { workers: 1, matched: 0, partial: 0, missing: 1, tokens: null, cost_usd: null },
    },
  );

  const scope = tl950T1.telemetry.usage_scope;
  assert.equal(scope.reconciliation, "separate_scopes_not_summed");
  assert.equal(scope.lanes.total, 1);
  assert.equal(scope.lanes.tokens, 45000);
  assert.equal(scope.lanes.cost_usd, 0.42);
  assert.equal(scope.workers.total, 4);
  assert.equal(scope.workers.tokens_reporting, 3);
  assert.equal(scope.workers.cost_reporting, 1);

  assert.equal(tl950T1.telemetry.worker_totals.duplicated_preamble.workers_with_agent_file, 3);
  assert.ok(tl950T1.telemetry.worker_totals.duplicated_preamble.total_tokens > 0);
  assert.ok(tl950Md.includes("- Duplicated Claude preamble:"), "Markdown must print duplicated Claude preamble line");
  assert.ok(tl950Md.includes("- Scope reconciliation:"), "Markdown must print scope reconciliation line");

  const workerById = (tl, id) => tl.telemetry.workers.find((w) => w.worker_id === id);
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-1").story_verdict, "pass");
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-1").first_pass, true);
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-2.backend").story_verdict, "fail");
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-2.backend").first_pass, false);
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-2.frontend").story_verdict, "fail");
  assert.equal(workerById(tl950T1, "PROJ-950-PRD-1-US-2.frontend").first_pass, false);

  const rounds950 = tl950T1.telemetry.gate.rounds;
  assert.equal(rounds950.length, 3);
  for (const r of rounds950) {
    assert.ok(typeof r.round_id === "string" && r.round_id.startsWith("rnd_"), `round_id missing on round ${r.round}`);
    assert.equal(Object.hasOwn(r.stages, "build_s"), false, "nested stage build_s must not live in sequential stages");
    assert.equal(Object.hasOwn(r.stages, "coderabbit_s"), false, "nested stage coderabbit_s must not live in sequential stages");
    assert.equal(Object.hasOwn(r.stages, "dev_server_ready_s"), false, "nested stage dev_server_ready_s must not live in sequential stages");
    assert.ok(Object.hasOwn(r.nested_stages, "build_s"));
    assert.ok(Object.hasOwn(r.nested_stages, "coderabbit_s"));
    assert.ok(Object.hasOwn(r.nested_stages, "dev_server_ready_s"));
  }
  // Full wave gate (round 3) measured build + coderabbit nested inside build_review_s
  assert.equal(typeof rounds950[2].stages.build_review_s, "number");
  assert.equal(typeof rounds950[2].nested_stages.build_s, "number");
  assert.equal(typeof rounds950[2].nested_stages.coderabbit_s, "number");

  const loops950 = tl950T1.telemetry.loops;
  assert.deepEqual(loops950.map((l) => l.kind), ["outer_ralph", "wave_gate"]);
  const outerLoop950 = loops950.find((l) => l.kind === "outer_ralph");
  const gateLoop950 = loops950.find((l) => l.kind === "wave_gate");
  assert.equal(outerLoop950.outcome, "resolved");
  assert.equal(outerLoop950.start_reason, "ac_verification_started");
  assert.equal(outerLoop950.end_reason, "all_checks_passed");
  assert.deepEqual(outerLoop950.round_ids, [rounds950[0].round_id, rounds950[1].round_id]);
  assert.equal(gateLoop950.outcome, "first_pass");
  assert.equal(gateLoop950.start_reason, "full_wave_gate_started");
  assert.equal(gateLoop950.end_reason, "passed_first_round");
  assert.deepEqual(gateLoop950.round_ids, [rounds950[2].round_id]);

  // Quality streams & attribution verified from real writers
  assert.deepEqual(tl950T1.telemetry.gate.quality.map((q) => q.stream), ["build", "lint"]);
  assert.equal(tl950T1.telemetry.attribution.findings.length, 1);
  assert.equal(tl950T1.telemetry.attribution.findings[0].story_id, "PROJ-950-PRD-1-US-2");
  assert.equal(tl950T1.telemetry.attribution.findings[0].author_model, "gpt-5.1-codex");
  assert.equal(tl950T1.telemetry.attribution.recoveries.length, 1);
  assert.equal(tl950T1.telemetry.attribution.recoveries[0].root_cause, "implementation");

  // =================================================================================================================
  // SCENARIO 2: Interrupted, blocked & partial-data PROJ (PROJ-951-replay-interrupted)
  // =================================================================================================================
  const env951 = { FACTORY_RUN_ID: "run-replay-951" };
  const p951 = "specs/PROJ-951-replay-interrupted";
  fs.mkdirSync(path.join(repo, p951, "3-4_plan"), { recursive: true });
  fs.mkdirSync(path.join(repo, p951, "5_progress"), { recursive: true });

  writeFile(`${p951}/3-4_plan/PROJ-951-architecture.md`, archDoc(951, "replay-interrupted", ["PRD-1", "PRD-2"]));
  writeFile(
    `${p951}/3-4_plan/PROJ-951-wave-1-plan.md`,
    [
      "# Wave 1",
      "",
      "**PRDs involved:** PROJ-951-PRD-1",
      "",
      "## User Stories in this Wave",
      "",
      "| US ID | Scope | Agent Type | Complexity | Can start when |",
      "|---|---|---|---|---|",
      "| PROJ-951-PRD-1-US-1 | backend | backend-implementer | sonnet | immediately |",
      "| PROJ-951-PRD-1-US-2 | backend | backend-implementer | sonnet | immediately |",
      "",
      "## PROJ-951-PRD-1-US-1: Integrate vendor webhook",
      "**Scope:** backend → backend-implementer",
      "",
      "- [ ] PROJ-951-PRD-1-US-1-AC-1: Verifies live sandbox handshake",
      "",
      "## PROJ-951-PRD-1-US-2: Audit webhook delivery",
      "**Scope:** backend → backend-implementer",
      "",
      "- [ ] PROJ-951-PRD-1-US-2-AC-1: Logs webhook delivery outcome",
      "",
    ].join("\n"),
  );
  writeFile(
    `${p951}/3-4_plan/PROJ-951-wave-2-plan.md`,
    [
      "# Wave 2",
      "",
      "**PRDs involved:** PROJ-951-PRD-2",
      "",
      "## User Stories in this Wave",
      "",
      "| US ID | Scope | Agent Type | Complexity | Can start when |",
      "|---|---|---|---|---|",
      "| PROJ-951-PRD-2-US-1 | backend | backend-implementer | sonnet | immediately |",
      "| PROJ-951-PRD-2-US-2 | backend | backend-implementer | sonnet | immediately |",
      "",
      "## PROJ-951-PRD-2-US-1: Sync external billing feed",
      "**Scope:** backend → backend-implementer",
      "",
      "- [ ] PROJ-951-PRD-2-US-1-AC-1: Connects to vendor staging feed",
      "",
      "## PROJ-951-PRD-2-US-2: Reconcile billing entries",
      "**Scope:** backend → backend-implementer",
      "",
      "- [ ] PROJ-951-PRD-2-US-2-AC-1: Reconciles feed entries",
      "",
    ].join("\n"),
  );
  writeFile(
    `${p951}/3-4_plan/wave-gate-config.json`,
    JSON.stringify(
      {
        coderabbit: { enabled: false },
        build_cmd: "true",
        timeouts: { ac_seconds: 10, build_seconds: 10, browser_seconds: 10 },
        waves: {
          "1": {
            advisory_severities: [],
            ac_commands: [
              {
                id: "PROJ-951-PRD-1-US-1-AC-1",
                task: "T-951-W1-1",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/p951-w1-us1.test.ts"],
                auth_consuming: false,
                external_dependency: {
                  reason: "vendor sandbox credentials pending",
                  decided_by: "tech lead",
                  decided_at: "2026-12-09T07:30:00Z",
                  check_command: "exit 76",
                },
              },
              {
                id: "PROJ-951-PRD-1-US-2-AC-1",
                task: "T-951-W1-2",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/p951-w1-us2.test.ts"],
                auth_consuming: false,
              },
            ],
            regression_commands: [
              {
                label: "broad",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/regression.test.ts"],
                auth_consuming: false,
                require_non_empty_selection: true,
              },
            ],
          },
          "2": {
            advisory_severities: [],
            ac_commands: [
              {
                id: "PROJ-951-PRD-2-US-1-AC-1",
                task: "T-951-W2-1",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/p951-w2-us1.test.ts"],
                auth_consuming: false,
                external_dependency: {
                  reason: "vendor staging feed unavailable",
                  decided_by: "tech lead",
                  decided_at: "2026-12-09T07:35:00Z",
                  check_command: "exit 76",
                },
              },
            ],
            regression_commands: [
              {
                label: "broad",
                command: "printf 'Running 1 test\\n1 passed\\n'",
                test_files: ["tests/regression.test.ts"],
                auth_consuming: false,
                require_non_empty_selection: true,
              },
            ],
          },
        },
      },
      null,
      2,
    ) + "\n",
  );
  writeFile(`${p951}/5_progress/PROJ-951-progress.md`, "# Progress — PROJ-951\n");
  writeFile("tests/p951-w1-us1.test.ts", "// retained external dependency test\n");
  writeFile("tests/p951-w1-us2.test.ts", "// wave 1 US-2 test\n");
  writeFile("tests/p951-w2-us1.test.ts", "// retained wave 2 external dependency test\n");

  factory(["state", "init", "951", "replay-interrupted"], { env: env951 });
  for (const [phase, status] of [
    ["CP1", "running"],
    ["CP1", "approved"],
    ["P0", "running"],
    ["P0", "done"],
    ["P5", "running"],
  ]) {
    factory(["state", "transition", "951", "replay-interrupted", phase, status], { env: env951 });
  }
  factory(
    [
      "state",
      "set",
      "951",
      "replay-interrupted",
      ".waves",
      JSON.stringify({
        current: 1,
        total: 2,
        stories: {
          "PROJ-951-PRD-1-US-1": "blocked",
          "PROJ-951-PRD-1-US-2": "pending",
          "PROJ-951-PRD-2-US-1": "blocked",
          "PROJ-951-PRD-2-US-2": "pending",
        },
      }),
    ],
    { env: env951 },
  );

  // Compile both waves so worker rows exist for all 4 stories (US-2 stories remain unstarted/untested)
  factory(["render", "context", "compile", "951", "replay-interrupted"], { env: env951 });
  git(["add", "-A"]);
  git(["commit", "-qm", "chore(PROJ-951): prepare waves 1 and 2"]);
  git(["tag", "-f", "wave-1-start-PROJ-951"]);
  git(["tag", "-f", "wave-2-start-PROJ-951"]);

  // Worker lifecycle: W1 US-1 escalated; W2 US-1 started (no escalated outcome — verdict comes purely from gate.round blocked_external)
  const w1Us1Start = JSON.parse(
    factory(
      [
        "log", "worker", "951", "replay-interrupted", "start",
        "--wave", "1", "--id", "PROJ-951-PRD-1-US-1", "--role", "backend-implementer",
        "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
        "--mode", "parallel", "--echo",
      ],
      { env: env951 },
    ).stdout.trim(),
  );
  factory(
    [
      "log", "worker", "951", "replay-interrupted", "end",
      "--wave", "1", "--id", "PROJ-951-PRD-1-US-1", "--role", "backend-implementer",
      "--provider", "claude", "--model", "claude-sonnet-4-6", "--tier", "standard",
      "--mode", "parallel", "--attempt", w1Us1Start.data.attempt_id, "--outcome", "escalated",
    ],
    { env: env951 },
  );
  factory(
    [
      "log", "worker", "951", "replay-interrupted", "start",
      "--wave", "2", "--id", "PROJ-951-PRD-2-US-1", "--role", "backend-implementer",
      "--provider", "codex", "--model", "gpt-5.1-codex", "--tier", "standard",
      "--mode", "parallel",
    ],
    { env: env951 },
  );

  // 1. Early Pre-check failure: add an open high finding, run full wave 1 gate -> exits 1 in Pre-checks BEFORE ACs
  factory(["findings", "add", "951", "replay-interrupted", "--wave", "1"], {
    env: env951,
    input: JSON.stringify({
      source: "review",
      severity: "high",
      summary: "Open blocker prevents wave certification",
      file: "src/us2-fixed.ts",
      line: 1,
    }) + "\n",
  });
  const findings951 = readJson(`${p951}/5_progress/findings.json`);
  const blockerId951 = findings951.findings[0].id;

  factory(["gate", "wave", "1", "951", "replay-interrupted"], { env: env951, expectStatus: 1 });
  const ralph951W1AfterPrecheck = readJson(`${p951}/5_progress/ralph-wave-1.json`);
  assert.equal(ralph951W1AfterPrecheck.rounds.length, 1, "Pre-check failure must still record round 1 in ralph-wave-1.json");
  assert.equal(ralph951W1AfterPrecheck.rounds[0].outcome, "failed");
  assert.deepEqual(ralph951W1AfterPrecheck.rounds[0].acs.passed, []);
  assert.deepEqual(ralph951W1AfterPrecheck.rounds[0].acs.failed, []);
  assert.deepEqual(ralph951W1AfterPrecheck.rounds[0].acs.untested, [
    "PROJ-951-PRD-1-US-1-AC-1",
    "PROJ-951-PRD-1-US-2-AC-1",
  ]);

  const precheckEvent = readEventLines(951, "replay-interrupted").find((e) => e.type === "gate.round" && e.wave === 1);
  assert.ok(precheckEvent, "Pre-check failure must emit gate.round");
  assert.equal(precheckEvent.data.outcome, "failed");
  assert.deepEqual(precheckEvent.data.acs.untested, [
    "PROJ-951-PRD-1-US-1-AC-1",
    "PROJ-951-PRD-1-US-2-AC-1",
  ]);

  // 2. Mark finding fixed, then run --ac-only on wave 1 (exits 76 blocked_external), commit wave 1 evidence, and run wave 2 (exits 76 blocked_external)
  factory(["findings", "set-status", "951", "replay-interrupted", blockerId951, "fixed"], { env: env951 });
  factory(["gate", "wave", "--ac-only", "1", "951", "replay-interrupted"], { env: env951, expectStatus: 76 });
  git(["add", "-A"]);
  git(["commit", "-qm", "chore(PROJ-951): commit wave 1 evidence before wave 2"]);
  factory(["gate", "wave", "--ac-only", "2", "951", "replay-interrupted"], { env: env951, expectStatus: 76 });

  // 3. Park P5 as blocked and set .lifecycle to "dropped"
  factory(["state", "transition", "951", "replay-interrupted", "P5", "blocked", "--reason", "external vendor sandbox unavailable"], { env: env951 });
  factory(["state", "set", "951", "replay-interrupted", ".lifecycle", '"dropped"'], { env: env951 });

  // Validate every event in PROJ-951 events.jsonl
  const events951 = readEventLines(951, "replay-interrupted");
  assert.ok(events951.length >= 12);
  for (const ev of events951) {
    assert.deepEqual(validateEvent(ev), [], `invalid event in PROJ-951: ${JSON.stringify(ev)}`);
    assert.equal(ev.run_id, "run-replay-951", `missing/wrong run_id on ${ev.type}: ${JSON.stringify(ev)}`);
  }

  // Verify loop.closed events for blocked_external
  const blockedLoops951 = events951.filter((e) => e.type === "loop.closed");
  assert.ok(blockedLoops951.length >= 2, "expected outer_ralph loop closures on wave 1 and wave 2");
  for (const l of blockedLoops951) {
    assert.equal(l.data.outcome, "blocked_external");
    assert.equal(l.data.end_reason, "blocked_external_prerequisite");
    assert.ok(Array.isArray(l.data.round_ids) && l.data.round_ids.length > 0);
  }

  // Timeline checks for PROJ-951 at two timestamps (dropped lifecycle closes open phase at last history timestamp!)
  const tl951T1 = JSON.parse(factory(["timeline", "951", "replay-interrupted", "--json", "--now", nowShortlyAfter]).stdout);
  const tl951T2 = JSON.parse(factory(["timeline", "951", "replay-interrupted", "--json", "--now", nowOneYearLater]).stdout);
  assert.equal(tl951T1.status, "P5:blocked");
  assert.equal(tl951T1.wall, tl951T2.wall, "dropped PROJ wall must not grow with --now");
  assert.equal(tl951T1.idle, tl951T2.idle, "dropped PROJ idle must not grow with --now");
  assert.equal(tl951T1.blocked, tl951T2.blocked, "dropped PROJ blocked time must not grow with --now");
  assert.equal(tl951T1.counter_metrics.stops[0].parked_ms, tl951T2.counter_metrics.stops[0].parked_ms);
  assert.ok(tl951T1.phases.every((p) => p.open === false), "dropped PROJ must have no open phase");

  // Story verdicts: wave 1 (escalated -> blocked, unrun pre-check AC -> untested) and wave 2 (gate blocked_external -> blocked, unconfigured AC -> untested)
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-1-US-1").story_verdict, "blocked");
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-1-US-1").first_pass, false);
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-1-US-2").story_verdict, "untested");
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-1-US-2").first_pass, null);
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-2-US-1").story_verdict, "blocked");
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-2-US-1").first_pass, false);
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-2-US-2").story_verdict, "untested");
  assert.equal(workerById(tl951T1, "PROJ-951-PRD-2-US-2").first_pass, null);

  // =================================================================================================================
  // 4. `factory timeline --all` across both temp PROJs (Markdown + --format json, deterministic across --now)
  // =================================================================================================================
  const allMd = factory(["timeline", "--all", "--now", nowShortlyAfter]).stdout;
  assert.match(allMd, /PROJ-950 replay-complete/);
  assert.match(allMd, /PROJ-951 replay-interrupted/);

  const allJsonT1 = factory(["timeline", "--all", "--format", "json", "--now", nowShortlyAfter]).stdout;
  const allJsonT2 = factory(["timeline", "--all", "--format", "json", "--now", nowOneYearLater]).stdout;
  assert.equal(allJsonT1, allJsonT2, "timeline --all --format json must be byte-identical across --now for closed PROJs");
  const parsedAll = JSON.parse(allJsonT1);
  assert.deepEqual(parsedAll.projects.map((p) => p.proj), ["PROJ-950", "PROJ-951"]);
  assert.equal(parsedAll.projects[0].status, "P8:done");
  assert.equal(parsedAll.projects[0].telemetry, true);
  assert.equal(parsedAll.projects[0].loops_closed, 2);
  assert.equal(parsedAll.projects[0].worker_tokens.workers_reporting, 3);
  assert.equal(parsedAll.projects[0].worker_cost_usd.workers_reporting, 1);
  assert.equal(parsedAll.projects[0].worker_cost_usd.codex_unavailable, 1);
  assert.equal(parsedAll.projects[1].status, "P5:blocked");
  assert.equal(parsedAll.projects[1].telemetry, true);
  assert.ok(parsedAll.projects[1].loops_closed >= 2);

  console.log(
    "telemetry-replay: ok (PROJ-950 complete real-writer replay: context, workers, wave-gate rounds, loops, findings, quality, lane, collect-usage claude+codex; " +
    "PROJ-951 interrupted/precheck-fail/blocked_external/dropped replay; timeline --all)",
  );
} finally {
  fs.rmSync(temp, { recursive: true, force: true });
}
