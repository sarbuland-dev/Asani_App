-- D-89: a follow-up note may hold several suggestions: up to 80 characters (was 40).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-11-24 07:00:00+00';

select plan(4);

insert into auth.users (id, email, aud, role) values ('00000000-0000-0000-0000-0000000007c1', 'note-clinic@asani.test', 'authenticated', 'authenticated');
insert into public.clinics (id, name, city, status, lat, lng) values ('n_c1', 'Note Clinic', 'Lahore', 'active', 31.5, 74.3);
insert into public.clinic_billing (clinic_id, plan, monthly_fee, billing_day) values ('n_c1', 'basic', 3000, 1);
insert into public.clinic_accounts (id, email, clinic_id, name, status) values ('00000000-0000-0000-0000-0000000007c1', 'note-clinic@asani.test', 'n_c1', 'Manager', 'active');
insert into public.doctors (id, clinic_id, name, name_key, speciality, city, token_prefix, schedule) values
  ('n_d1', 'n_c1', 'Dr. Note', 'note', 'heart', 'Lahore', 'A', '{"tue": {"start": "08:00", "end": "23:00"}}');

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000007c1", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "n_c1"}}';
select clinic_create_walk_in('n_d1', null, null, '{"phone": "0300 1230077", "name": "Note Patient", "gender": "male", "relation": "self", "age": 40}');

select lives_ok($$ select set_follow_up((select id from tokens where doctor_id = 'n_d1' and number = 1), '2026-12-01',
                   'Review, BP check, Sugar test, Bring reports') $$, 'four suggestions together');
select is((select note from follow_ups), 'Review, BP check, Sugar test, Bring reports', 'the whole note is kept (43 characters)');
select lives_ok($$ select set_follow_up((select id from tokens where doctor_id = 'n_d1' and number = 1), '2026-12-02', repeat('x', 120)) $$, 'a long note is accepted');
select is((select char_length(note) from follow_ups), 80, 'but cut at 80 characters');

select * from finish();
rollback;
