// Validates sitemap.json against sitemap.schema.json (JSON Schema draft 2020-12). The factory repo has no
// dependencies, so this is a small interpreter for exactly the keywords the schema uses: $ref, type,
// const, enum, pattern, minLength, maxLength, minimum, required, properties, additionalProperties
// (false), minItems, uniqueItems, items, contains, oneOf, allOf and if/then/else. Annotations
// ($schema, $id, title, description) are ignored. A schema that uses another keyword fails loudly
// instead of being checked only in part.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
export const SCHEMA_FILE = path.join(here, "sitemap.schema.json");
export const loadSitemapSchema = () => JSON.parse(fs.readFileSync(SCHEMA_FILE, "utf8"));

const KNOWN = new Set(["$schema", "$id", "$defs", "$ref", "title", "description", "type", "const", "enum", "pattern", "minLength", "maxLength", "minimum", "required", "properties", "additionalProperties", "minItems", "uniqueItems", "items", "contains", "oneOf", "allOf", "if", "then", "else"]);
const kind = (v) => (v === null ? "null" : Array.isArray(v) ? "array" : typeof v);
const isType = (v, t) => (t === "integer" ? Number.isInteger(v) : t === "number" ? typeof v === "number" : kind(v) === t);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// -> [{ path: "/nodes/0/platform", message }]
export function schemaErrors(schema, data) {
  const resolve = (ref) => {
    if (!ref.startsWith("#/")) throw new Error(`unsupported $ref ${ref}`);
    return ref.slice(2).split("/").reduce((o, k) => o?.[k], schema);
  };
  const walk = (s, value, at, out) => {
    for (const key of Object.keys(s)) if (!KNOWN.has(key)) throw new Error(`sitemap schema keyword '${key}' is not supported by the checker`);
    const err = (message) => out.push({ path: at, message });
    if (s.$ref) walk(resolve(s.$ref), value, at, out);
    if (s.type !== undefined) {
      const types = [].concat(s.type);
      if (!types.some((t) => isType(value, t))) { err(`must be ${types.join(" or ")}`); return; }
    }
    if ("const" in s && !same(value, s.const)) err(`must be equal to constant ${JSON.stringify(s.const)}`);
    if (s.enum && !s.enum.some((e) => same(e, value))) err(`must be equal to one of the allowed values (${s.enum.join(", ")})`);
    if (typeof value === "string") {
      if (s.pattern && !new RegExp(s.pattern, "u").test(value)) err(`must match pattern "${s.pattern}"`);
      if (s.minLength !== undefined && [...value].length < s.minLength) err(`must NOT have fewer than ${s.minLength} characters`);
      if (s.maxLength !== undefined && [...value].length > s.maxLength) err(`must NOT have more than ${s.maxLength} characters`);
    }
    if (typeof value === "number" && s.minimum !== undefined && value < s.minimum) err(`must be >= ${s.minimum}`);
    if (kind(value) === "object") {
      for (const r of s.required ?? []) if (!(r in value)) err(`must have required property '${r}'`);
      for (const [k, sub] of Object.entries(s.properties ?? {})) if (k in value) walk(sub, value[k], `${at}/${k}`, out);
      if (s.additionalProperties === false) {
        const extra = Object.keys(value).filter((k) => !(k in (s.properties ?? {})));
        if (extra.length) err(`must NOT have additional properties (${extra.join(", ")})`);
      }
    }
    if (Array.isArray(value)) {
      if (s.minItems !== undefined && value.length < s.minItems) err(`must NOT have fewer than ${s.minItems} items`);
      if (s.uniqueItems && new Set(value.map((v) => JSON.stringify(v))).size !== value.length) err("must NOT have duplicate items");
      if (s.items) value.forEach((v, i) => walk(s.items, v, `${at}/${i}`, out));
      if (s.contains && !value.some((v) => { const probe = []; walk(s.contains, v, at, probe); return !probe.length; })) err("must contain at least 1 valid item");
    }
    if (s.oneOf) {
      const hits = s.oneOf.filter((sub) => { const probe = []; walk(sub, value, at, probe); return !probe.length; });
      if (hits.length !== 1) err("must match exactly one schema in oneOf");
    }
    for (const sub of s.allOf ?? []) walk(sub, value, at, out);
    if (s.if) {
      const probe = [];
      walk(s.if, value, at, probe);
      const branch = probe.length ? s.else : s.then;
      if (branch) walk(branch, value, at, out);
    }
  };
  const out = [];
  walk(schema, data, "", out);
  return out;
}
