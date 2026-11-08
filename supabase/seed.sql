-- Sample places so the database has data before anyone uses the app.
-- Run after the migration: SQL Editor → New query → paste → Run. Safe to run more than once.
-- Saved places aren't seeded because they belong to a signed-in user; the test scripts create those.

insert into public.places (id, name, category, latitude, longitude, address) values
  ('seed-shell-east-franklin',  'Shell – East Franklin',   'gas',      35.9245, -79.0400, 'E Franklin St, Chapel Hill, NC'),
  ('seed-time-out',             'Time-Out',                'fastFood', 35.9128, -79.0560, '201 E Franklin St, Chapel Hill, NC'),
  ('seed-starbucks-franklin',   'Starbucks – Franklin St', 'coffee',   35.9135, -79.0548, '150 E Franklin St, Chapel Hill, NC'),
  ('seed-chick-fil-a-eastgate', 'Chick-fil-A – Eastgate',  'fastFood', 35.9330, -79.0300, 'Eastgate Crossing, Chapel Hill, NC'),
  ('seed-wilmington',           'Wilmington',              null,       34.2257, -77.9447, 'Wilmington, NC'),
  ('seed-asheville',            'Asheville',               null,       35.5951, -82.5515, 'Asheville, NC')
on conflict (id) do nothing;
