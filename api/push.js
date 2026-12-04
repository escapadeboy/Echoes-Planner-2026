// Sends set reminders. Called every minute by the Supabase job with the reminders that are due,
// or by the app itself to send one test notification to the phone that asked for it.
const webpush = require('web-push');

const okSub = s => s && typeof s.endpoint === 'string' && /^https:\/\//.test(s.endpoint) && s.keys && s.keys.p256dh && s.keys.auth;

module.exports = async (req, res) => {
  if (req.method !== 'POST') return res.status(405).end();
  const pub = process.env.VAPID_PUBLIC, priv = process.env.VAPID_PRIVATE;
  if (!pub || !priv) return res.status(500).json({ error: 'not configured' });
  webpush.setVapidDetails('mailto:nithinnarayan995@gmail.com', pub, priv);
  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
  body = body || {};

  if (body.test) {
    if (!okSub(body.sub)) return res.status(400).json({ error: 'bad subscription' });
    try {
      await webpush.sendNotification(body.sub, JSON.stringify({
        title: 'Reminders are on 🔔',
        body: "You'll get a nudge 15 minutes before each set in your plan.",
        tag: 'ep26-test', url: '/#plan'
      }), { TTL: 300 });
      return res.json({ ok: true });
    } catch (e) {
      return res.status(502).json({ error: String(e.statusCode || e.message) });
    }
  }

  if (!process.env.PUSH_SECRET || req.headers['x-push-secret'] !== process.env.PUSH_SECRET) return res.status(401).end();
  const msgs = Array.isArray(body.msgs) ? body.msgs.filter(m => okSub(m.sub)).slice(0, 1000) : [];
  const gone = [];
  let sent = 0;
  await Promise.all(msgs.map(async m => {
    try {
      await webpush.sendNotification(m.sub, JSON.stringify({ title: m.title, body: m.body, tag: m.tag, url: '/#plan' }), { TTL: 900, urgency: 'high' });
      sent++;
    } catch (e) {
      if (e.statusCode === 404 || e.statusCode === 410) gone.push(m.sub.endpoint);
    }
  }));
  res.json({ sent, gone });
};
