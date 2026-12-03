-- =====================================================================
-- Framed. — Supabase setup
-- Paste this whole file into Supabase > SQL Editor > New query > Run.
-- Safe to run once on a fresh project.
-- Existing project? Run the files in supabase/migrations/ instead.
-- =====================================================================

-- ---------- 1. TABLES ------------------------------------------------

-- One row per user (Supabase Auth keeps email + hashed password for us)
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  name        text not null default 'Student',
  role        text not null default 'Student',
  created_at  timestamptz not null default now()
);

create table public.modules (
  id          serial primary key,
  category    text not null check (category in ('composition','lighting','settings','angles')),
  tag         text not null,
  title       text not null,
  description text not null,
  notes       text not null,
  image_url   text not null,
  sort_order  int  not null default 0
);

-- Each user's progress per module (0-100)
create table public.module_progress (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  module_id   int  not null references public.modules(id)  on delete cascade,
  percent     int  not null default 0 check (percent between 0 and 100),
  completed   boolean not null default false,
  updated_at  timestamptz not null default now(),
  primary key (user_id, module_id)
);

create table public.quiz_questions (
  id           serial primary key,
  topic        text not null,
  stem         text not null,
  image_url    text,
  hud          jsonb not null default '[]',   -- e.g. ["1/60s","f/4.0","ISO 200","-1.5 EV"]
  options      jsonb not null,                -- array of answer strings
  answer_index int  not null,                 -- 0-based index of correct option
  explanation  text not null,
  sort_order   int  not null default 0
);

create table public.quiz_attempts (
  id          serial primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  score       int  not null,
  total       int  not null,
  created_at  timestamptz not null default now()
);

create table public.gallery_photos (
  id          serial primary key,
  user_id     uuid references public.profiles(id) on delete set null,  -- null = built-in sample
  title       text not null,
  meta        text not null default '',        -- e.g. "f/2.0 · 1/500s · ISO 100"
  image_url   text not null,
  created_at  timestamptz not null default now()
);

create table public.challenge_submissions (
  id           serial primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  challenge_id text not null default 'rembrandt-day-14',
  xp_awarded   int  not null default 250,
  image_url    text,
  created_at   timestamptz not null default now(),
  constraint challenge_submissions_one_per_user unique (user_id, challenge_id)
);

-- ---------- 2. AUTO-CREATE PROFILE ON SIGN-UP ------------------------
-- The app passes name/role as sign-up metadata; this copies it to profiles.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'name', split_part(new.email, '@', 1)),
    coalesce(new.raw_user_meta_data->>'role', 'Student')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- 3. ROW LEVEL SECURITY ------------------------------------
-- Without these, anyone with the public key could read/write everything.
alter table public.profiles        enable row level security;
alter table public.modules         enable row level security;
alter table public.module_progress enable row level security;
alter table public.quiz_questions  enable row level security;
alter table public.quiz_attempts   enable row level security;
alter table public.gallery_photos  enable row level security;
alter table public.challenge_submissions enable row level security;

-- Profiles: signed-in users can see profiles; edit only their own
create policy "profiles readable by signed-in users" on public.profiles
  for select to authenticated using (true);
create policy "users update own profile" on public.profiles
  for update to authenticated using (auth.uid() = id);

-- Course content: read-only for signed-in users
create policy "modules readable" on public.modules
  for select to authenticated using (true);
create policy "questions readable" on public.quiz_questions
  for select to authenticated using (true);

-- Progress + attempts: users only see and change their own rows
create policy "own progress select" on public.module_progress
  for select to authenticated using (auth.uid() = user_id);
create policy "own progress insert" on public.module_progress
  for insert to authenticated with check (auth.uid() = user_id);
create policy "own progress update" on public.module_progress
  for update to authenticated using (auth.uid() = user_id);

create policy "own attempts select" on public.quiz_attempts
  for select to authenticated using (auth.uid() = user_id);
create policy "own attempts insert" on public.quiz_attempts
  for insert to authenticated with check (auth.uid() = user_id);

-- Gallery: everyone signed in can view; users add/delete only their own
create policy "gallery readable" on public.gallery_photos
  for select to authenticated using (true);
