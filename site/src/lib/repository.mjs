import { pathToFileURL } from 'node:url';

// Every package script runs from site/. import.meta.url would move with the bundled build output.
export const repository = new URL('../', pathToFileURL(process.cwd() + '/'));
