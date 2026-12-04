// Echoes Planner '26 service worker: keeps the app usable with weak or no signal.
const V = 'ep26-v12';
const CORE = ['/', '/index.html', '/vendor/supabase.js'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(V).then(c => c.addAll(CORE)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== V).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const r = e.request;
  if (r.method !== 'GET') return;
  const u = new URL(r.url);
  if (u.hostname.endsWith('supabase.co')) return; // live data: never cache
  if (u.origin === location.origin && (u.pathname.startsWith('/api/') || u.pathname.startsWith('/_vercel/'))) return; // previews and audio: always fresh, range requests intact
  if (r.mode === 'navigate') {
    // network first, fall back to the cached app when offline
    e.respondWith(fetch(r).then(res => { const c = res.clone(); caches.open(V).then(x => x.put('/index.html', c)); return res; })
      .catch(() => caches.match('/index.html')));
    return;
  }
  if (u.origin === location.origin || u.hostname === 'fonts.googleapis.com' || u.hostname === 'fonts.gstatic.com') {
    // cache first, refresh in the background
    e.respondWith(caches.match(r).then(m => {
      const f = fetch(r).then(res => { if (res.ok || res.type === 'opaque') { const c = res.clone(); caches.open(V).then(x => x.put(r, c)); } return res; }).catch(() => m);
      return m || f;
    }));
  }
});
