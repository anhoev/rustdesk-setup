// https://atcgroup.cc/rd serves install.ps1 of this repo, so the one-liner is short enough to type:
//
//   irm https://atcgroup.cc/rd | iex
//
// The Worker fetches the script itself instead of redirecting to GitHub: the PC then talks only to Cloudflare,
// so an old Windows PowerShell 5.1 that still offers just TLS 1.0 gets the script, and the script turns on
// TLS 1.2 before it downloads RustDesk from GitHub. Plain http is sent to https first (the zone does not do it).
// GitHub's raw cache (~5 min) plus 60 s here: a push to main is live within a few minutes.

const SCRIPT_URL = 'https://raw.githubusercontent.com/anhoev/rustdesk-setup/main/install.ps1';

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (url.protocol === 'http:') {
      url.protocol = 'https:';
      return Response.redirect(url.toString(), 301);
    }
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response('Method not allowed\n', { status: 405, headers: { allow: 'GET, HEAD' } });
    }

    const upstream = await fetch(SCRIPT_URL, { cf: { cacheTtl: 60, cacheEverything: true } });
    if (!upstream.ok) {
      // A non-2xx status makes `irm` throw before `iex` runs, so nothing half-baked gets executed.
      return new Response(`GitHub answered ${upstream.status} for install.ps1; try again in a minute.\n`, {
        status: 502,
        headers: { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store' },
      });
    }
    return new Response(request.method === 'HEAD' ? null : upstream.body, {
      headers: {
        'content-type': 'text/plain; charset=utf-8',
        'cache-control': 'no-store',
        'x-content-type-options': 'nosniff',
      },
    });
  },
};
