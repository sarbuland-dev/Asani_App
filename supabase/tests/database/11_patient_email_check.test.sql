-- D-88: patient_email_allowed says no to clinic and Super Admin logins, yes to everyone else, and works signed out.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(7);

insert into auth.users (id, email, aud, role, raw_app_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'clinic-login@asani.test', 'authenticated', 'authenticated', '{"role": "clinic", "clinic_id": "x"}'),
  ('00000000-0000-0000-0000-0000000000e2', 'boss@asani.test', 'authenticated', 'authenticated', '{"role": "superAdmin"}'),
  ('00000000-0000-0000-0000-0000000000e3', 'patient@asani.test', 'authenticated', 'authenticated', '{}');

set local role anon;   -- nobody is signed in yet
select is(public.patient_email_allowed('clinic-login@asani.test'), false, 'a clinic login cannot use the patient app');
select is(public.patient_email_allowed('boss@asani.test'), false, 'the Super Admin cannot either');
select is(public.patient_email_allowed('patient@asani.test'), true, 'an existing patient can');
select is(public.patient_email_allowed('new-person@asani.test'), true, 'a new email can');
select is(public.patient_email_allowed('  Clinic-Login@Asani.TEST '), false, 'capitals and spaces do not matter');
select is(public.patient_email_allowed(null), true, 'nothing typed is not a staff login (the format check refuses it first)');

reset role;
select is((select has_function_privilege('anon', 'public.patient_email_allowed(text)', 'execute')), true, 'anon may call it');

select * from finish();
rollback;
