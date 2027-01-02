// Keeps the app's two big files on the phone. The site is published again
// every hour for new stories, and GitHub Pages then reports every file as
// changed. automation/story_pages.py adds ?v=<start of the file's SHA-256> to
// their addresses, so a new build always has a new address. Nothing else, in
// particular no page, is ever answered from here.
const CACHE = 'app-files';
const FILES = /^\/(main\.dart\.js|splash\.webp)$/;

self.addEventListener('install', () => self.skipWaiting());

function version(address) {
  const url = new URL(address, self.location.origin);
  return url.origin === self.location.origin && FILES.test(url.pathname)
    ? url.searchParams.get('v')
    : null;
}

async function keep(address, response) {
  const body = await response.clone().arrayBuffer();
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', body));
  const hash = Array.from(digest, (b) => b.toString(16).padStart(2, '0')).join('');
  // While a new build spreads, a server may still send the previous file.
  if (!hash.startsWith(version(address))) return;
  const cache = await caches.open(CACHE);
  await cache.put(address, response);
  const path = new URL(address).pathname;
  for (const old of await cache.keys()) {
    if (new URL(old.url).pathname === path && old.url !== address) await cache.delete(old);
  }
}

self.addEventListener('fetch', (event) => {
  const address = event.request.url;
  if (event.request.method !== 'GET' || !version(address)) return;
  event.respondWith((async () => {
    const kept = await caches.match(address).catch(() => undefined);
    if (kept) return kept;
    const response = await fetch(event.request);
    if (response.ok) event.waitUntil(keep(address, response.clone()).catch(() => {}));
    return response;
  })());
});

// Sent by the page once the app runs: files it loaded before this worker.
self.addEventListener('message', (event) => {
  event.waitUntil(Promise.all(event.data.map(async (address) => {
    if (!version(address) || (await caches.match(address))) return;
    const response = await fetch(address);
    if (response.ok) await keep(address, response);
  })).catch(() => {}));
});
