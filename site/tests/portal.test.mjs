import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { convert, pages, editions, studies } from '../scripts/content.mjs';

test('every manuscript and technical appendix resolves links inside the project base', () => {
  for (const [source, slug] of Object.entries(pages)) {
    const body = convert(source, readFileSync(new URL('../../' + source, import.meta.url), 'utf8'));
    assert.match(body, /^---\ntitle: .+\n---/);
    for (const [, href] of body.matchAll(/\]\(([^)]+)\)/g)) {
      if (!href.startsWith('https://')) assert.ok(href.startsWith('/pulse/'), slug + ': ' + href);
    }
  }
  assert.throws(() => convert('docs/test.md', '# Test\n[bad](missing.md)'), /missing.md/);
});

test('frozen study links use pinned revisions, not the live manuscript', () => {
  assert.deepEqual(editions.map(e => e.id), ['e01', 'e00']);
  for (const edition of editions) {
    const body = convert(edition.source, '# Report\n[lab](lab.md)', edition);
    assert.match(body, new RegExp('/blob/' + edition.commit + '/docs/lab.md'));
    assert.match(body, /pagefind: false/);
  }
});

test('the study register comes from the manuscript and claims no validated study', () => {
  const register = studies(readFileSync(new URL('../../docs/index.md', import.meta.url), 'utf8'));
  assert.deepEqual(register.map((s) => s.id), ['E00', 'E01', 'E02', 'E03', 'E04', 'E05', 'E06']);
  assert.deepEqual(register.map((s) => s.status), ['Exploratory', 'Exploratory', 'Exploratory', 'Exploratory', ...Array(3).fill('Planned')]);
});
