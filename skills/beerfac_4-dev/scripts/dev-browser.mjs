// Check per-test observations from a reviewed repository browser reporter.
export function browserEvidence(ac, test) {
  const { mode, proof, observations } = test;
  if (mode !== ac.type || !['journey', 'authorization', 'persistence'].includes(proof) ||
      proof !== (ac.proof ?? 'journey') || (mode === 'browser-mocked' && proof !== 'journey'))
    throw Error('Browser proof or mode mismatch for ' + test.name);
  const required = {
    journey: ['action', 'outcome'],
    persistence: ['write', 'readBack'],
    authorization: ['identity', 'request', 'decision'],
  };
  for (const key of required[proof]) {
    if (typeof observations?.[key] !== 'string' || !observations[key].trim())
      throw Error('Missing browser observation ' + key + ' for ' + test.name);
  }
}
