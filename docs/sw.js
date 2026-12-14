// Karmienie psa: service worker (powiadomienia + działanie bez internetu).
const CACHE = 'karmienie-v11';
const LIB = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js';
const SHELL = ['./', 'index.html', 'config.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png', 'apple-touch-icon.png', LIB];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).catch(() => {}).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
    await self.clients.claim();
  })());
});
// Najpierw sieć, a bez internetu ostatnia zapisana wersja.
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || (new URL(req.url).origin !== self.location.origin && req.url !== LIB)) return;
  e.respondWith((async () => {
    try {
      // Pliki apki zawsze świeże z serwera (bez pamięci podręcznej przeglądarki).
      const res = req.url === LIB ? await fetch(req) : await fetch(req.url, { cache: 'no-cache' });
      if (res.ok) (await caches.open(CACHE)).put(req, res.clone());
      return res;
    } catch {
      return (await caches.match(req, { ignoreSearch: true })) || (await caches.match('index.html')) || Response.error();
    }
  })());
});

self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch { d = { body: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'Nakarm psa!', {
    body: d.body || '',
    tag: d.tag || 'karmienie',
    renotify: true,
    requireInteraction: true,
    icon: 'icon-192.png',
    badge: 'icon-192.png',
    data: { url: d.url || './?alarm=1' },
  }));
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || './?alarm=1', self.registration.scope).href;
  e.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) {
      if (c.url.startsWith(self.registration.scope)) {
        await c.focus();
        c.postMessage({ type: 'alarm' });
        return;
      }
    }
    await self.clients.openWindow(url);
  })());
});
