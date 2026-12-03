-- =====================================================================
-- Framed. — Step 1 migration
-- Run once in Supabase > SQL Editor > New query > Run.
-- Safe to re-run: every statement checks before changing anything.
-- =====================================================================

-- 1. Remove duplicate challenge submissions (keep each user's FIRST one),
--    otherwise the unique constraint below cannot be added.
delete from public.challenge_submissions a
using public.challenge_submissions b
where a.user_id = b.user_id
  and a.challenge_id = b.challenge_id
  and a.id > b.id;

-- 2. One submission per user per challenge (stops +250 XP farming).
--    The web app already expects error 23505 when this is violated.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'challenge_submissions_one_per_user'
  ) then
    alter table public.challenge_submissions
      add constraint challenge_submissions_one_per_user unique (user_id, challenge_id);
  end if;
end $$;

-- 3. Store the uploaded challenge photo.
alter table public.challenge_submissions
  add column if not exists image_url text;

-- 4. Row Level Security for challenge_submissions
--    (this table was missing from framed_supabase_setup.sql).
alter table public.challenge_submissions enable row level security;

drop policy if exists "own challenges select" on public.challenge_submissions;
create policy "own challenges select" on public.challenge_submissions
  for select to authenticated using (auth.uid() = user_id);

drop policy if exists "own challenges insert" on public.challenge_submissions;
create policy "own challenges insert" on public.challenge_submissions
  for insert to authenticated with check (auth.uid() = user_id);

grant select, insert on public.challenge_submissions to authenticated;
grant usage, select on sequence public.challenge_submissions_id_seq to authenticated;

-- 5. Check: this should list the two policies above.
select policyname, cmd from pg_policies where tablename = 'challenge_submissions';
