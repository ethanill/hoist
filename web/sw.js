// Keeps the site working without a connection. VERSION is filled in by Tools/build_web.sh.
const CACHE = 'hoist-VERSION';
const SHELL = ['./', 'style.css', 'fonts/bodoni.woff2', 'manifest.webmanifest', 'icons/180.png', 'icons/192.png',
  ...['about', 'app', 'art', 'atlas', 'beast', 'chart', 'color', 'dom', 'figure', 'flaggle', 'flags', 'games', 'gauntlet', 'generator', 'glass', 'globe', 'learn', 'mixer', 'moved', 'orienteering', 'painter', 'passage', 'passport', 'progress', 'random', 'results', 'round', 'search', 'stage', 'stamps', 'colour', 'world'].map(f => `js/${f}.js`),
  ...['flags', 'kit', 'extra', 'sources', 'maps/regions'].map(f => `data/${f}.json`), ...['easy', 'medium', 'hard', 'flawless'].map(f => `data/levels/${f}.png`), ...['flaggle', 'orienteering', 'learn', 'cards', 'pairs', 'generator', 'gauntlet', 'padlock', 'cleared'].map(f => `data/games/${f}.png`),
  ...['top-a', 'top-b', 'top-c', 'top-d', 'low-a', 'low-b', 'low-c', 'low-d', 'eye-l', 'eye-r', 'pupil', 'twill', 'fur', 'frame', 'wall-top', 'wall-low', 'cleared'].map(f => `data/gauntlet/${f}.webp`),
  // The painted flags are left until they are wanted, as they are most of the weight.
  'data/globe/places.json', ...['figures', 'land', 'pole', 'small', 'small-dark'].map(f => `data/globe/${f}.webp`)];

self.addEventListener('install', e => e.waitUntil(
  caches.open(CACHE).then(c => c.addAll(SHELL.map(u => new Request(u, { cache: 'reload' })))).then(() => self.skipWaiting())));

self.addEventListener('activate', e => e.waitUntil(
  caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith('hoist-') && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())));

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith(caches.open(CACHE).then(async c => {
    const key = e.request.mode === 'navigate' ? './' : e.request;
    const hit = await c.match(key, { ignoreSearch: true });
    if (hit) return hit;
    const r = await fetch(e.request);
    if (r.ok && r.type === 'basic') c.put(key, r.clone());
    return r;
  }));
});

// Once it is on a home screen, fetch every flag, so all of it works on a plane.
self.addEventListener('message', e => {
  if (e.data?.keep) e.waitUntil(caches.open(CACHE).then(async c => {
    for (const u of e.data.keep) if (!await c.match(u)) await c.add(u).catch(() => {});
  }));
});
