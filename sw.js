/* קובץ שירות: מאפשר התקנה כאפליקציה, שומר עותק של קבצי האפליקציה ומציג התראות שמגיעות מהשרת. הנתונים תמיד מגיעים מהשרת. */
const CACHE = 'team52-v4';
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

/* התראה שהגיעה מהשרת: מוצגת בטלפון גם כשהאפליקציה סגורה */
self.addEventListener('push', e => {
  let data = {};
  try { data = e.data ? e.data.json() : {}; } catch (_) { data = { title: 'תחנות 52 - משימות', body: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(data.title || 'תחנות 52 - משימות', {
    body: data.body || '',
    tag: data.tag,
    icon: 'icon-192.png',
    badge: 'icon-192.png',
    lang: 'he',
    dir: 'rtl',
    data: { url: data.url || './#alerts' }
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const target = new URL(e.notification.data && e.notification.data.url || './', self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
    for (const c of list) { if ('focus' in c) { c.navigate(target).catch(() => {}); return c.focus(); } }
    return self.clients.openWindow(target);
  }));
});
