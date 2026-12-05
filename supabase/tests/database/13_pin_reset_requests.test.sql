-- D-90: a clinic asks for a manager PIN reset; the Super Admin's Reset PIN answers it.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-12-05 07:00:00+00';

select plan(9);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000008c1', 'pin-clinic@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000008ad', 'pin-admin@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000008a1', 'pin-patient@asani.test', 'authenticated', 'authenticated');
insert into public.admin_users (id, email, name) values ('00000000-0000-0000-0000-0000000008ad', 'pin-admin@asani.test', 'Sarbuland');
insert into public.clinics (id, name, city, status, lat, lng) values ('p_c1', 'Pin Clinic', 'Lahore', 'active', 31.5, 74.3);
insert into public.clinic_billing (clinic_id, plan, monthly_fee, billing_day) values ('p_c1', 'basic', 3000, 1);
insert into public.clinic_accounts (id, email, clinic_id, name, status) values
  ('00000000-0000-0000-0000-0000000008c1', 'pin-clinic@asani.test', 'p_c1', 'Manager', 'active');

-- a patient cannot ask
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000008a1", "role": "authenticated", "app_metadata": {}}';
select throws_ok($$ select clinic_request_pin_reset() $$, 'P0001', 'permission-denied', 'a patient cannot ask for a PIN reset');

-- the clinic: no PIN yet, nothing to reset
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000008c1", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "p_c1"}}';
select throws_ok($$ select clinic_request_pin_reset() $$, 'P0001', 'no-pin', 'no PIN set: nothing to reset');
select is((clinic_set_pin('1234')) ->> 'ok', 'true', 'manager PIN set');
select is((clinic_request_pin_reset()) ->> 'ok', 'true', 'the clinic asks for a reset');
select ok((select pin_reset_requested_at is not null from clinic_accounts), 'the request is recorded');
select is((clinic_request_pin_reset()) ->> 'again', 'true', 'asking again within 5 minutes changes nothing');

-- the Super Admin sees it in Activity and answers with Reset PIN
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000008ad", "role": "authenticated", "app_metadata": {"role": "superAdmin"}}';
select is((select count(*)::int from activity_logs where clinic_id = 'p_c1' and action = 'asked to reset the manager PIN'), 1, 'one entry in Activity');
select is((admin_reset_clinic_pin('p_c1')) ->> 'ok', 'true', 'Reset PIN');
select results_eq($$ select pin_reset_requested_at is null, pin_set from clinic_accounts where clinic_id = 'p_c1' $$,
                  $$ values (true, false) $$, 'the request is answered and the clinic can set a new PIN');

select * from finish();
rollback;
