// Serves Apple Music cover art from our own domain, so it loads even where
// browsers, blockers or networks refuse mzstatic.com. Only Apple artwork is allowed.
module.exports = async function handler(req, res) {
  let u;
  try { u = new URL(String(req.query.u || '')); } catch (e) { res.status(400).end('bad url'); return; }
  if (u.protocol !== 'https:' || !/^is\d-ssl\.mzstatic\.com$/.test(u.hostname) || !u.pathname.startsWith('/image/thumb/')) {
    res.status(400).end('not allowed'); return;
  }
  let r;
  for (let t = 0; t < 2 && !(r && r.ok); t++) {
    try { r = await fetch(u.toString()); } catch (e) { r = null; }
  }
  if (!r || !r.ok) { res.setHeader('Cache-Control', 'no-store'); res.status(502).end('upstream'); return; }
  res.setHeader('Content-Type', r.headers.get('content-type') || 'image/jpeg');
  res.setHeader('Cache-Control', 'public, max-age=2592000, s-maxage=2592000, immutable');
  res.status(200).end(Buffer.from(await r.arrayBuffer()));
};
