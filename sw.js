/* קובץ שירות פשוט: מאפשר התקנה כאפליקציה ושומר עותק של קבצי האפליקציה. הנתונים תמיד מגיעים מהשרת. */
const CACHE = 'team52-v1';
const FILES = ['./', 'index.html', 'supabase.js', 'manifest.json', 'icon-192.png', 'icon-512.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES))); self.skipWaiting(); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k)))));
  self.clients.claim();
});
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return;
  /* קודם מהרשת (כדי לקבל גרסה עדכנית), ואם אין אינטרנט - מהעותק השמור */
  e.respondWith(fetch(e.request).then(res => {
    const copy = res.clone();
    caches.open(CACHE).then(c => c.put(e.request, copy));
    return res;
  }).catch(() => caches.match(e.request)));
});
