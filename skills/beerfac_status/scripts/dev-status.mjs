#!/usr/bin/env node
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

const local = new URL("./dev-next.mjs", import.meta.url);
const { next } = await import(existsSync(local) ? local : new URL("../../beerfac_4-dev/scripts/dev-next.mjs", import.meta.url));

function status(project) {
  const { action, dir } = next(project);
  const file = join(dir, "state.json");
  const { lifecycle, phase, status, dev, depends_on } = JSON.parse(readFileSync(file, "utf8"));
  const wave = dev?.wave;
  return {
    project, file, lifecycle, phase, status, action, depends_on,
    leasePresent: existsSync(join(dir, ".dev-lease")),
    wave: Number.isInteger(wave) ? wave + 1 : null,
    repairs: dev?.attempts?.[wave] ?? 0,
    lastFailure: dev?.failure,
    deliveries: (dev?.deliveries ?? []).map(({id, mode, head, report, map, ci, ready, url}) =>
      ({id, mode, head, report, map, ci, ready, url})),
  };
}

if (process.argv.length !== 3) {
  console.log(JSON.stringify({error:"Usage: factory dev status PROJ-<X>-<theme>"}));
  process.exitCode = 64;
} else {
  try { console.log(JSON.stringify(status(process.argv[2]))); }
  catch (error) { console.log(JSON.stringify({error:error.message})); process.exitCode = 1; }
}
