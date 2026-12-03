// Streams an Apple Music 30-second preview from our own domain, so every browser
// plays it and the page can read the sound for the visualiser. Only Apple preview
// files are allowed, so this can't be used as an open proxy.
module.exports = async function handler(req, res) {
  let u;
  try { u = new URL(String(req.query.u || '')); } catch (e) { res.status(400).end('bad url'); return; }
  if (u.protocol !== 'https:' || !/^audio-ssl\.itunes\.apple\.com$/.test(u.hostname) || !u.pathname.startsWith('/itunes-assets/')) {
    res.status(400).end('not allowed'); return;
  }
  const headers = {};
  if (req.headers.range) headers.range = req.headers.range;
  let r;
  try { r = await fetch(u.toString(), { headers }); } catch (e) { res.status(502).end('upstream'); return; }
  res.status(r.status);
  for (const h of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag', 'last-modified']) {
    const v = r.headers.get(h); if (v) res.setHeader(h, v);
  }
  if (!r.headers.get('accept-ranges')) res.setHeader('accept-ranges', 'bytes');
  if (/\.m4a$/i.test(u.pathname)) res.setHeader('content-type', 'audio/mp4'); // Apple labels previews audio/x-m4p, which some browsers refuse
  res.setHeader('Cache-Control', 'public, max-age=86400, s-maxage=604800, immutable');
  res.end(Buffer.from(await r.arrayBuffer()));
};
