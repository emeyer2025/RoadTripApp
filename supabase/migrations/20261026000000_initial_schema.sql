-- RoadTripApp initial schema.
-- Run once in the Supabase dashboard: SQL Editor → New query → paste → Run.
--
-- Tables
--   profiles        one row per user (created automatically on sign-up)
--   user_settings   one row per user, the Settings screen
--   places          shared copies of MapKit places (gas, coffee, food, addresses)
--   trips           a user's saved trips
--   trip_waypoints  a trip's destinations, in order
--   trip_stops      places a user added to a trip along the way
--
-- Every table has Row Level Security (RLS) on. Users can only read and write
-- their own rows; places are readable by every signed-in user.


-- ─── Helpers ────────────────────────────────────────────────────────────────

-- Keeps updated_at current on any row that changes.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;


-- ─── profiles ───────────────────────────────────────────────────────────────

create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text check (char_length(display_name) <= 50),
  created_at   timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "Users can read their own profile"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));


-- ─── user_settings ──────────────────────────────────────────────────────────

create table public.user_settings (
  user_id                    uuid primary key references auth.users (id) on delete cascade,
  default_max_detour_minutes integer not null default 10
                             check (default_max_detour_minutes between 1 and 60),
  show_gas_prices            boolean not null default true,
  avoid_tolls                boolean not null default false,
  updated_at                 timestamptz not null default now()
);

alter table public.user_settings enable row level security;

create policy "Users can read their own settings"
  on public.user_settings for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Users can update their own settings"
  on public.user_settings for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create trigger user_settings_set_updated_at
  before update on public.user_settings
  for each row execute function public.set_updated_at();


-- Every new user (including anonymous sign-ins) gets a profile and default settings.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  insert into public.user_settings (user_id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ─── places ─────────────────────────────────────────────────────────────────

-- Shared by all users: the same Starbucks is one row no matter how many trips use it.
-- id is MapKit's place identifier (Place.id in the app).
create table public.places (
  id         text primary key check (char_length(id) between 1 and 200),
  name       text not null check (char_length(name) between 1 and 200),
  category   text check (category in ('gas', 'coffee', 'fastFood')),  -- PlaceCategory raw values; null = plain address
  latitude   double precision not null check (latitude between -90 and 90),
  longitude  double precision not null check (longitude between -180 and 180),
  address    text check (char_length(address) <= 300),
  created_at timestamptz not null default now()
);

alter table public.places enable row level security;

create policy "Signed-in users can read places"
  on public.places for select to authenticated
  using (true);

create policy "Signed-in users can add places"
  on public.places for insert to authenticated
  with check (true);


-- ─── trips ──────────────────────────────────────────────────────────────────

create table public.trips (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index trips_user_id_idx on public.trips (user_id);

alter table public.trips enable row level security;

create policy "Users can read their own trips"
  on public.trips for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Users can create their own trips"
  on public.trips for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "Users can update their own trips"
  on public.trips for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "Users can delete their own trips"
  on public.trips for delete to authenticated
  using (user_id = (select auth.uid()));

create trigger trips_set_updated_at
  before update on public.trips
  for each row execute function public.set_updated_at();


-- True when the signed-in user owns the trip. Used by the child tables' policies.
create or replace function public.owns_trip(trip uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.trips
    where id = trip and user_id = (select auth.uid())
  );
$$;


-- ─── trip_waypoints ─────────────────────────────────────────────────────────

-- The trip's destinations in driving order (position 0 is the first stop after the start).
create table public.trip_waypoints (
  id       uuid primary key default gen_random_uuid(),
  trip_id  uuid not null references public.trips (id) on delete cascade,
  place_id text not null references public.places (id),
  position integer not null check (position >= 0),
  -- Deferred so a reorder can swap positions inside one transaction.
  unique (trip_id, position) deferrable initially deferred
);

create index trip_waypoints_place_id_idx on public.trip_waypoints (place_id);

alter table public.trip_waypoints enable row level security;

create policy "Users can manage waypoints on their own trips"
  on public.trip_waypoints for all to authenticated
  using (public.owns_trip(trip_id))
  with check (public.owns_trip(trip_id));


-- ─── trip_stops ─────────────────────────────────────────────────────────────

-- Gas, coffee, or food a user tapped "Add to Trip" on. Unordered; a place is added once per trip.
create table public.trip_stops (
  trip_id  uuid not null references public.trips (id) on delete cascade,
  place_id text not null references public.places (id),
  added_at timestamptz not null default now(),
  primary key (trip_id, place_id)
);

create index trip_stops_place_id_idx on public.trip_stops (place_id);

alter table public.trip_stops enable row level security;

create policy "Users can manage stops on their own trips"
  on public.trip_stops for all to authenticated
  using (public.owns_trip(trip_id))
  with check (public.owns_trip(trip_id));


-- ─── save_trip ──────────────────────────────────────────────────────────────

-- Saves a trip and its ordered destinations in one call, so a half-saved trip can't happen.
-- Runs as the caller (security invoker), so all the RLS policies above still apply.
--   places: [{"id": "...", "name": "...", "category": "gas" | null,
--             "latitude": 0, "longitude": 0, "address": "..." | null}, ...]
create or replace function public.save_trip(trip_name text, places jsonb)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  new_trip_id uuid;
begin
  if jsonb_typeof(places) <> 'array' or jsonb_array_length(places) = 0 then
    raise exception 'A trip needs at least one destination';
  end if;

  insert into public.places (id, name, category, latitude, longitude, address)
  select p.id, p.name, p.category, p.latitude, p.longitude, p.address
  from jsonb_to_recordset(places)
    as p (id text, name text, category text, latitude double precision,
          longitude double precision, address text)
  on conflict (id) do nothing;

  insert into public.trips (name) values (trip_name)
  returning id into new_trip_id;

  insert into public.trip_waypoints (trip_id, place_id, position)
  select new_trip_id, p.value ->> 'id', (p.ordinality - 1)::integer
  from jsonb_array_elements(places) with ordinality as p;

  return new_trip_id;
end;
$$;


-- ─── API access ─────────────────────────────────────────────────────────────

-- "Automatically expose new tables" is off for this project, so the app's API role
-- only gets exactly what's granted here. Signed-out (anon) requests get nothing.
grant select, update                 on public.profiles       to authenticated;
grant select, update                 on public.user_settings  to authenticated;
grant select, insert                 on public.places         to authenticated;
grant select, insert, update, delete on public.trips          to authenticated;
grant select, insert, update, delete on public.trip_waypoints to authenticated;
grant select, insert, delete         on public.trip_stops     to authenticated;

revoke execute on function public.save_trip(text, jsonb) from public, anon;
grant  execute on function public.save_trip(text, jsonb) to authenticated;
revoke execute on function public.owns_trip(uuid) from public, anon;
grant  execute on function public.owns_trip(uuid) to authenticated;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.set_updated_at() from public, anon, authenticated;
