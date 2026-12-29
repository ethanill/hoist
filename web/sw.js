// Keeps the site working without a connection. Tools/build_web.sh fills in the version, and every script and picture of the games as PARTS.
const CACHE = 'hoist-VERSION';
const SHELL = ['./', 'style.css', 'fonts/bodoni.woff2', 'manifest.webmanifest', 'icons/180.png', 'icons/192.png', ...'PARTS'.split(' '),
  ...['flags', 'kit', 'extra', 'sources', 'maps/regions', 'globe/places'].map(f => `data/${f}.json`),
  // The painted flags are left until they are wanted, as they are most of the weight.
  ...['figures', 'land', 'pole', 'small', 'small-dark'].map(f => `data/globe/${f}.webp`)];

self.addEventListener('install', e => e.waitUntil(
  caches.open(CACHE).then(c => c.addAll(SHELL.map(u => new Request(u, { cache: 'reload' })))).then(() => self.skipWaiting())));

self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));

// A page of the version before may still be open, and ask for files that are gone from the server. So what was kept for it stays until a page
// of this version is opened.
const tidy = async () => Promise.all((await caches.keys()).filter(k => k.startsWith('hoist-') && k !== CACHE).map(k => caches.delete(k)));

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  const page = e.request.mode === 'navigate';
  if (page) e.waitUntil(tidy());
  e.respondWith(caches.open(CACHE).then(async c => {
    const key = page ? './' : e.request;
    const hit = await c.match(key, { ignoreSearch: true });
    if (hit) return hit;
    const r = await fetch(e.request).catch(() => null);
    if (!r?.ok) return await caches.match(e.request, { ignoreSearch: true }) ?? r ?? Response.error();
    if (r.type === 'basic') c.put(key, r.clone());
    return r;
  }));
});

// Once it is on a home screen, fetch every flag, so all of it works on a plane.
self.addEventListener('message', e => {
  if (e.data?.keep) e.waitUntil(caches.open(CACHE).then(async c => {
    for (const u of e.data.keep) if (!await c.match(u)) await c.add(u).catch(() => {});
  }));
});
