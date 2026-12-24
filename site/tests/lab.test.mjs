import test from 'node:test';
import assert from 'node:assert/strict';
import { measurements, summarize } from '../src/lib/measurements.mjs';

test('summaries use the recorded median and nearest-rank p95', () => {
  assert.deepEqual(summarize([5, 1, 4, 2, 3]), { n: 5, median: 3, p95: 5 });
  assert.deepEqual(summarize([4, 1, 3, 2]), { n: 4, median: 2.5, p95: 4 });
  assert.throws(() => summarize([]), TypeError);
});

test('E00 medians and p95s match the raw 20-trial CSV', () => {
  assert.equal(measurements.e00.metrics.length, 3);
  assert.deepEqual(measurements.e00.metrics.map(({ n, median, p95 }) => ({ n, median, p95 })), [
    { n: 20, median: 15.5, p95: 17.3 },
    { n: 20, median: 200.46499999999997, p95: 207.1 },
    { n: 20, median: 298.9, p95: 309.37 },
  ]);
});

test('E01 keeps source sizes and scenario sample counts separate', () => {
  const [small, large] = measurements.e01.sizes;
  assert.deepEqual([small.functions, small.lines], [24, 104]);
  assert.deepEqual([large.functions, large.lines], [249, 1004]);
  assert.deepEqual(small.metrics.map(({ key, n }) => [key, n]), [
    ['fresh', 1], ['unchanged', 5], ['leaf', 5], ['shared', 5],
  ]);
  assert.equal(small.metrics[0].median, 0.665339834);
  assert.equal(large.metrics.find(({ key }) => key === 'shared').median, 0.261921166);
  assert.equal(measurements.e01.compiler, 'blood 0.0.22 (#609f4152, store vintage #97d9c993)');
  assert.equal('p95' in small.metrics.find(({ key }) => key === 'leaf'), false);
  assert.equal('p95' in small.metrics.find(({ key }) => key === 'fresh'), false);
  assert.equal(measurements.e00.unit, 'milliseconds');
});
