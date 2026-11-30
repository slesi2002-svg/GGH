const CACHE = 'xtb-photo-ui-v12';
const ASSETS = [
  './',
  './index.html',
  './manifest.webmanifest',
  './icon-512.png',
  './icon-maskable-512.png',
  './photo-ui/portfolio-track.png',
  './photo-ui/nav-portfolio.png',
  './photo-ui/nav-portfolio-glyphs.png',
  './photo-ui/positions-header.png',
  './photo-ui/positions-track.png',
  './photo-ui/markets-header.png',
  './photo-ui/markets-track.png',
  './photo-ui/nav-markets.png',
  './photo-ui/nav-markets-glyphs.png'
];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(ASSETS)));
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  event.respondWith(
    fetch(event.request)
      .then((response) => {
        const copy = response.clone();
        caches.open(CACHE).then((cache) => cache.put(event.request, copy));
        return response;
      })
      .catch(() => caches.match(event.request, { ignoreSearch: true }).then((cached) => {
        if (cached) return cached;
        if (event.request.mode === 'navigate') return caches.match('./index.html');
        throw new Error('Offline asset unavailable');
      }))
  );
});
