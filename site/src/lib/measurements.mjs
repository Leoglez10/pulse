import { readFileSync } from 'node:fs';
import { repository } from './repository.mjs';

const csvText = readFileSync(new URL('docs/phase-0.csv', repository), 'utf8').trim();
const e01Source = JSON.parse(readFileSync(new URL('docs/data/e01-2026-12-24.json', repository), 'utf8'));

export function summarize(values) {
  if (!values.length || values.some((value) => !Number.isFinite(value))) {
    throw new TypeError('A summary requires finite measurements.');
  }
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  const median = sorted.length % 2
    ? sorted[middle]
    : (sorted[middle - 1] + sorted[middle]) / 2;
  return {
    n: sorted.length,
    median,
    p95: sorted[Math.ceil(sorted.length * 0.95) - 1],
  };
}

const [header, ...rows] = csvText.split(/\r?\n/);
const columns = header.split(',');
const e00Rows = rows.map((line) => {
  const values = line.split(',').map(Number);
  return Object.fromEntries(columns.map((column, index) => [column, values[index]]));
});
const e00Metrics = [
  { key: 'unchanged_ms', label: 'Primed, unchanged build', unit: 'ms' },
  { key: 'edited_ms', label: 'Changed-literal build', unit: 'ms' },
  { key: 'edited_to_reply_ms', label: 'Write to verified reply', unit: 'ms' },
].map((metric) => {
  const values = e00Rows.map((row) => row[metric.key]);
  return { ...metric, values, ...summarize(values) };
});

const e01Sizes = [...new Set(e01Source.samples.map((sample) => sample.functions))].sort((a, b) => a - b);
const e01Labels = { fresh: 'Fresh build', unchanged: 'Unchanged build', leaf: 'Leaf edit', shared: 'Shared edit' };
const e01Cases = Object.keys(e01Labels);
const e01Metrics = e01Sizes.map((functions) => ({
  functions,
  lines: e01Source.samples.find((sample) => sample.functions === functions).lines,
  metrics: e01Cases.flatMap((caseName) => {
    const samples = e01Source.samples.filter((sample) => sample.functions === functions && sample.case === caseName);
    if (!samples.length) return [];
    const values = samples.map((sample) => sample.build_ns / 1e9);
    // One or five observations cannot support a p95.
    const { n, median } = summarize(values);
    return [{ key: caseName, label: e01Labels[caseName], unit: 's', values, n, median }];
  }),
}));

const e02Source = JSON.parse(readFileSync(new URL('docs/data/e02-2026-12-24.json', repository), 'utf8'));
const e02Subjects = { control: 'pipe only', worker: 'worker' };
// Exchanges within a session are not independent, so each session is summarized first.
const e02Metrics = [...new Set(e02Source.latency.map((cell) => cell.payload))].sort((a, b) => a - b).flatMap((payload) =>
  Object.entries(e02Subjects).map(([subject, name]) => {
    const sessions = e02Source.latency.filter((cell) => cell.payload === payload && cell.subject === subject)
      .map((cell) => summarize(cell.ns.map((ns) => ns / 1e3)));
    const values = sessions.map((session) => session.median);
    return {
      key: `${subject}-${payload}`,
      label: `${payload < 1024 ? `${payload} B` : `${payload / 1024} KiB`} · ${name}`,
      unit: 'µs',
      values,
      n: values.length,
      median: summarize(values).median,
      p95: summarize(sessions.map((session) => session.p95)).median,
    };
  }));
const { swaps, faults, crashes, sent, replied, rejected } = e02Source.replacement;
const ready = summarize(swaps.map((swap) => swap.ready_ns / 1e6));

export const measurements = {
  e00: {
    id: 'e00',
    title: 'E00 · edit and reply loop',
    source: 'docs/phase-0.csv',
    description: 'One package, 20 paired edit trials; report medians and the recorded p95.',
    unit: 'milliseconds',
    metrics: e00Metrics,
  },
  e01: {
    id: 'e01',
    title: 'E01 · build response by scenario',
    source: 'docs/data/e01-2026-12-24.json',
    description: 'Blood 0.0.22 on macOS arm64. Each case is shown only within its recorded source size.',
    sizes: e01Metrics,
    compiler: e01Source.compiler,
  },
  e02: {
    id: 'e02',
    title: 'E02 · request and reply over a pipe',
    source: 'docs/data/e02-2026-12-24.json',
    metrics: e02Metrics,
    compiler: e02Source.compiler,
    conformance: { passed: e02Source.conformance.filter((item) => item.passed).length, total: e02Source.conformance.length },
    replacement: {
      swaps: swaps.length,
      promoted: swaps.filter((swap) => swap.promoted).length,
      refused: faults.filter((fault) => !fault.promoted).length,
      faults: faults.length,
      crashes: crashes.length,
      sent, replied, rejected, ready,
      longestPause: Math.max(...swaps.map((swap) => swap.gap_ns / 1e6)),
    },
  },
};
