import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { repository } from '../src/lib/repository.mjs';
import { convert, data, editions, pages, redirects } from './content.mjs';

const site = new URL('site/', repository);
const docs = new URL('src/content/docs/', site);
const read = (url) => readFileSync(url, 'utf8');
const write = (slug, body) => {
  const file = new URL(slug + '.md', docs);
  mkdirSync(new URL('./', file), { recursive: true });
  writeFileSync(file, body);
};

rmSync(docs, { recursive: true, force: true });
for (const [source, slug] of Object.entries(pages)) write(slug, convert(source, read(new URL(source, repository))));
for (const edition of editions) {
  write(`editions/${edition.id}`, convert(edition.source, read(new URL(`archive/${edition.id}.md`, site)), edition));
}
for (const [source, target] of Object.entries(data)) cpSync(new URL(source, repository), new URL('public/' + target, site));

cpSync(new URL('docs/phase-0.csv', repository), new URL('public/phase-0.csv', site));
for (const [path, target] of Object.entries(redirects)) {
  const file = new URL('public/' + path, site);
  mkdirSync(new URL('./', file), { recursive: true });
  writeFileSync(file, `<!doctype html><title>Moved</title><meta name="robots" content="noindex"><link rel="canonical" href="${target}"><meta http-equiv="refresh" content="0;url=${target}"><a href="${target}">This page moved</a>\n`);
}
