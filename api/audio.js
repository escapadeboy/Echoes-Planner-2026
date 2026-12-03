// Streams an Apple Music 30-second preview from our own domain, so every browser
// plays it and the page can read the sound for the visualiser. Only Apple preview
// files are allowed, so this can't be used as an open proxy.
// The whole file (about 1 MB) is always fetched once; byte ranges are cut here, so a
// partial answer is never cached and handed to someone who asked for the full file.
const memo = new Map(); // warm-instance cache, newest last
async function load(url) {
  if (memo.has(url)) { const b = memo.get(url); memo.delete(url); memo.set(url, b); return b; }
  let r;
  for (let t = 0; t < 2 && !(r && r.ok); t++) {
    try { r = await fetch(url); } catch (e) { r = null; }
  }
  if (!r || !r.ok) return null;
  const b = Buffer.from(await r.arrayBuffer());
  memo.set(url, b); while (memo.size > 40) memo.delete(memo.keys().next().value);
  return b;
}
module.exports = async function handler(req, res) {
  let u;
  try { u = new URL(String(req.query.u || '')); } catch (e) { res.status(400).end('bad url'); return; }
  if (u.protocol !== 'https:' || !/^audio-ssl\.itunes\.apple\.com$/.test(u.hostname) || !u.pathname.startsWith('/itunes-assets/')) {
    res.status(400).end('not allowed'); return;
  }
  const b = await load(u.toString());
  if (!b) { res.setHeader('Cache-Control', 'no-store'); res.status(502).end('upstream'); return; }
  res.setHeader('Content-Type', 'audio/mp4'); // Apple labels previews audio/x-m4p, which some browsers refuse
  res.setHeader('Accept-Ranges', 'bytes');
  const m = /^bytes=(\d*)-(\d*)$/.exec(String(req.headers.range || '').trim());
  if (m && (m[1] || m[2])) {
    let s, e;
    if (m[1]) { s = +m[1]; e = m[2] ? Math.min(+m[2], b.length - 1) : b.length - 1; }
    else { s = Math.max(0, b.length - +m[2]); e = b.length - 1; }
    if (s >= b.length || s > e) { res.setHeader('Content-Range', `bytes */${b.length}`); res.setHeader('Cache-Control', 'no-store'); res.status(416).end(); return; }
    res.setHeader('Content-Range', `bytes ${s}-${e}/${b.length}`);
    res.setHeader('Content-Length', e - s + 1);
    res.setHeader('Cache-Control', 'private, no-store'); // never let the CDN keep a slice
    res.status(206).end(b.subarray(s, e + 1));
    return;
  }
  res.setHeader('Content-Length', b.length);
  res.setHeader('Cache-Control', 'public, max-age=86400, s-maxage=604800, immutable');
  res.status(200).end(b);
};
