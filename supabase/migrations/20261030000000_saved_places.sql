-- Saved places instead of saved trips, like the Library in Apple Maps. Also drops gas prices.
-- Run once, after the initial schema: SQL Editor → New query → paste → Run.
--
-- Removes  trips, trip_waypoints, trip_stops, and the save_trip and owns_trip functions
--          user_settings.show_gas_prices (MapKit doesn't give us gas prices)
-- Adds     saved_places   places a user saved; pinned ones are listed first
--          save_place     adds a place if it's new and saves it for the user, in one call


-- ─── Remove saved trips ─────────────────────────────────────────────────────

-- Child tables first: they point at trips, and their policies use owns_trip.
drop table public.trip_stops;
drop table public.trip_waypoints;
drop function public.save_trip(text, jsonb);
drop function public.owns_trip(uuid);
drop table public.trips;


-- ─── Remove gas prices ──────────────────────────────────────────────────────

-- MapKit has no gas prices and we have no other source, so the setting did nothing.
alter table public.user_settings drop column show_gas_prices;


-- ─── saved_places ───────────────────────────────────────────────────────────

-- "This user saved this place." The place's details live once in the shared places table.
create table public.saved_places (
  user_id   uuid not null default auth.uid() references auth.users (id) on delete cascade,
  place_id  text not null references public.places (id),
  is_pinned boolean not null default false,
  saved_at  timestamptz not null default now(),
  primary key (user_id, place_id)
);

create index saved_places_place_id_idx on public.saved_places (place_id);

alter table public.saved_places enable row level security;

create policy "Users can read their own saved places"
  on public.saved_places for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Users can save places for themselves"
  on public.saved_places for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "Users can pin their own saved places"
  on public.saved_places for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "Users can remove their own saved places"
  on public.saved_places for delete to authenticated
  using (user_id = (select auth.uid()));


-- ─── save_place ─────────────────────────────────────────────────────────────

-- Adds the place to places if it's new, then saves it for the caller, in one call so a save
-- can't half-happen. Saving a place that's already saved does nothing.
-- Runs as the caller (security invoker), so the RLS policies above still apply.
--   place: {"id": "...", "name": "...", "category": "gas" | null,
--           "latitude": 0, "longitude": 0, "address": "..." | null}
create or replace function public.save_place(place jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  insert into public.places (id, name, category, latitude, longitude, address)
  select p.id, p.name, p.category, p.latitude, p.longitude, p.address
  from jsonb_to_record(place)
    as p (id text, name text, category text, latitude double precision,
          longitude double precision, address text)
  on conflict (id) do nothing;

  insert into public.saved_places (place_id) values (place ->> 'id')
  on conflict (user_id, place_id) do nothing;
end;
$$;


-- ─── API access ─────────────────────────────────────────────────────────────

-- After saving, only is_pinned can change. To save a different place, save that place.
grant select, insert, delete on public.saved_places to authenticated;
grant update (is_pinned)     on public.saved_places to authenticated;

revoke execute on function public.save_place(jsonb) from public, anon;
grant  execute on function public.save_place(jsonb) to authenticated;
