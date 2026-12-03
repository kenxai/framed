# Framed. — Change log

## Step 1 — Bug fixes

**Run first:** `supabase/migrations/001_step1_fixes.sql` in Supabase → SQL Editor.

| # | Problem | Fix | Files |
|---|---------|-----|-------|
| 1 | Dashboard script crashed (`s`/`$` used before declared) → name, XP, streak, mastery ring, contact sheet never filled | Moved the declaration to the top of the handler | `dashboard.html` |
| 2 | `esc()` replaced characters with themselves → stored XSS via gallery titles | Restored real HTML entities | `js/app.js` |
| 3 | Daily challenge could be submitted unlimited times (+250 XP each) | Unique constraint on `(user_id, challenge_id)`; duplicates removed; XP counts each challenge once | migration, `js/app.js` |
| 4 | `challenge_submissions` missing from setup SQL / no documented RLS | Added table, RLS and policies | migration, `framed_supabase_setup.sql` |
| 5 | Challenge photo was never uploaded | Uploads to `gallery` bucket, saves `image_url`, adds the photo to the Studio Gallery | `compare.html`, migration |
| 6 | Quiz XP added on every attempt (farmable) | XP from best attempt only | `js/app.js` |
| 7 | Streak used UTC days (Taipei days split at 8 AM) | Uses local calendar day | `js/app.js` |
| 8 | Simulator: 3 of 4 presets showed wrong exposure; EV tables weren't real stops | Real stop values, scene brightness per scene, all presets balance to 0 EV; lens range now f/1.4–f/16 | `simulator.html`, `login.html` |
| 9 | Dashboard said "Rembrandt Lighting Drill", challenge page said "45-Degree Window Light" | One shared `framed.CHALLENGE` config | `js/app.js`, `dashboard.html`, `compare.html` |

### Simulator exposure model
Exposure (stops) = aperture + shutter + ISO + scene brightness, relative to f/2.8 · 1/125s · ISO 400 in the Portrait scene.

| Scene | Brightness |
|---|---|
| Portrait (window light) | 0 |
| Sports (outdoor) | +1 |
| Sunset | +2 |
| Night City | −3 |

**Note for the Flutter app:** XP = completed modules × 100 + best quiz score × 20 + each challenge's XP once. Streak uses local days.
