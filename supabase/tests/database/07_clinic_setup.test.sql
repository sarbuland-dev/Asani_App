-- D-76: a new clinic is 'pending' until the Super Admin presses "Create clinic" (only once it has a password);
-- the Super Admin can correct a clinic, including its login. Rolled back at the end. Clock: 12:00 PKT Tue 2026-11-24.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-11-24 07:00:00+00';

select plan(35);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000007ad', 'pgtap-admin@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000007c1', 'new-clinic@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000007c2', 'right-email@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000007a1', 'patient7@asani.test', 'authenticated', 'authenticated');
insert into public.admin_users (id, email, name) values ('00000000-0000-0000-0000-0000000007ad', 'pgtap-admin@asani.test', 'Admin');
insert into public.billing_settings (id) values ('billing') on conflict (id) do nothing;

create temp table made (id text) on commit drop;
insert into made
select public.svc_create_clinic(jsonb_build_object(
    'name', 'Setup Clinic', 'area', 'Gulberg', 'city', 'Lahore', 'address', 'MM Alam Road', 'phone', '042-1', 'lat', 31.5, 'lng', 74.3,
    'printFormat', 'a5', 'ownerName', 'Owner One', 'ownerPhone', '+923001234567', 'email', 'new-clinic@asani.test',
    'pilotDays', 30, 'planAfterPilot', 'basic', 'monthlyFee', 3000, 'billingDay', 1),
  '00000000-0000-0000-0000-0000000007ad') ->> 'clinicId';
grant select on made to authenticated;
select public.svc_attach_clinic_login((select id from made), '00000000-0000-0000-0000-0000000007c1', 'new-clinic@asani.test', 'Owner One',
  '00000000-0000-0000-0000-0000000007ad');

select is((select status from public.clinics where id = (select id from made)), 'pending', 'a new clinic waits');
select ok((select pilot_ends_at is null and pilot_days = 30 from public.clinic_billing where clinic_id = (select id from made)),
  'the pilot has not started');
select private.billing_jobs();
select is((select count(*)::int from public.invoices where clinic_id = (select id from made)), 0, 'a pending clinic is not billed');
select is((select status from public.clinics where id = (select id from made)), 'pending', 'the billing job leaves it waiting');

-- ---------------------------------------------------------------- who can see it
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated","app_metadata":{}}';
select is((select count(*)::int from public.clinics where id = (select id from made)), 0, 'a patient cannot see a pending clinic');
select throws_ok($$ select public.admin_activate_clinic((select id from made)) $$, 'P0001', 'permission-denied', 'a patient cannot open it');
select throws_ok($$ select public.admin_update_clinic((select id from made), '{}'::jsonb) $$, 'P0001', 'permission-denied', 'nor edit it');

select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000007c1', 'role', 'authenticated',
  'app_metadata', json_build_object('role', 'clinic', 'clinic_id', (select id from made)))::text, true);
select is((select count(*)::int from public.clinics where id = (select id from made)), 1, 'the clinic sees itself (waiting screen)');
select throws_ok($$ select public.update_clinic_settings(null, null, '042-2', null, null, null) $$,
  'P0001', 'not-ready', 'it cannot change anything yet');

-- ---------------------------------------------------------------- Create clinic needs a password
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007ad","role":"authenticated","app_metadata":{"role":"superAdmin"}}';
select is((public.admin_clinic_setup((select id from made)) ->> 'passwordSet'), 'false', 'no password yet');
select throws_ok($$ select public.admin_activate_clinic((select id from made)) $$, 'P0001', 'password-not-set', 'Create clinic is refused');
select throws_ok($$ select public.admin_set_clinic_status((select id from made), 'active') $$, 'P0001', 'not-ready',
  'and no other button opens it');

