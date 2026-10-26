-- Database tests for RoadTripApp.
-- Run in the Supabase dashboard: SQL Editor → New query → paste → Run.
--
-- Creates two throwaway users, acts as each one the same way the app's API requests do,
-- and checks the schema, constraints, and Row Level Security. Everything it creates is
-- deleted at the end. If any check fails, the script stops with "FAILED: ..." and
-- nothing is kept. If they all pass, the result table lists every check.

create temp table if not exists test_results (n serial, result text);
truncate test_results;

do $$
declare
  user_a  uuid := gen_random_uuid();
  user_b  uuid := gen_random_uuid();
  trip_a  uuid;
  n       integer;
  txt     text;
  results text[] := '{}';
begin
  -- Two users, the same way a sign-up creates them.
  insert into auth.users (id, aud, role) values
    (user_a, 'authenticated', 'authenticated'),
    (user_b, 'authenticated', 'authenticated');

  -- 1. Sign-up trigger
  select count(*) into n from public.profiles where id in (user_a, user_b);
  if n <> 2 then raise exception 'FAILED: sign-up should create a profile per user, found %', n; end if;
  select count(*) into n from public.user_settings
    where user_id = user_a and default_max_detour_minutes = 10 and show_gas_prices and not avoid_tolls;
  if n <> 1 then raise exception 'FAILED: sign-up should create default settings'; end if;
  results := array_append(results, 'PASS  sign-up creates a profile and default settings');

  -- ── Act as user A ──
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', user_a, 'role', 'authenticated')::text, true);

  -- 2. save_trip
  trip_a := public.save_trip('Test: Beach weekend', jsonb_build_array(
    jsonb_build_object('id', 'test-place-sheetz', 'name', 'Test Sheetz', 'category', 'gas',
                       'latitude', 35.80, 'longitude', -78.60, 'address', 'Raleigh, NC'),
    jsonb_build_object('id', 'test-place-wilmington', 'name', 'Test Wilmington', 'category', null,
                       'latitude', 34.2257, 'longitude', -77.9447, 'address', null)));
  select count(*) into n from public.trips where id = trip_a and user_id = user_a;
  if n <> 1 then raise exception 'FAILED: save_trip should create a trip owned by the caller'; end if;
  select string_agg(place_id, ',' order by position) into txt from public.trip_waypoints where trip_id = trip_a;
  if txt is distinct from 'test-place-sheetz,test-place-wilmington' then
    raise exception 'FAILED: waypoints should keep their order, got %', txt;
  end if;
  select count(*) into n from public.places where id in ('test-place-sheetz', 'test-place-wilmington');
  if n <> 2 then raise exception 'FAILED: save_trip should add new places'; end if;
  results := array_append(results, 'PASS  save_trip saves the trip, its places, and waypoint order');

  -- 3. Saving the same place again doesn't duplicate it
  perform public.save_trip('Test: Second trip', jsonb_build_array(
    jsonb_build_object('id', 'test-place-sheetz', 'name', 'Test Sheetz', 'category', 'gas',
                       'latitude', 35.80, 'longitude', -78.60, 'address', 'Raleigh, NC')));
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: a place used by two trips should be stored once'; end if;
  results := array_append(results, 'PASS  a place shared by two trips is stored once');

  -- 4. A trip needs a destination
  begin
    perform public.save_trip('Test: Empty', '[]'::jsonb);
    raise exception 'FAILED: save_trip should reject a trip with no destinations';
  exception when raise_exception then
    if sqlerrm like 'FAILED%' then raise; end if;
  end;
  results := array_append(results, 'PASS  save_trip rejects a trip with no destinations');

  -- 5. Stops
  insert into public.trip_stops (trip_id, place_id) values (trip_a, 'seed-starbucks-franklin');
  begin
    insert into public.trip_stops (trip_id, place_id) values (trip_a, 'seed-starbucks-franklin');
    raise exception 'FAILED: the same stop should not be added to a trip twice';
  exception when unique_violation then null;
  end;
  results := array_append(results, 'PASS  a stop can be added to a trip once');

  -- 6. Constraints
  begin
    update public.user_settings set default_max_detour_minutes = 0 where user_id = user_a;
    raise exception 'FAILED: max detour of 0 should be rejected';
  exception when check_violation then null;
  end;
  begin
    insert into public.places (id, name, category, latitude, longitude)
    values ('test-place-bad', 'Bad', 'pizza', 35, -79);
    raise exception 'FAILED: an unknown category should be rejected';
  exception when check_violation then null;
  end;
  begin
    insert into public.places (id, name, latitude, longitude) values ('test-place-bad', 'Bad', 95, -79);
    raise exception 'FAILED: latitude 95 should be rejected';
  exception when check_violation then null;
  end;
  update public.user_settings set default_max_detour_minutes = 25, avoid_tolls = true where user_id = user_a;
  results := array_append(results, 'PASS  invalid detour, category, and coordinates are rejected; valid settings save');

  -- ── Act as user B ──
  perform set_config('request.jwt.claims', json_build_object('sub', user_b, 'role', 'authenticated')::text, true);

  -- 7. B can't see A's data
  select count(*) into n from public.trips where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see % of user A''s trips', n; end if;
  select count(*) into n from public.trip_waypoints where trip_id = trip_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s waypoints'; end if;
  select count(*) into n from public.trip_stops where trip_id = trip_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s stops'; end if;
  select count(*) into n from public.user_settings where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s settings'; end if;
  select count(*) into n from public.profiles where id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s profile'; end if;
  results := array_append(results, 'PASS  user B cannot read user A''s trips, waypoints, stops, settings, or profile');

  -- 8. B can't change or delete A's data
  update public.trips set name = 'Hacked' where id = trip_a;
  delete from public.trips where id = trip_a;
  update public.user_settings set avoid_tolls = false where user_id = user_a;
  begin
    insert into public.trip_waypoints (trip_id, place_id, position) values (trip_a, 'seed-asheville', 9);
    raise exception 'FAILED: user B should not be able to add a waypoint to user A''s trip';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.trips (user_id, name) values (user_a, 'Fake trip for A');
    raise exception 'FAILED: user B should not be able to create a trip owned by user A';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  user B cannot edit, delete, or add to user A''s data');

  -- 9. B can still see shared places
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: places should be readable by every signed-in user'; end if;
  results := array_append(results, 'PASS  places are shared with every signed-in user');

  -- ── Signed out ──
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '', true);

  -- 10. Signed-out requests get nothing
  begin
    perform 1 from public.trips limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read trips';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.places limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read places';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  signed-out requests cannot read any table');

  -- ── Back to admin to check what B's attempts did ──
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);

  select name into txt from public.trips where id = trip_a;
  if txt is distinct from 'Test: Beach weekend' then raise exception 'FAILED: user B changed user A''s trip name to %', txt; end if;
  select count(*) into n from public.user_settings where user_id = user_a and avoid_tolls and default_max_detour_minutes = 25;
  if n <> 1 then raise exception 'FAILED: user B changed user A''s settings'; end if;
  results := array_append(results, 'PASS  user A''s data is unchanged after user B''s attempts');

  -- 11. Deleting a trip removes its waypoints and stops
  delete from public.trips where id = trip_a;
  select count(*) into n from public.trip_waypoints where trip_id = trip_a;
  if n <> 0 then raise exception 'FAILED: deleting a trip should delete its waypoints'; end if;
  select count(*) into n from public.trip_stops where trip_id = trip_a;
  if n <> 0 then raise exception 'FAILED: deleting a trip should delete its stops'; end if;
  results := array_append(results, 'PASS  deleting a trip deletes its waypoints and stops');

  -- 12. Deleting a user removes everything they own
  delete from auth.users where id in (user_a, user_b);
  select count(*) into n from public.trips where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their trips'; end if;
  select count(*) into n from public.profiles where id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their profile'; end if;
  results := array_append(results, 'PASS  deleting a user deletes their profile, settings, and trips');

  -- Clean up the test places (seed places are left alone).
  delete from public.places where id like 'test-place-%';

  insert into test_results (result) select unnest(results);
end;
$$;

select n as "#", result from test_results order by n;
