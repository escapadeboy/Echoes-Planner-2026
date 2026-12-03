// Runs on every Vercel deploy: saves each artist's album cover into img/art/<slug>.jpg,
// so covers come from our own site as plain files instead of being fetched from Apple
// by every visitor. Never fails the deploy: anything it can't fetch is simply skipped,
// and the page falls back to /api/art, then to the music-note tile.
const fs = require('fs'), path = require('path');
const { find, ART } = require('../api/previews.js');
const OUT = path.join(__dirname, '..', 'img', 'art');
const slug = n => String(n).toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z0-9]/g, '');
const withTimeout = (p, ms) => Promise.race([p, new Promise((_, r) => setTimeout(() => r(new Error('timeout')), ms))]);
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  let ok = 0, miss = [];
  const names = Object.keys(ART);
  let i = 0;
  async function worker() {
    while (i < names.length) {
      const n = names[i++];
      try {
        const r = await withTimeout(find(ART[n]), 15000);
        if (!r || !r.art) { miss.push(n); continue; }
        const res = await withTimeout(fetch(r.art.replace(/\d+x\d+bb/, '200x200bb')), 15000);
        if (!res.ok) throw new Error('art ' + res.status);
        fs.writeFileSync(path.join(OUT, slug(n) + '.jpg'), Buffer.from(await res.arrayBuffer()));
        ok++;
      } catch (e) { miss.push(n + ' (' + e.message + ')'); }
    }
  }
  try { await Promise.all([worker(), worker(), worker()]); } catch (e) {}
  console.log(`album art: saved ${ok}, skipped ${miss.length}${miss.length ? ': ' + miss.join(', ') : ''}`);
})().catch(e => console.log('album art step skipped:', e.message)).finally(() => process.exit(0));