reset role;
update auth.users set encrypted_password = 'x-test-hash', email_confirmed_at = now() where id = '00000000-0000-0000-0000-0000000007c1';
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007ad","role":"authenticated","app_metadata":{"role":"superAdmin"}}';
-- D-79: opening the link gives the login a throw-away password. That is not "set".
select is((public.admin_clinic_setup((select id from made)) ->> 'linkOpened'), 'true', 'the opened link is seen');
select is((public.admin_clinic_setup((select id from made)) ->> 'passwordSet'), 'false', 'an opened link is not a chosen password');
select throws_ok($$ select public.admin_activate_clinic((select id from made)) $$, 'P0001', 'password-not-set',
  'Create clinic still waits');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated","app_metadata":{}}';
select throws_ok($$ select public.clinic_password_saved() $$, 'P0001', 'permission-denied', 'a patient cannot report it');
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000007c1', 'role', 'authenticated',
  'app_metadata', json_build_object('role', 'clinic', 'clinic_id', (select id from made)))::text, true);
select public.clinic_password_saved();

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007ad","role":"authenticated","app_metadata":{"role":"superAdmin"}}';
select is((public.admin_clinic_setup((select id from made)) ->> 'passwordSet'), 'true', 'the saved password is seen');
select lives_ok($$ select public.admin_activate_clinic((select id from made)) $$, 'Create clinic works');
select is((select status from public.clinics where id = (select id from made)), 'pilot', 'the clinic is open');
select is((select pilot_ends_at::date from public.clinic_billing where clinic_id = (select id from made)), date '2026-12-24',
  'the pilot starts now');
select lives_ok($$ select public.admin_activate_clinic((select id from made)) $$, 'pressing it again does nothing');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007a1","role":"authenticated","app_metadata":{}}';
select is((select count(*)::int from public.clinics where id = (select id from made)), 1, 'patients can see it now');

-- ---------------------------------------------------------------- correcting details
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000007ad","role":"authenticated","app_metadata":{"role":"superAdmin"}}';
select throws_ok($$ select public.admin_update_clinic((select id from made), '{"name":""}'::jsonb) $$, 'P0001', 'invalid-argument',
  'every field is needed');
select lives_ok($$ select public.admin_update_clinic((select id from made), jsonb_build_object(
    'name', 'Correct Name', 'area', 'Model Town', 'city', 'Lahore', 'address', 'Link Road', 'phone', '042-9', 'lat', 31.48, 'lng', 74.32,
    'printFormat', 'thermal80', 'ownerName', 'Right Owner', 'ownerPhone', '+923009998877', 'billingDay', 5)) $$, 'the admin corrects it');
select is((select name || '|' || area || '|' || print_format from public.clinics where id = (select id from made)),
  'Correct Name|Model Town|thermal80', 'clinic details changed');
select ok((select search_keywords @> array['correct','model'] from public.clinics where id = (select id from made)), 'search words follow');
select is((select owner_name || '|' || billing_day from public.clinic_billing where clinic_id = (select id from made)), 'Right Owner|5',
  'owner and billing day changed');
select is((select name from public.clinic_accounts where clinic_id = (select id from made)), 'Right Owner', 'manager name too');
select is((select status from public.clinics where id = (select id from made)), 'pilot', 'editing keeps the status');

-- ---------------------------------------------------------------- changing the login
reset role;
select is((public.svc_replace_clinic_login((select id from made), '00000000-0000-0000-0000-0000000007c2', 'Right-Email@asani.test',
  '00000000-0000-0000-0000-0000000007ad') ->> 'oldUid'), '00000000-0000-0000-0000-0000000007c1', 'the old user is handed back');
select is((select string_agg(email || '|' || status, ',') from public.clinic_accounts where clinic_id = (select id from made)),
  'right-email@asani.test|invited', 'one login, the new one');
select is((select email from public.clinic_billing where clinic_id = (select id from made)), 'right-email@asani.test', 'billing email follows');
select ok(not has_function_privilege('authenticated', 'public.svc_replace_clinic_login(text, uuid, text, uuid)', 'execute'),
  'apps cannot swap a login directly');
select ok(has_function_privilege('service_role', 'public.svc_replace_clinic_login(text, uuid, text, uuid)', 'execute'),
  'the Edge Function can');
select ok(not has_function_privilege('anon', 'public.admin_activate_clinic(text)', 'execute'), 'signed-out people cannot call it');

select * from finish();
rollback;
