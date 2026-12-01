-- D-80: an address that already has an account is known before any invite; only the server may ask who a clinic's
-- login is. Rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(11);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000008ad', 'pgtap-admin@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000008c1', 'unopened@asani.test', 'authenticated', 'authenticated');
insert into public.admin_users (id, email, name) values ('00000000-0000-0000-0000-0000000008ad', 'pgtap-admin@asani.test', 'Admin');
insert into public.clinics (id, name, city, status, lat, lng) values ('k_inv', 'Invite Clinic', 'Lahore', 'pending', 31.5, 74.3);
insert into public.clinic_accounts (id, email, clinic_id, name, status) values
  ('00000000-0000-0000-0000-0000000008c1', 'unopened@asani.test', 'k_inv', 'Owner', 'invited');

select ok(public.svc_email_has_account('unopened@asani.test'), 'an unopened invite is an account');
select ok(public.svc_email_has_account('  UnOpened@Asani.Test '), 'case and spaces do not hide it');
select ok(not public.svc_email_has_account('new-address@asani.test'), 'a new address is free');
select is(public.svc_clinic_login_get('k_inv') ->> 'email', 'unopened@asani.test', 'the clinic login is found');
select is((select count(*)::int from public.activity_logs where clinic_id = 'k_inv'), 0, 'looking it up records nothing');
select throws_ok($$ select public.svc_clinic_login_get('nope') $$, 'P0001', 'not-found', 'a clinic without a login says so');
select ok(not has_function_privilege('authenticated', 'public.svc_email_has_account(text)', 'execute'), 'apps cannot probe addresses');
select ok(not has_function_privilege('authenticated', 'public.svc_clinic_login_get(text)', 'execute'), 'nor read a login this way');
select ok(has_function_privilege('service_role', 'public.svc_email_has_account(text)', 'execute'), 'the Edge Function can check');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008c1","role":"authenticated","app_metadata":{"role":"clinic","clinic_id":"k_inv"}}';
select throws_ok($$ select public.admin_email_in_use('unopened@asani.test') $$, 'P0001', 'permission-denied', 'a clinic cannot ask');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000008ad","role":"authenticated","app_metadata":{"role":"superAdmin"}}';
select ok(public.admin_email_in_use('unopened@asani.test'), 'the Super Admin can, for the wizard');

select * from finish();
rollback;
