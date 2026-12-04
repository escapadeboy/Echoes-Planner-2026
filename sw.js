// Echoes Planner '26 service worker: keeps the app usable with weak or no signal.
const V = 'ep26-v16';
const AUD = 'ep26-audio'; // previews kept on the phone (artists in your plan, and ones you've played)
const CORE = ['/', '/index.html', '/vendor/supabase.js', '/manifest.webmanifest', '/img/icon-192.png', '/img/icon-512.png'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(V).then(c => c.addAll(CORE)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== V && k !== AUD).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
// serve a kept preview, cutting out the byte range the audio player asks for
async function fromKept(r) {
  const c = await caches.open(AUD);
  const m = await c.match(r.url, { ignoreVary: true });
  if (!m) return Response.error();
  const range = r.headers.get('range');
  if (!range) return m;
  const buf = await m.arrayBuffer(), len = buf.byteLength;
  const g = /bytes=(\d*)-(\d*)/.exec(range) || [];
  let s0 = g[1] ? +g[1] : (g[2] ? Math.max(0, len - +g[2]) : 0), e0 = g[1] && g[2] ? Math.min(+g[2], len - 1) : len - 1;
  if (s0 >= len) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${len}` } });
  return new Response(buf.slice(s0, e0 + 1), { status: 206, headers: { 'Content-Type': 'audio/mp4', 'Content-Range': `bytes ${s0}-${e0}/${len}`, 'Content-Length': String(e0 - s0 + 1), 'Accept-Ranges': 'bytes' } });
}
self.addEventListener('fetch', e => {
  const r = e.request;
  if (r.method !== 'GET') return;
  const u = new URL(r.url);
  if (u.hostname.endsWith('supabase.co')) return; // live data: never cache
  if (u.origin === location.origin && u.pathname.startsWith('/_vercel/')) return;
  if (u.origin === location.origin && u.pathname === '/api/audio') {
    // stream from the network; with no signal, play the copy kept on the phone
    e.respondWith(fetch(r).catch(() => fromKept(r)));
    return;
  }
  if (u.origin === location.origin && u.pathname === '/api/previews') {
    // network first, so the list of previews is still known offline
    e.respondWith(fetch(r).then(res => { if (res.ok) { const c = res.clone(); caches.open(V).then(x => x.put('/api/previews', c)); } return res; })
      .catch(() => caches.match('/api/previews')));
    return;
  }
  if (u.origin === location.origin && u.pathname.startsWith('/api/')) return;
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

// set reminders sent from /api/push
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { body: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(d.title || "Echoes '26", {
    body: d.body || '', tag: d.tag || undefined, renotify: !!d.tag, icon: '/img/icon-192.png', data: { url: d.url || '/#plan' }
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = (e.notification.data && e.notification.data.url) || '/#plan';
  e.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then(ws => {
    for (const w of ws) { if ('focus' in w) { if ('navigate' in w) w.navigate(url).catch(() => {}); return w.focus(); } }
    return clients.openWindow(url);
  }));
});
