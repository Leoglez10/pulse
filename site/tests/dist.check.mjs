// Runs after a build: every internal link, asset and fragment in dist/ must exist.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, globSync, readFileSync } from 'node:fs';
import { base, data, editions, pages, redirects } from '../scripts/content.mjs';

const dist = new URL('../dist/', import.meta.url);
const files = globSync('**/*.html', { cwd: dist });
const html = Object.fromEntries(files.map((file) => [file, readFileSync(new URL(file, dist), 'utf8')]));

test('the build contains every page, edition and dataset', () => {
  const routes = ['', 'lab/', 'editions/', ...Object.values(pages).map((slug) => slug + '/'), ...editions.map(({ id }) => `editions/${id}/`)];
  for (const route of routes) assert.ok(html[route + 'index.html'], route);
  for (const [source, target] of Object.entries(data)) {
    assert.deepEqual(readFileSync(new URL(target, dist)), readFileSync(new URL('../../' + source, import.meta.url)), target);
  }
});

test('internal links and fragments resolve', () => {
  const broken = [];
  for (const [file, body] of Object.entries(html)) {
    for (const [, href] of body.matchAll(/\s(?:href|src)="([^"]+)"/g)) {
      if (/^(https?:|data:|mailto:)/.test(href)) continue;
      const url = new URL(href, `https://local${base}${file.replace(/index\.html$/, '')}`);
      const path = decodeURIComponent(url.pathname);
      const target = path.slice(base.length) + (path.endsWith('/') ? 'index.html' : '');
      const id = decodeURIComponent(url.hash.slice(1));
      if (!path.startsWith(base) || !existsSync(new URL(target, dist))) broken.push(`${file}: ${href}`);
      else if (id && !html[target]?.includes(`id="${id}"`)) broken.push(`${file}: ${href} (fragment)`);
    }
  }
  assert.deepEqual(broken, []);
});

test('each page has one main landmark and one h1', () => {
  for (const [file, body] of Object.entries(html)) {
    if (redirects[file]) continue;
    assert.equal((body.match(/<main\b/g) ?? []).length, 1, file);
    assert.equal((body.match(/<h1\b/g) ?? []).length, 1, file);
  }
});

test('addresses of the earlier site still work', () => {
  for (const file of ['research.html', 'lab.html', 'benchmarks.html', 'adr/0001-worker-boundary.html']) {
    assert.match(html[file] ?? '', /http-equiv="refresh"/, file);
  }
  assert.ok(existsSync(new URL('phase-0.csv', dist)));
});

test('pagination moves between pages, never to a section of the same page', () => {
  const next = html['manuscript/index.html'].match(/<a href="([^"]+)" rel="next"/)[1];
  assert.equal(next, base + 'research/');
  for (const [file, body] of Object.entries(html)) {
    for (const [, href] of body.matchAll(/<a href="([^"]+)" rel="(?:next|prev)"/g)) assert.ok(!href.includes('#'), file + ': ' + href);
  }
});
