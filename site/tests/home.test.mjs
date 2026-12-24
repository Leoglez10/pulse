import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const home = await readFile(new URL('../src/components/Home.astro', import.meta.url), 'utf8');

test('homepage exposes the research and lab entry points with normalized base URLs', () => {
  assert.ok(home.includes("BASE_URL.replace(/\\/+$/, '')"));
  for (const route of ['lab/', 'research/', 'architecture/', 'manuscript/', 'editions/', 'roadmap/']) {
    assert.ok(home.includes(`\${base}${route}`), `expected a base-aware link to ${route}`);
  }
});

test('homepage has one descriptive heading and accessible, explicitly schematic figures', () => {
  assert.equal((home.match(/<h1\b/g) ?? []).length, 1);
  assert.match(home, /<div class="pulse-home" id="_top">/);
  assert.match(home, /<title id="signal-title">/);
  assert.match(home, /SCHEMATIC · NOT A MEASUREMENT/);
  assert.match(home, /<title id="architecture-diagram-title">/);
  assert.match(home, /not a released framework/i);
});
