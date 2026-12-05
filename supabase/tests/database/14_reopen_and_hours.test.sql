-- D-92: Reopen session (undo End) and clinic opening hours.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-11-24 07:00:00+00';

select plan(16);

insert into auth.users (id, email, aud, role) values ('00000000-0000-0000-0000-0000000008c1', 'reopen-clinic@asani.test', 'authenticated', 'authenticated');
insert into public.clinics (id, name, city, status, lat, lng) values ('r_c1', 'Reopen Clinic', 'Lahore', 'active', 31.5, 74.3);
insert into public.clinic_billing (clinic_id, plan, monthly_fee, billing_day) values ('r_c1', 'basic', 3000, 1);
insert into public.clinic_accounts (id, email, clinic_id, name, status) values ('00000000-0000-0000-0000-0000000008c1', 'reopen-clinic@asani.test', 'r_c1', 'Manager', 'active');
insert into public.doctors (id, clinic_id, name, name_key, speciality, city, token_prefix, schedule) values
  ('r_d1', 'r_c1', 'Dr. Reopen', 'reopen', 'heart', 'Lahore', 'A', '{"tue": {"start": "08:00", "end": "23:00"}}');

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000008c1", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "r_c1"}}';

select clinic_create_walk_in('r_d1', null, null, '{"phone": "0300 1230081", "name": "One", "gender": "male", "relation": "self", "age": 40}');
select clinic_create_walk_in('r_d1', null, null, '{"phone": "0300 1230082", "name": "Two", "gender": "male", "relation": "self", "age": 41}');
select clinic_create_walk_in('r_d1', null, null, '{"phone": "0300 1230083", "name": "Three", "gender": "male", "relation": "self", "age": 42}');

-- walk-ins arrive at once; make them 'booked' (as online bookings are) so that End has someone to mark No-show
reset role;
update tokens set status = 'booked' where doctor_id = 'r_d1';
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000008c1", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "r_c1"}}';

-- ---------------------------------------------------------------- reopen
select throws_ok($$ select queue_action('reopen', 'r_d1') $$, 'P0001', 'bad-status', 'a session that has not ended cannot be reopened');
select queue_action('start', 'r_d1');
-- the receptionist marks number 3 as No-show herself
select queue_action('noShow', p_token_id => (select id from tokens where doctor_id = 'r_d1' and number = 3));
select queue_action('end', 'r_d1');
select is((select session_status from queue_days where doctor_id = 'r_d1'), 'ended', 'session ended');
select is((select count(*)::int from tokens where doctor_id = 'r_d1' and status = 'noShow'), 3, 'all three are No-show now');

select lives_ok($$ select queue_action('reopen', 'r_d1') $$, 'the session is reopened');
select is((select session_status from queue_days where doctor_id = 'r_d1'), 'running', 'the session runs again');
select is((select string_agg(status, ',' order by number) from tokens where doctor_id = 'r_d1'), 'booked,booked,noShow',
          'the two that End marked are back; the one marked by hand stays No-show');
select is((select history -> (jsonb_array_length(history) - 1) ->> 'action' from tokens where doctor_id = 'r_d1' and number = 1),
          'Back in queue (session reopened)', 'the history says so');
select throws_ok($$ select queue_action('reopen', 'r_d1') $$, 'P0001', 'bad-status', 'a running session cannot be reopened');
select throws_ok($$ select queue_action('reopen', 'nobody') $$, 'P0001', 'not-found', 'unknown doctor');

-- ---------------------------------------------------------------- opening hours
select is((select hours from clinics where id = 'r_c1'), '{}'::jsonb, 'a new clinic has no hours yet');
select lives_ok($$ select update_clinic_settings('Addr', 'Area', '042', 'a5', 31.5, 74.3,
                     '{"mon": {"start": "09:00", "end": "21:00"}, "sun": null}'::jsonb) $$, 'hours are saved');
select is((select hours -> 'mon' ->> 'end' from clinics where id = 'r_c1'), '21:00', 'Monday closes at 21:00');
select throws_ok($$ select update_clinic_settings('Addr', 'Area', '042', 'a5', 31.5, 74.3,
                     '{"mon": {"start": "21:00", "end": "09:00"}}'::jsonb) $$, 'P0001', 'invalid-argument', 'closing before opening is refused');
select throws_ok($$ select update_clinic_settings('Addr', 'Area', '042', 'a5', 31.5, 74.3,
                     '{"funday": {"start": "09:00", "end": "10:00"}}'::jsonb) $$, 'P0001', 'invalid-argument', 'unknown day is refused');
select lives_ok($$ select update_clinic_settings('Addr2', 'Area', '042', 'a5', 31.5, 74.3) $$, 'saving without hours keeps them');
select is((select hours -> 'mon' ->> 'start' from clinics where id = 'r_c1'), '09:00', 'the hours are still there');

select * from finish();
rollback;
