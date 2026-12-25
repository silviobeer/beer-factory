// Iterative DFS keeps deep dependency chains off the JavaScript call stack.
function finishingOrder(outgoing) {
  const seen = new Set();
  const order = [];
  for (const root of outgoing.keys()) {
    if (seen.has(root)) continue;
    seen.add(root);
    const stack = [{ id: root, next: 0 }];
    while (stack.length) {
      const frame = stack.at(-1);
      const children = outgoing.get(frame.id);
      if (frame.next === children.length) {
        order.push(stack.pop().id);
        continue;
      }
      const child = children[frame.next++];
      if (!seen.has(child)) {
        seen.add(child);
        stack.push({ id: child, next: 0 });
      }
    }
  }
  return order;
}

// Count cyclic components once each. Depth counts hops between components.
export function graphStats({ nodes, edges }) {
  const outgoing = new Map(nodes.map(({ id }) => [id, []]));
  const incoming = new Map(nodes.map(({ id }) => [id, []]));
  for (const { from, to } of edges) {
    outgoing.get(from).push(to);
    incoming.get(to).push(from);
  }

  // Kosaraju's second pass visits components in topological order.
  // Every external predecessor therefore already has its final depth.
  const components = new Map();
  let cycles = 0;
  let depth = 0;
  for (const root of finishingOrder(outgoing).reverse()) {
    if (components.has(root)) continue;
    const group = { depth: 0 };
    components.set(root, group);
    const stack = [root];
    let size = 0;
    while (stack.length) {
      const id = stack.pop();
      size++;
      for (const parent of incoming.get(id)) {
        const predecessor = components.get(parent);
        if (!predecessor) {
          components.set(parent, group);
          stack.push(parent);
        } else if (predecessor !== group) {
          group.depth = Math.max(group.depth, predecessor.depth + 1);
        }
      }
    }
    if (size > 1 || outgoing.get(root).includes(root)) cycles++;
    depth = Math.max(depth, group.depth);
  }
  return { cycles, depth };
}
