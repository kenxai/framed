# Framed. — Web app (Supabase edition)

Static website (HTML + JavaScript) backed by your Supabase project.
Same database and user accounts can be used by the Flutter mobile app.

## Files
- `login.html` – sign in / create account
- `dashboard.html`, `modules.html`, `quiz.html`, `gallery.html`, `simulator.html`, `compare.html`
- `js/config.js` – your Supabase URL + **publishable** key (safe to publish)
- `js/app.js` – shared code: login guard, sidebar/header, progress stats
- `supabase/framed_supabase_setup.sql` – database setup (already run on your project)

## Run it on your computer
Browsers block some features when you double-click an HTML file, so serve the folder:
- **VS Code:** install "Live Server", right-click `index.html` → *Open with Live Server*, or
- **Terminal:** `python -m http.server 8000` in this folder, then open http://localhost:8000

## Put it online free with GitHub Pages
1. Create a GitHub repo (e.g. `framed`) and upload everything in this folder (`index.html` must be at the top level).
2. Repo → **Settings → Pages** → Source: *Deploy from a branch* → Branch `main`, folder `/ (root)` → Save.
3. After ~1 minute your site is at `https://YOUR-USERNAME.github.io/framed/`.
4. In Supabase → **Authentication → URL Configuration**, set **Site URL** to that address and add it under **Redirect URLs**.

## If you get "permission denied" errors
Run this once in Supabase → SQL Editor:
```sql
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
```

## Notes
- Never put the Supabase **secret** / service_role key in this project.
- Turn off *Confirm email* in Supabase Auth while testing, or new users must click an emailed link before signing in.
- "Streak", "XP" and "Rank" are calculated from the user's real activity (module progress and quiz attempts).
- Camera Simulator and Photo Compare are interactive demos and do not save data.
