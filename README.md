# Echoes Planner '26

Unofficial, fan-made planner for **Echoes of Earth 2026** (Bengaluru, Dec 5–6).
Browse all 37 sets across four stages, build your plan with clash warnings, share it, and plan with your group.

Not affiliated with Echoes of Earth. Set times are copied from the festival's official schedule post; always check the festival's own channels.

## How it works
- **Static site:** `index.html` (no build step), deployed on Vercel.
- **Supabase backend:** anonymous sign-in (nickname only), synced plans, groups with 6-letter invite codes, live "who's going" counts, usage events.
- `vendor/supabase.js`: bundled `@supabase/supabase-js` UMD build (no CDN dependency).
- Works offline-ish: plan and checklist are kept in the browser; if Supabase is unreachable the planner still works solo.

## Links
- `/?g=CODE` opens the page ready to join a group.
- `/?p=EP26-…` opens the page with a friend's plan loaded for comparison.

## Database
- Schema and access rules: `supabase/migrations/`.
- Usage stats queries: `supabase/stats.sql`.

## Updating set times
Edit the `RAW` array near the top of the script in `index.html`. Keep the order of existing rows: share codes and saved plans refer to each set by its position.
