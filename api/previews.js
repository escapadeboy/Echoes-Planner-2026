// Finds a 30-second Apple Music preview for each artist, server-side, cached by Vercel for a day.
// am = exact Apple Music artist ID; q = artist name that must match exactly.
const ART = {
  'Sulk Station': { q: 'Sulk Station' }, 'Hashbass': { q: 'Hashbass' },
  'When Chai Met Toast': { am: 1202624284 }, 'Thievery Corporation': { am: 2726532 },
  'Akashalive': { q: 'Akashalive' }, 'Ulloo': { q: 'Ulloo' }, 'HENGE': { am: 305386231 },
  'Parra for Cuva': { am: 643936015 }, 'Priyansha': { q: 'Priyansha Mishra' }, 'Sweely': { am: 1044310328 },
  'Hearthug': { q: 'Hearthug' }, 'Amit Nadig presents Amitharanga': { q: 'Amith Nadig' },
  'Two Eyed Wizard': { q: 'Two Eyed Wizard' }, 'Notep': { q: 'NOTEP' }, 'Alboe': { q: 'Alboe' },
  'Monophonik': { q: 'Monophonik' }, 'Lubiana': { q: 'Lubiana' }, 'Curtain Blue': { q: 'Curtain Blue' },
  "Cosmo's Midnight": { am: 634557076 }, 'MEUTE': { am: 1074700244 }, 'Tamil Jazz Collective': { q: 'Tamil Jazz Collective' },
  'Yussef Dayes': { am: 1147722309 }, 'Weval': { am: 606587384 }, 'Santana': { q: 'Santana Lambert' },
  'Fish56Octagon': { q: 'Fish56Octagon' }, 'Anyasa B2B Arjun Vagale presents Housewerk': { q: 'Arjun Vagale' },
  'Joris Voorn': { am: 121949655 }, 'Sakré': { q: 'Sakré' }, 'GNDHI': { q: 'GNDHI' }, 'SYEYL': { q: 'SYEYL' },
};
const memo = new Map(); // survives between warm invocations
const norm = x => String(x || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z0-9]/g, '');
async function get(url) {
  const r = await fetch(url, { headers: { 'user-agent': 'EchoesPlanner/1.0' } });
  if (!r.ok) throw new Error('itunes ' + r.status);
  return JSON.parse(await r.text());
}
async function find(a) {
  for (const c of ['IN', 'US']) {
    let hit = null;
    if (a.am) {
      const d = await get(`https://itunes.apple.com/lookup?id=${a.am}&entity=song&limit=15&country=${c}`);
      hit = (d.results || []).find(x => x.wrapperType === 'track' && x.previewUrl);
    } else {
      const d = await get(`https://itunes.apple.com/search?term=${encodeURIComponent(a.q)}&entity=song&attribute=artistTerm&limit=50&country=${c}`);
      const w = norm(a.q);
      hit = (d.results || []).find(x => x.previewUrl && String(x.artistName).split(/\s*(?:,|&|\bx\b|\bfeat\.?|\bft\.?)\s*/i).some(p => norm(p) === w));
    }
    if (hit) return { track: hit.trackName, by: hit.artistName, preview: hit.previewUrl, url: hit.trackViewUrl, art: hit.artworkUrl100 };
  }
  return null;
}
module.exports = async function handler(req, res) {
  const out = {}; let incomplete = false;
  const names = Object.keys(ART);
  let i = 0;
  async function worker() {
    while (i < names.length) {
      const n = names[i++];
      if (memo.has(n)) { out[n] = memo.get(n); continue; }
      try { const r = await find(ART[n]); memo.set(n, r); out[n] = r; }
      catch (e) { incomplete = true; }
    }
  }
  await Promise.all([worker(), worker(), worker()]);
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', incomplete ? 'public, s-maxage=120' : 'public, max-age=3600, s-maxage=86400, stale-while-revalidate=604800');
  res.status(200).send(JSON.stringify({ incomplete, artists: out }));
}
module.exports.find = find; module.exports.ART = ART;
