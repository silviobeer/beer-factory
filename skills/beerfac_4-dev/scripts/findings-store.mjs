// Shared reader for stage-local ledgers; never scans generated handoff packages.
import fs from "node:fs";
import path from "node:path";

export const STAGE_DIRS = {
  concept: "1_concept", requirements: "2_PRDs", architecture: "3-4_plan", plan: "3-4_plan",
  implementation: "5_progress", qa: "6_qa", docs: "7_documentation", delivery: "8_delivery",
};

export function stageDirectory(base, stage) {
  const directory = typeof stage === "string" && Object.hasOwn(STAGE_DIRS, stage) ? STAGE_DIRS[stage] : undefined;
  if (!directory) throw new Error(`unknown findings stage '${stage}'`);
  return path.join(base, directory);
}

export function readFindingLedgers(base) {
  const directories = [...new Set(Object.values(STAGE_DIRS))];
  const ids = new Set();
  return directories.flatMap(directory => {
    const parent = path.join(base, directory), file = path.join(parent, "findings.json");
    if (fs.lstatSync(parent, { throwIfNoEntry: false })?.isSymbolicLink() || fs.lstatSync(file, { throwIfNoEntry: false })?.isSymbolicLink()) throw new Error(`refusing findings symlink: ${file}`);
    if (!fs.existsSync(file)) return [];
    const ledger = JSON.parse(fs.readFileSync(file, "utf8"));
    if (!ledger || typeof ledger !== "object" || Array.isArray(ledger) || !Array.isArray(ledger.findings)) {
      throw new Error(`invalid findings ledger: ${file}`);
    }
    for (const finding of ledger.findings) {
      if (!finding || typeof finding !== "object" || Array.isArray(finding) || typeof finding.id !== "string" || !finding.id) {
        throw new Error(`invalid finding entry in ${file}`);
      }
      if (ids.has(finding.id)) throw new Error(`duplicate finding ID ${finding.id} across ledgers`);
      ids.add(finding.id);
    }
    return [{ file, ledger }];
  });
}

export const readFindings = base => readFindingLedgers(base).flatMap(({ ledger }) => ledger.findings);
