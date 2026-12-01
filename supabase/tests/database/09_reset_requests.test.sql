-- D-82: a clinic's "Forgot password?" is seen by the Super Admin, and so is the new password. Rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-11-24 07:00:00+00';

select plan(12);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000009c1', 'asks@asani.test', 'authenticated', 'authenticated');
insert into public.clinics (id, name, city, status, lat, lng) values ('k_ask', 'Asking Clinic', 'Lahore', 'active', 31.5, 74.3);
insert into public.clinic_accounts (id, email, clinic_id, name, status, password_set_at) values
  ('00000000-0000-0000-0000-0000000009c1', 'asks@asani.test', 'k_ask', 'Manager', 'active', '2026-11-01 07:00:00+00');

-- "Forgot password?" is pressed while signed out.
set local role anon;
select lives_ok($$ select public.clinic_reset_requested('  Asks@Asani.Test ') $$, 'a signed-out clinic can ask');
select lives_ok($$ select public.clinic_reset_requested('nobody@asani.test') $$, 'an unknown address answers the same');
select lives_ok($$ select public.clinic_reset_requested('asks@asani.test') $$, 'asking again at once');
reset role;
select is((select reset_requested_at from public.clinic_accounts where clinic_id = 'k_ask'), timestamptz '2026-11-24 07:00:00+00',
  'the request is recorded');
select is((select count(*)::int from public.activity_logs where clinic_id = 'k_ask' and action = 'asked for a password reset'), 1,
  'once, not once per press');
select is((select actor ->> 'role' from public.activity_logs where clinic_id = 'k_ask'), 'clinic', 'as the clinic');

set local asani.test_now = '2026-11-24 07:10:00+00';
set local role anon;
select public.clinic_reset_requested('asks@asani.test');
reset role;
select is((select count(*)::int from public.activity_logs where clinic_id = 'k_ask' and action = 'asked for a password reset'), 2,
  'later it counts again');

set local asani.test_now = '2026-11-24 07:20:00+00';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000009c1","role":"authenticated","app_metadata":{"role":"clinic","clinic_id":"k_ask"}}';
select lives_ok($$ select public.clinic_password_saved() $$, 'the clinic saves a new password');
reset role;
select is((select count(*)::int from public.activity_logs where clinic_id = 'k_ask' and action = 'set a new password'), 1, 'and it is seen');
select ok((select password_set_at > reset_requested_at from public.clinic_accounts where clinic_id = 'k_ask'), 'the request is answered');
select ok(has_function_privilege('anon', 'public.clinic_reset_requested(text)', 'execute'), 'signed out may ask');
select ok(not has_function_privilege('anon', 'public.clinic_password_saved()', 'execute'), 'but cannot report a password');

select * from finish();
rollback;
