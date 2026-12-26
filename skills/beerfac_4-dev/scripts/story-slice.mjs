#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { slice } from "./document-parser.mjs";

const args = process.argv.slice(2);
if (args.length !== 2 || !args[0] || !args[1]) {
  console.error("usage: story-slice.mjs <wave-plan.md> <US-ID>");
  process.exit(2);
}
const [planPath, id] = args;
try {
  const text = readFileSync(planPath, "utf8");
  process.stdout.write(slice(text, id));
} catch (error) {
  if (error.count === undefined) throw error;
  console.error(`story-slice.mjs: ${id} has ${error.count} sections in ${planPath} (need exactly 1)`);
  process.exit(1);
}
