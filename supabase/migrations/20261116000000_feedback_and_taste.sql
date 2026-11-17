-- Visited places with thumbs up or down, Favorites and Avoid lists, and a Restaurant category.
-- Run once, after the saved places migration: SQL Editor → New query → paste → Run.
--
-- Removes  user_settings.show_gas_prices, if it's still there (see below)
-- Changes  places.category also allows 'restaurant'
-- Adds     user_settings.favorites and .avoid   free words ranking matches ("BBQ", "Chick-fil-A")
--          place_feedback   places a user went to, with an optional thumbs up or down
--          record_visit     adds a place if it's new and records the visit, in one call


-- ─── Remove gas prices, if still there ──────────────────────────────────────

-- The saved places migration drops this column, but that line was added after the migration
-- may already have run. "if exists" makes both cases end the same way.
alter table public.user_settings drop column if exists show_gas_prices;


-- ─── Restaurant category ────────────────────────────────────────────────────

-- MapKit has one restaurant category. 'restaurant' is any restaurant; 'fastFood' is only what
-- the Fast Food chip found. No "if exists": a wrong name should stop the migration, not leave
-- the old rule in place.
alter table public.places
  drop constraint places_category_check,
  add constraint places_category_check
    check (category in ('gas', 'coffee', 'fastFood', 'restaurant'));


-- ─── Favorites and avoid ────────────────────────────────────────────────────

-- Check constraints can't run queries, so the per-word rules live in these two functions.
-- Words are compared ignoring case, the same way ranking will match them.

-- True when every word is 1–50 characters with no spaces at either end, and none repeats.
create or replace function public.is_valid_word_list(words text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(w is not null and char_length(w) between 1 and 50 and w !~ '^\s|\s$'), true)
     and count(distinct lower(w)) = count(*)
  from unnest(words) as w;
$$;

-- True when a word is in both lists.
create or replace function public.word_lists_overlap(a text[], b text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select exists (
    select 1 from unnest(a) as x, unnest(b) as y
    where lower(x) = lower(y)
  );
$$;

-- Free words, not PlaceCategory values. Ranking matches them against a place's name and categories.
alter table public.user_settings
  add column favorites text[] not null default '{}',
  add column avoid     text[] not null default '{}',
  add constraint user_settings_favorites_count       check (cardinality(favorites) <= 20),
  add constraint user_settings_avoid_count           check (cardinality(avoid) <= 20),
  add constraint user_settings_favorites_words       check (public.is_valid_word_list(favorites)),
  add constraint user_settings_avoid_words           check (public.is_valid_word_list(avoid)),
  add constraint user_settings_favorites_avoid_apart check (not public.word_lists_overlap(favorites, avoid));


-- ─── place_feedback ─────────────────────────────────────────────────────────

-- "This user went to this place," and whether they liked it. Set up like saved_places:
-- the place's details live once in places, and a user has at most one row per place.
create table public.place_feedback (
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  place_id   text not null references public.places (id),
  liked      boolean,                              -- null = went there, no thumbs yet
  visited_at timestamptz not null default now(),
  primary key (user_id, place_id)
);

create index place_feedback_place_id_idx on public.place_feedback (place_id);

alter table public.place_feedback enable row level security;

create policy "Users can read their own visits"
  on public.place_feedback for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Users can record visits for themselves"
  on public.place_feedback for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "Users can rate their own visits"
  on public.place_feedback for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "Users can remove their own visits"
  on public.place_feedback for delete to authenticated
  using (user_id = (select auth.uid()));


-- ─── record_visit ───────────────────────────────────────────────────────────

-- Adds the place to places if it's new, then records the visit for the caller, in one call.
-- Recording a place again replaces its thumbs and time with the ones given, so sending the
-- same visit twice (as the app's offline queue can) ends the same as sending it once.
-- Runs as the caller (security invoker), so the RLS policies above still apply.
--   place:      same shape as save_place
--   liked:      true, false, or null for no thumbs
--   visited_at: when the user was there; defaults to now
create or replace function public.record_visit(place jsonb, liked boolean default null,
                                               visited_at timestamptz default now())
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  insert into public.places (id, name, category, latitude, longitude, address)
  select p.id, p.name, p.category, p.latitude, p.longitude, p.address
  from jsonb_to_record(record_visit.place)
    as p (id text, name text, category text, latitude double precision,
          longitude double precision, address text)
  on conflict (id) do nothing;

  insert into public.place_feedback (place_id, liked, visited_at)
  values (record_visit.place ->> 'id', record_visit.liked, record_visit.visited_at)
  on conflict (user_id, place_id) do update
    set liked = excluded.liked, visited_at = excluded.visited_at;
end;
$$;


-- ─── API access ─────────────────────────────────────────────────────────────

-- user_settings already has "grant select, update" on the whole table (initial schema).
-- A table-wide grant covers columns added later, so favorites and avoid need no new grant.

-- Start from nothing so these grants are exact even if new tables were ever exposed automatically.
-- After recording, only the thumbs and the time can change. To record a different place, record that place.
revoke all on public.place_feedback from anon, authenticated;
grant select, insert, delete     on public.place_feedback to authenticated;
grant update (liked, visited_at) on public.place_feedback to authenticated;

revoke execute on function public.record_visit(jsonb, boolean, timestamptz) from public, anon;
grant  execute on function public.record_visit(jsonb, boolean, timestamptz) to authenticated;

-- The check constraints run these as whoever saves settings, so signed-in users need them.
revoke execute on function public.is_valid_word_list(text[]) from public, anon;
grant  execute on function public.is_valid_word_list(text[]) to authenticated;
revoke execute on function public.word_lists_overlap(text[], text[]) from public, anon;
grant  execute on function public.word_lists_overlap(text[], text[]) to authenticated;
