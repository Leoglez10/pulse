import { defineConfig } from 'vite';

// The host passes the address and the port, and refuses any other origin.
// There is no Fast Refresh plugin: it needs an inline script, which this policy blocks.
export default defineConfig(({ command }) => ({
  server: {
    headers: command === 'serve' ? {
      'Content-Security-Policy': [
        "default-src 'none'", "script-src 'self'", "style-src 'self'", "img-src 'self'",
        "connect-src 'self' ws://127.0.0.1:*", "object-src 'none'", "base-uri 'none'",
        "frame-src 'none'", "form-action 'none'",
      ].join('; '),
    } : {},
  },
}));
