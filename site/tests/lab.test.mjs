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

test('E03 reports the second run by session, without warmups', () => {
  const { metrics, kept, edits, faults } = measurements.e03;
  const total = metrics.find(({ key }) => key === 'total');
  assert.deepEqual([total.values.length, total.n, total.median.toFixed(1), total.p95.toFixed(1)], [5, 50, '384.2', '518.8']);
  assert.equal(metrics.find(({ key }) => key === 'launch').median.toFixed(1), '112.5');
  assert.equal(metrics.find(({ key }) => key === 'relaunch').median.toFixed(1), '3.2');
  assert.deepEqual([kept, edits, faults], [50, 50, { passed: 40, total: 40 }]);
});

test('E02 summarizes sessions before combining them and accounts for every request', () => {
  const { metrics, conformance, replacement } = measurements.e02;
  assert.deepEqual(metrics.map(({ key, n, median, p95 }) => [key, n, median.toFixed(2), p95.toFixed(2)]), [
    ['control-32', 5, '4.54', '10.33'], ['worker-32', 5, '5.58', '14.17'],
    ['control-1024', 5, '4.75', '14.25'], ['worker-1024', 5, '6.17', '16.92'],
    ['control-8192', 5, '6.83', '19.29'], ['worker-8192', 5, '11.96', '28.79'],
  ]);
  assert.deepEqual(conformance, { passed: 34, total: 34 });
  assert.deepEqual([replacement.promoted, replacement.refused, replacement.crashes], [30, 30, 10]);
  assert.equal(replacement.sent, replacement.replied + replacement.rejected);
  assert.equal(replacement.ready.median.toFixed(1), '72.1');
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
