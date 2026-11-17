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
  user_a     uuid := gen_random_uuid();
  user_b     uuid := gen_random_uuid();
  sheetz     jsonb := jsonb_build_object('id', 'test-place-sheetz', 'name', 'Test Sheetz', 'category', 'gas',
                                         'latitude', 35.80, 'longitude', -78.60, 'address', 'Raleigh, NC');
  beach      jsonb := jsonb_build_object('id', 'test-place-beach', 'name', 'Test Wrightsville Beach', 'category', null,
                                         'latitude', 34.2085, 'longitude', -77.7964, 'address', null);
  restaurant jsonb := jsonb_build_object('id', 'test-place-restaurant', 'name', 'Test Restaurant', 'category', 'restaurant',
                                         'latitude', 35.91, 'longitude', -79.05, 'address', 'Chapel Hill, NC');
  visit_time timestamptz := '2026-11-01 12:00:00+00';
  bad        jsonb;
  flag       boolean;
  n          integer;
  results    text[] := '{}';
begin
  -- Two users, the same way a sign-up creates them.
  insert into auth.users (id, aud, role) values
    (user_a, 'authenticated', 'authenticated'),
    (user_b, 'authenticated', 'authenticated');

  -- 1. Sign-up trigger
  select count(*) into n from public.profiles where id in (user_a, user_b);
  if n <> 2 then raise exception 'FAILED: sign-up should create a profile per user, found %', n; end if;
  select count(*) into n from public.user_settings
    where user_id = user_a and default_max_detour_minutes = 10 and not avoid_tolls
      and favorites = '{}' and avoid = '{}';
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

  -- 6. Restaurant is a category of its own
  insert into public.places (id, name, category, latitude, longitude)
    values ('test-place-diner', 'Test Diner', 'restaurant', 35.90, -79.05);
  results := array_append(results, 'PASS  restaurant is an allowed category (pizza is still rejected in step 5)');

  -- 7. Favorites and avoid save, up to 20 words of up to 50 characters
  update public.user_settings set favorites = (select array_agg('Word ' || i) from generate_series(1, 20) as i)
    where user_id = user_a;
  update public.user_settings set favorites = array[repeat('x', 50)] where user_id = user_a;
  update public.user_settings
    set favorites = array['BBQ', 'Thai', 'Chick-fil-A'], avoid = array['Sushi'] where user_id = user_a;
  select count(*) into n from public.user_settings
    where user_id = user_a and favorites = array['BBQ', 'Thai', 'Chick-fil-A'] and avoid = array['Sushi'];
  if n <> 1 then raise exception 'FAILED: user A should be able to save favorites and avoid'; end if;
  results := array_append(results, 'PASS  favorites and avoid save, up to 20 words of up to 50 characters');

  -- 8. Bad lists are rejected
  for bad in select value from jsonb_array_elements(jsonb_build_array(
      jsonb_build_array(''), jsonb_build_array('   '), jsonb_build_array(' BBQ'), jsonb_build_array('BBQ '),
      jsonb_build_array(repeat('x', 51)), jsonb_build_array(null), jsonb_build_array('BBQ', 'bbq'),
      jsonb_build_array('sushi'),                                         -- already in avoid, ignoring case
      (select jsonb_agg('Word ' || i) from generate_series(1, 21) as i)))
  loop
    begin
      update public.user_settings set favorites = array(select jsonb_array_elements_text(bad)) where user_id = user_a;
      raise exception 'FAILED: favorites % should be rejected', bad;
    exception when check_violation then null;
    end;
  end loop;
  begin
    update public.user_settings set avoid = (select array_agg('Word ' || i) from generate_series(1, 21) as i)
      where user_id = user_a;
    raise exception 'FAILED: 21 avoid words should be rejected';
  exception when check_violation then null;
  end;
  begin
    update public.user_settings set avoid = array['Sushi', ''] where user_id = user_a;
    raise exception 'FAILED: an empty avoid word should be rejected';
  exception when check_violation then null;
  end;
  results := array_append(results, 'PASS  lists over 20, blank, padded, too long, null, repeated, or in both lists are rejected');

  -- 9. record_visit adds the place if it's new and records the visit, with no thumbs yet
  perform public.record_visit(restaurant);
  perform public.record_visit(sheetz, null, visit_time);
  select count(*) into n from public.place_feedback where user_id = user_a and liked is null;
  if n <> 2 then raise exception 'FAILED: record_visit should record 2 visits with no thumbs, found %', n; end if;
  select count(*) into n from public.places where id = 'test-place-restaurant' and category = 'restaurant';
  if n <> 1 then raise exception 'FAILED: record_visit should add a new place'; end if;
  select count(*) into n from public.place_feedback where place_id = 'test-place-sheetz' and visited_at = visit_time;
  if n <> 1 then raise exception 'FAILED: record_visit should keep the visit time it''s given'; end if;
  results := array_append(results, 'PASS  record_visit adds the place and records a visit with no thumbs');

  -- 10. Recording again sets the thumbs (up, down, or none) and keeps one row
  perform public.record_visit(sheetz, true, visit_time);
  select liked into flag from public.place_feedback where user_id = user_a and place_id = 'test-place-sheetz';
  if flag is distinct from true then raise exception 'FAILED: liked should be true, got %', flag; end if;
  perform public.record_visit(sheetz, false, visit_time);
  select liked into flag from public.place_feedback where user_id = user_a and place_id = 'test-place-sheetz';
  if flag is distinct from false then raise exception 'FAILED: liked should be false, got %', flag; end if;
  perform public.record_visit(sheetz, null, visit_time);
  select liked into flag from public.place_feedback where user_id = user_a and place_id = 'test-place-sheetz';
  if flag is not null then raise exception 'FAILED: liked should be back to null, got %', flag; end if;
  select count(*) into n from public.place_feedback where user_id = user_a;
  if n <> 2 then raise exception 'FAILED: recording again should keep one row per place, found %', n; end if;
  perform public.record_visit(sheetz, true, visit_time);
  results := array_append(results, 'PASS  liked can be true, false, or null, with one row per place');

  -- 11. A visit's thumbs and time can change directly, but not who or which place it's for
  update public.place_feedback set liked = false, visited_at = visit_time where place_id = 'test-place-restaurant';
  select count(*) into n from public.place_feedback
    where user_id = user_a and place_id = 'test-place-restaurant' and liked = false and visited_at = visit_time;
  if n <> 1 then raise exception 'FAILED: user A should be able to change a visit''s thumbs and time'; end if;
  begin
    update public.place_feedback set place_id = 'seed-asheville' where place_id = 'test-place-restaurant';
    raise exception 'FAILED: a visit should not be changeable to a different place';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.place_feedback set user_id = user_b where place_id = 'test-place-restaurant';
    raise exception 'FAILED: a visit should not be changeable to a different user';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  a visit''s thumbs and time can change, and nothing else about it can');

  -- ── Act as user B ──
  perform set_config('request.jwt.claims', json_build_object('sub', user_b, 'role', 'authenticated')::text, true);

  -- 12. B can't see A's data
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see % of user A''s saved places', n; end if;
  select count(*) into n from public.place_feedback where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see % of user A''s visits', n; end if;
  select count(*) into n from public.user_settings where user_id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s settings'; end if;
  select count(*) into n from public.profiles where id = user_a;
  if n <> 0 then raise exception 'FAILED: user B can see user A''s profile'; end if;
  results := array_append(results, 'PASS  user B cannot read user A''s saved places, visits, settings, or profile');

  -- 13. B can't change A's data (checked in step 16, since B can't see the result)
  update public.saved_places set is_pinned = false where user_id = user_a;
  delete from public.saved_places where user_id = user_a;
  update public.place_feedback set liked = null where user_id = user_a;
  delete from public.place_feedback where user_id = user_a;
  update public.user_settings set avoid_tolls = false, favorites = '{}' where user_id = user_a;
  begin
    insert into public.saved_places (user_id, place_id) values (user_a, 'seed-asheville');
    raise exception 'FAILED: user B should not be able to save a place for user A';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.place_feedback (user_id, place_id) values (user_a, 'seed-asheville');
    raise exception 'FAILED: user B should not be able to record a visit for user A';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  user B cannot change user A''s saved places, visits, or settings, or add to them');

  -- 14. Places are shared, and each user has their own thumbs
  perform public.save_place(sheetz);
  perform public.record_visit(sheetz, false);
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: a place used by two users should be stored once, found %', n; end if;
  select count(*) into n from public.saved_places where user_id = user_b;
  if n <> 1 then raise exception 'FAILED: user B should have 1 saved place, found %', n; end if;
  select count(*) into n from public.place_feedback where user_id = user_b and place_id = 'test-place-sheetz' and not liked;
  if n <> 1 then raise exception 'FAILED: user B should have their own visit with a thumbs down'; end if;
  results := array_append(results, 'PASS  a place saved or visited by two users is stored once, and each has their own thumbs');

  -- ── Signed out ──
  perform set_config('role', 'anon', true);
  perform set_config('request.jwt.claims', '', true);

  -- 15. Signed-out requests get nothing
  begin
    perform 1 from public.saved_places limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read saved places';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.place_feedback limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read visits';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.places limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read places';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.user_settings limit 1;
    raise exception 'FAILED: signed-out requests should not be able to read settings';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.save_place(sheetz);
    raise exception 'FAILED: signed-out requests should not be able to save a place';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_visit(sheetz);
    raise exception 'FAILED: signed-out requests should not be able to record a visit';
  exception when insufficient_privilege then null;
  end;
  results := array_append(results, 'PASS  signed-out requests cannot read saved places, visits, places, or settings, or write any');

  -- ── Back to admin to check what B's attempts did ──
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);

  -- 16. A's data is unchanged
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 2 then raise exception 'FAILED: user B removed user A''s saved places, % left', n; end if;
  select count(*) into n from public.saved_places where user_id = user_a and is_pinned;
  if n <> 1 then raise exception 'FAILED: user B unpinned user A''s saved place'; end if;
  select count(*) into n from public.place_feedback where user_id = user_a;
  if n <> 2 then raise exception 'FAILED: user B removed user A''s visits, % left', n; end if;
  select count(*) into n from public.place_feedback where user_id = user_a and place_id = 'test-place-sheetz' and liked;
  if n <> 1 then raise exception 'FAILED: user B changed user A''s thumbs'; end if;
  select count(*) into n from public.user_settings
    where user_id = user_a and avoid_tolls and default_max_detour_minutes = 25
      and favorites = array['BBQ', 'Thai', 'Chick-fil-A'];
  if n <> 1 then raise exception 'FAILED: user B changed user A''s settings'; end if;
  results := array_append(results, 'PASS  user A''s data is unchanged after user B''s attempts');

  -- 17. Removing a saved place or a visit (as user A, like the app) keeps the place and B's rows
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', user_a, 'role', 'authenticated')::text, true);
  delete from public.saved_places where place_id = 'test-place-sheetz';
  delete from public.place_feedback where place_id = 'test-place-sheetz';
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n from public.saved_places where user_id = user_a;
  if n <> 1 then raise exception 'FAILED: user A should have 1 saved place left, found %', n; end if;
  select count(*) into n from public.place_feedback where user_id = user_a;
  if n <> 1 then raise exception 'FAILED: user A should have 1 visit left, found %', n; end if;
  select count(*) into n from public.saved_places where user_id = user_b and place_id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: user A removing a place should not remove user B''s save of it'; end if;
  select count(*) into n from public.place_feedback where user_id = user_b and place_id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: user A removing a visit should not remove user B''s visit'; end if;
  select count(*) into n from public.places where id = 'test-place-sheetz';
  if n <> 1 then raise exception 'FAILED: removing a saved place or visit should keep the place'; end if;
  results := array_append(results, 'PASS  removing a saved place or visit keeps the place and other users'' rows');

  -- 18. Deleting a user removes everything they own
  delete from auth.users where id in (user_a, user_b);
  select count(*) into n from public.saved_places where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their saved places'; end if;
  select count(*) into n from public.place_feedback where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their visits'; end if;
  select count(*) into n from public.profiles where id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their profile'; end if;
  select count(*) into n from public.user_settings where user_id in (user_a, user_b);
  if n <> 0 then raise exception 'FAILED: deleting a user should delete their settings'; end if;
  results := array_append(results, 'PASS  deleting a user deletes their profile, settings, saved places, and visits');

  -- 19. The gas prices setting is gone (it may have outlived the saved places migration)
  select count(*) into n from information_schema.columns
    where table_schema = 'public' and table_name = 'user_settings' and column_name = 'show_gas_prices';
  if n <> 0 then raise exception 'FAILED: user_settings still has show_gas_prices'; end if;
  results := array_append(results, 'PASS  user_settings no longer has show_gas_prices');

  -- Clean up the test places (seed places are left alone).
  delete from public.places where id like 'test-place-%';

  insert into test_results (result) select unnest(results);
end;
$$;

select n as "#", result from test_results order by n;