create policy "gallery insert own" on public.gallery_photos
  for insert to authenticated with check (auth.uid() = user_id);
create policy "gallery delete own" on public.gallery_photos
  for delete to authenticated using (auth.uid() = user_id);

-- Challenges: users only see and add their own submissions
create policy "own challenges select" on public.challenge_submissions
  for select to authenticated using (auth.uid() = user_id);
create policy "own challenges insert" on public.challenge_submissions
  for insert to authenticated with check (auth.uid() = user_id);

-- ---------- 4. STORAGE BUCKET FOR UPLOADED PHOTOS --------------------
insert into storage.buckets (id, name, public)
values ('gallery', 'gallery', true)
on conflict (id) do nothing;

create policy "gallery files public read" on storage.objects
  for select using (bucket_id = 'gallery');
-- Users may upload only into a folder named after their own user id
create policy "gallery files upload own folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'gallery' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "gallery files delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'gallery' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- 5. STARTER DATA (copied from your PHP pages) -------------

insert into public.modules (category, tag, title, description, notes, image_url, sort_order) values
('settings','15 min · Optics',$$Demystifying Aperture & Bokeh$$,
 $$Learn how entrance pupil dilation governs exposure volume and focal plane slicing across fast prime lenses.$$,
 $$Lower f-numbers (f/1.4, f/2.0) widen the aperture diaphragm, letting in more light and isolating subjects with creamy background bokeh.$$,
 'https://images.unsplash.com/photo-1520334335431-7e8c14f7b6b1?auto=format&fit=crop&w=700&q=80',1),
('settings','22 min · Exposure',$$Shutter Mechanics: Freezing Milliseconds$$,
 $$Master focal-plane curtains, motion blur thresholds, and calculate panning velocity ratios for moving subjects.$$,
 $$Fast shutter speeds (1/500s–1/4000s) freeze athletic motion, while slow speeds (1/15s–1s) turn water and traffic into smooth light trails.$$,
 'https://images.unsplash.com/photo-1517649763962-0c62326fe018?auto=format&fit=crop&w=700&q=80',2),
('settings','18 min · Sensors',$$ISO Sensitivity & Sensor Noise$$,
 $$Unpack gain amplification, signal-to-noise ratios, and sensor invariance to retain detail in extreme contrasts.$$,
 $$Keep ISO at base values (50–200) for maximum dynamic range; raise ISO in low light when aperture and shutter speed reach their limits.$$,
 'https://images.unsplash.com/photo-1519501025264-65ba15a82390?auto=format&fit=crop&w=700&q=80',3),
('composition','12 min · Composition',$$Composition: Geometry & Balance$$,
 $$Break standard centering habits. Implement dynamic diagonals, leading lines, and golden ratios in-frame.$$,
 $$Place focal subjects along the intersecting thirds and use architectural lines to guide the viewer naturally through the frame.$$,
 'https://images.unsplash.com/photo-1500634245200-e5245c7574ef?auto=format&fit=crop&w=700&q=80',4),
