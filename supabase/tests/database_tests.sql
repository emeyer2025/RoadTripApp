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
  sheetz  jsonb := jsonb_build_object('id', 'test-place-sheetz', 'name', 'Test Sheetz', 'category', 'gas',
                                      'latitude', 35.80, 'longitude', -78.60, 'address', 'Raleigh, NC');
  beach   jsonb := jsonb_build_object('id', 'test-place-beach', 'name', 'Test Wrightsville Beach', 'category', null,
                                      'latitude', 34.2085, 'longitude', -77.7964, 'address', null);
  n       integer;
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

  -- 2. save_place
  perform public.save_place(sheetz);
  perform public.save_place(beach);
  select count(*) into n from public.saved_places where user_id = user_a and not is_pinned;
  if n <> 2 then raise exception 'FAILED: save_place should save 2 unpinned places for the caller, found %', n; end if;
  select count(*) into n from public.places where id in ('test-place-sheetz', 'test-place-beach');
  if n <> 2 then raise exception 'FAILED: save_place should add new places'; end if;
  results := array_append(results, 'PASS  save_place adds the place and saves it for the caller');

  -- 3. Saving again changes nothing
  perform public.save_place(sheetz);
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 2 then raise exception 'FAILED: saving a place twice should keep one row, found % rows', n; end if;
  results := array_append(results, 'PASS  saving the same place twice keeps one row');

  -- 4. Pinning
  update public.saved_places set is_pinned = true where place_id = 'test-place-sheetz';
  select count(*) into n from public.saved_places where user_id = user_a and is_pinned;
  if n <> 1 then raise exception 'FAILED: user A should be able to pin a saved place'; end if;
  begin
    update public.saved_places set place_id = 'seed-asheville' where place_id = 'test-place-sheetz';
    raise exception 'FAILED: a saved place should not be changeable to a different place';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  a saved place can be pinned, and nothing else about it can change');

  -- 5. Constraints
  begin
    update public.user_settings set default_max_detour_minutes = 0 where user_id = user_a;
    raise exception 'FAILED: max detour of 0 should be rejected';
  exception when check_violation then null;
  end;
  begin
    perform public.save_place(sheetz || '{"id": "test-place-bad", "category": "pizza"}');
    raise exception 'FAILED: an unknown category should be rejected';
  exception when check_violation then null;
  end;
  begin
    perform public.save_place(sheetz || '{"id": "test-place-bad", "latitude": 95}');
    raise exception 'FAILED: latitude 95 should be rejected';
  exception when check_violation then null;
  end;
  update public.user_settings set default_max_detour_minutes = 25, avoid_tolls = true where user_id = user_a;
  results := array_append(results, 'PASS  invalid detour, category, and coordinates are rejected; valid settings save');

  -- ── Act as user B ──
  perform set_config('request.jwt.claims', json_build_object('sub', user_b, 'role', 'authenticated')::text, true);

  -- 6. B can't see A's data
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see % of user A''s saved places', n; end if;
  select count(*) into n from public.user_settings where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s settings'; end if;
  select count(*) into n from public.profiles where id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s profile'; end if;
  results := array_append(results, 'PASS  user B cannot read user A''s saved places, settings, or profile');

  -- 7. B can't change A's data (checked in step 10, since B can't see the result)
  update public.saved_places set is_pinned = false where user_id = user_a;
  delete from public.saved_places where user_id = user_a;
  update public.user_settings set avoid_tolls = false where user_id = user_a;
  begin
    insert into public.saved_places (user_id, place_id) values (user_a, 'seed-asheville');
    raise exception 'FAILED: user B should not be able to save a place for user A';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  user B cannot pin, remove, or add to user A''s saved places, or change their settings');

  -- 8. Places are shared
  perform public.save_place(sheetz);
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: a place saved by two users should be stored once, found %', n; end if;
  select count(*) into n from public.saved_places where user_id = user_b;
  if n <> 1 then raise exception 'FAILED: user B should have 1 saved place, found %', n; end if;
  results := array_append(results, 'PASS  a place saved by two users is stored once');

  -- ── Signed out ──
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '', true);

  -- 9. Signed-out requests get nothing
  begin
    perform 1 from public.saved_places limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read saved places';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.places limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read places';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.save_place(sheetz);
    raise exception 'FAILED: signed-out requests should not be able to save a place';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  signed-out requests cannot read saved places or places, or save a place');

  -- ── Back to admin to check what B's attempts did ──
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);

  -- 10. A's data is unchanged
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 2 then raise exception 'FAILED: user B removed user A''s saved places, % left', n; end if;
  select count(*) into n from public.saved_places where user_id = user_a and is_pinned;
  if n <> 1 then raise exception 'FAILED: user B unpinned user A''s saved place'; end if;
  select count(*) into n from public.user_settings where user_id = user_a and avoid_tolls and default_max_detour_minutes = 25;
  if n <> 1 then raise exception 'FAILED: user B changed user A''s settings'; end if;
  results := array_append(results, 'PASS  user A''s data is unchanged after user B''s attempts');

  -- 11. Removing a saved place (as user A, like the app) keeps the place and B's save of it
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', user_a, 'role', 'authenticated')::text, true);
  delete from public.saved_places where place_id = 'test-place-sheetz';
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 1 then raise exception 'FAILED: user A should have 1 saved place left, found %', n; end if;
  select count(*) into n from public.saved_places where user_id = user_b and place_id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: user A removing a place should not remove user B''s save of it'; end if;
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: removing a saved place should keep the place'; end if;
  results := array_append(results, 'PASS  removing a saved place keeps the place and other users'' saves');

  -- 12. Deleting a user removes everything they own
  delete from auth.users where id in (user_a, user_b);
  select count(*) into n from public.saved_places where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their saved places'; end if;
  select count(*) into n from public.profiles where id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their profile'; end if;
  select count(*) into n from public.user_settings where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their settings'; end if;
  results := array_append(results, 'PASS  deleting a user deletes their profile, settings, and saved places');

  -- Clean up the test places (seed places are left alone).
  delete from public.places where id like 'test-place-%';

  insert into test_results (result) select unnest(results);
end;
$$;

select n as "#", result from test_results order by n;
