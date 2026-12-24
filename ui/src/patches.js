/**
 * Two colors derived from a text, so that a capture of the window can tell which text it shows.
 * The host computes the same colors in `Patches.swift`.
 */
export function patches(text) {
  let hash = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(text)) {
    hash = Math.imul(hash ^ byte, 0x01000193) >>> 0;
  }
  const level = (index) => ((hash >>> (index * 3)) & 7) * 32 + 16;
  return [0, 3].map((at) => [level(at), level(at + 1), level(at + 2)]);
}
