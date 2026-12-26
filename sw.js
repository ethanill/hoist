// The old address no longer runs the site. This takes the place of the worker that kept a copy of it there for use without a
// connection, which would otherwise go on showing that copy for ever. It clears the copy away and then itself. A page that is
// open at that moment carries on, as all its files are still at the old address. The next visit is sent on by index.html.
self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) await caches.delete(k);
  await self.registration.unregister();
})()));
