import { existsSync } from 'node:fs';
import { posix } from 'node:path';
import { repository } from '../src/lib/repository.mjs';

export const base = '/pulse/';
export const github = 'https://github.com/Leoglez10/pulse';

/** Repository Markdown and the route it is published at. */
export const pages = {
  'docs/vision.md': 'vision',
  'benchmarks/README.md': 'reproduce',
  'docs/architecture.md': 'architecture',
  'docs/adr/0001-worker-boundary.md': 'decisions/0001-worker-boundary',
  'SECURITY.md': 'security',
  'docs/blood-feasibility.md': 'blood-feasibility',
  'docs/index.md': 'manuscript',
  'docs/research.md': 'research',
  'docs/lab.md': 'lab-notebook',
  'docs/benchmarks.md': 'benchmark-protocol',
  'docs/competitors.md': 'competitors',
  'ROADMAP.md': 'roadmap',
  'docs/publication.md': 'publication',
};

/** Raw study data and the path it is served from. */
export const data = {
  'docs/phase-0.csv': 'data/phase-0.csv',
  'docs/data/e01-2026-12-24.json': 'data/e01-2026-12-24.json',
  'docs/data/e02-2026-12-24.json': 'data/e02-2026-12-24.json',
  'docs/data/e02-2026-12-24-rerun.json': 'data/e02-2026-12-24-rerun.json',
  'docs/data/e03-2026-12-24-run-1.json': 'data/e03-2026-12-24-run-1.json',
  'docs/data/e03-2026-12-24-run-2.json': 'data/e03-2026-12-24-run-2.json',
  'docs/data/e03-2026-12-24-run-3.json': 'data/e03-2026-12-24-run-3.json',
  'docs/data/e03-2026-12-24-missed-update.json': 'data/e03-2026-12-24-missed-update.json',
};

/** Addresses of the earlier Jekyll site that still need to reach a page. */
export const redirects = Object.fromEntries(Object.entries(pages)
  .filter(([source]) => source.startsWith('docs/') && source !== 'docs/index.md')
  .map(([source, slug]) => [source.slice('docs/'.length).replace(/\.md$/, '.html'), `${base}${slug}/`]));

/** Frozen reports. Each archive/<id>.md is a byte copy of `source` at `commit`. */
export const editions = [
  { id: 'e01', name: 'E01 · compiler pilot', commit: '7147266c92cb6f0fd038b6f33de91ea235d58f31', source: 'docs/index.md', current: 'manuscript' },
  { id: 'e00', name: 'E00 · feasibility report', commit: '4470f69889b8f1860f4fbf7bef178459178a01f4', source: 'docs/research.md', current: 'research' },
];

function link(source, href, edition) {
  if (/^(https:|#)/.test(href)) return href;
  const [path, hash] = href.split('#');
  const target = posix.join(posix.dirname(source), path);
  const suffix = hash ? '#' + hash : '';
  if (edition) return `${github}/blob/${edition.commit}/${target}${suffix}`;
  if (pages[target]) return `${base}${pages[target]}/${suffix}`;
  if (data[target]) return base + data[target];
  if (!target.startsWith('..') && existsSync(new URL(target, repository))) return `${github}/blob/main/${target}${suffix}`;
  throw new Error(`${source} links to a missing file: ${href}`);
}

/** Turn repository Markdown into a Starlight page: H1 becomes the title, links follow the site. */
export function convert(source, markdown, edition) {
  const text = markdown.replace(/^---\n[\s\S]*?\n---\n+/, '');
  const heading = text.match(/^# (.+)\n/);
  if (!heading) throw new Error(`${source} must start with a level-one heading`);
  const body = text.slice(heading[0].length).replace(/\]\(([^)\s]+)\)/g, (_, href) => `](${link(source, href, edition)})`);
  const frontmatter = [`title: ${JSON.stringify(edition ? `${edition.name}, frozen` : heading[1])}`];
  if (edition) {
    const content = `Frozen at revision <a href="${github}/blob/${edition.commit}/${edition.source}">${edition.commit.slice(0, 7)}</a>. <a href="${base}${edition.current}/">Read the current version</a>.`;
    frontmatter.push('pagefind: false', `banner:\n  content: ${JSON.stringify(content)}`);
  }
  return `---\n${frontmatter.join('\n')}\n---\n${body}`;
}

/** Read the study register from the manuscript so the site cannot drift from it. */
export function studies(manuscript) {
  // Update when a study produces reviewed evidence. No study is Validated yet.
  const status = { E00: 'Exploratory', E01: 'Exploratory', E02: 'Exploratory', E03: 'Exploratory' };
  return [...manuscript.matchAll(/^\| (E\d\d) · ([^|]+?) \| ([^|]+?) \|/gm)]
    .map(([, id, name, unit]) => ({ id, name, unit, status: status[id] ?? 'Planned' }));
}
