import assert from 'node:assert/strict';
import { graphStats } from '../skills/beerfac_debt-collector_code/scripts/debt-graph.mjs';

function stats(ids, links) {
  return graphStats({
    nodes: ids.map(id => ({ id })),
    edges: links.map(([from, to]) => ({ from, to })),
  });
}

assert.deepEqual(stats([], []), { cycles: 0, depth: 0 });
assert.deepEqual(stats(['isolated', 'loop'], [['loop', 'loop']]), { cycles: 1, depth: 0 });

// Overlapping cycles collapse into one group. Shortcuts and parallel
// edges must not change the longest path: start → abc → de → end.
assert.deepEqual(stats(['end', 'c', 'b', 'd', 'a', 'e', 'start'], [
  ['a', 'b'], ['b', 'a'], ['b', 'c'], ['c', 'b'], ['b', 'b'],
  ['d', 'e'], ['e', 'd'], ['start', 'a'], ['start', 'end'],
  ['c', 'd'], ['c', 'd'], ['e', 'end'],
]), { cycles: 2, depth: 3 });

const chain = Array.from({ length: 20_000 }, (_, i) => String(i));
assert.deepEqual(stats(chain, chain.slice(1).map((id, i) => [chain[i], id])),
  { cycles: 0, depth: chain.length - 1 });