('lighting','30 min · Lighting',$$Studio Lighting: Key & Rim Ratios$$,
 $$Sculpt human form through lighting contrast ratios (1:2 to 1:8), diffusion modifiers, and falloff physics.$$,
 $$Soften harsh directional light with translucent scrims or octaboxes to create smooth skin-tone transitions and controlled shadow falloff.$$,
 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=700&q=80',5),
('angles','20 min · Perspective',$$Lens Telemetry: Spatial Compression$$,
 $$Analyze how focal length dictates apparent distance between foreground and background visual layers.$$,
 $$Telephoto lenses (85mm–200mm) visually compress backgrounds closer to your subject, whereas wide angles (24mm–35mm) exaggerate depth.$$,
 'https://images.unsplash.com/photo-1469334031218-e382a71b716b?auto=format&fit=crop&w=700&q=80',6);

insert into public.quiz_questions (topic, stem, image_url, hud, options, answer_index, explanation, sort_order) values
('EXPOSURE DYNAMICS',
 $$You are photographing a fast-moving cyclist at dusk with an 85mm f/1.4 lens. Your meter reads -1.5 EV at 1/60s and ISO 200. What is the optimal adjustment to freeze motion and balance exposure?$$,
 'https://images.unsplash.com/photo-1517649763962-0c62326fe018?auto=format&fit=crop&w=1000&q=80',
 '["1/60s","f/4.0","ISO 200","-1.5 EV"]',
 '["Keep 1/60s, open aperture to f/1.4, keep ISO 200","Increase shutter to 1/500s, open aperture to f/1.8, raise ISO to 1600","Stop down to f/16 and lower shutter to 1/15s","Switch to Bulb mode with continuous burst firing"]',
 1,
 $$Raising shutter speed to 1/500s freezes the cyclist, while opening to f/1.8 and raising ISO to 1600 compensates for the light loss.$$,1),
('DEPTH OF FIELD',
 $$Which aperture setting yields the shallowest depth of field and creamiest background bokeh for an editorial portrait?$$,
 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=1000&q=80',
 '["1/250s","f/1.4","ISO 100","0.0 EV"]',
 '["f/1.4","f/5.6","f/11","f/22"]',
 0,
 $$Smaller f-numbers like f/1.4 represent a wider physical aperture opening, producing the shallowest plane of focus.$$,2),
('SENSOR SENSITIVITY',
 $$What is the primary visual trade-off when pushing sensor gain from ISO 100 to ISO 12800 in a dim environment?$$,
 'https://images.unsplash.com/photo-1519501025264-65ba15a82390?auto=format&fit=crop&w=1000&q=80',
 '["1/60s","f/2.8","ISO 12800","0.0 EV"]',
 '["Narrower depth of field","Increased luminance/color noise and reduced dynamic range","Slower mechanical shutter curtain speed","Optical barrel distortion"]',
 1,
 $$Higher ISO amplifies both the light signal and electronic noise, introducing grain and reducing shadow/highlight latitude.$$,3),
('COMPOSITION',
 $$When composing a street scene with a walking pedestrian, where should you place the subject to create kinetic anticipation?$$,
 'https://images.unsplash.com/photo-1469334031218-e382a71b716b?auto=format&fit=crop&w=1000&q=80',
 '["1/500s","f/8.0","ISO 200","0.0 EV"]',
 '["Dead center with equal margins","Along a vertical third with open lead room ahead of their stride","Cropped tightly against the edge they are walking toward","In the extreme top-left corner"]',
 1,
 $$Giving a moving subject open negative space (lead room) in the direction of travel creates natural visual momentum.$$,4),
('METERING & LIGHT',
 $$Why do photographers frequently dial in -0.7 EV exposure compensation when shooting vibrant golden hour sunsets?$$,
 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=1000&q=80',
 '["1/320s","f/5.6","ISO 100","-0.7 EV"]',
 '["To intentionally blur the clouds","To prevent sky highlights from clipping and preserve rich color saturation","To increase lens focal length","To disable autofocus tracking"]',
 1,
 $$Underexposing slightly protects delicate highlight detail in sunset skies and deepens warm amber tones.$$,5);

insert into public.gallery_photos (user_id, title, meta, image_url) values
(null,'Golden Hour Silhouette','f/2.0 · 1/500s · ISO 100','https://images.unsplash.com/photo-1500634245200-e5245c7574ef?auto=format&fit=crop&w=800&q=80'),
(null,'Morning Mist Ridge','f/8.0 · 1/125s · ISO 100','https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=800&q=80'),
(null,'Studio Portrait Study','f/1.4 · 1/250s · ISO 200','https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=800&q=80'),
(null,'Architectural Lines','f/11 · 1/60s · ISO 100','https://images.unsplash.com/photo-1518495973542-4542c06a5843?auto=format&fit=crop&w=800&q=80'),
(null,'Urban Dusk','f/2.8 · 1/60s · ISO 1600','https://images.unsplash.com/photo-1519501025264-65ba15a82390?auto=format&fit=crop&w=800&q=80'),
(null,'Street Motion','f/5.6 · 1/1000s · ISO 400','https://images.unsplash.com/photo-1469334031218-e382a71b716b?auto=format&fit=crop&w=800&q=80');
