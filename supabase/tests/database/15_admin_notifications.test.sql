-- D-93: notifications for the Super Admin.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-12-05 05:00:00+00';   -- 10:00 PKT, Saturday 5 Dec

select plan(20);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000009c1', 'n-clinic@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000009ad', 'n-admin@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000009a1', 'n-patient@asani.test', 'authenticated', 'authenticated');
insert into public.admin_users (id, email, name) values ('00000000-0000-0000-0000-0000000009ad', 'n-admin@asani.test', 'Sarbuland');
insert into public.clinics (id, name, city, status, lat, lng) values
  ('n_c1', 'Note Clinic', 'Lahore', 'active', 31.5, 74.3),
  ('n_c2', 'Late Clinic', 'Lahore', 'active', 31.5, 74.3),
  ('n_c3', 'Pilot Clinic', 'Lahore', 'pilot', 31.5, 74.3);
insert into public.clinic_billing (clinic_id, plan, monthly_fee, billing_day, pilot_ends_at) values
  ('n_c1', 'basic', 3000, 1, null),
  ('n_c2', 'basic', 3000, 1, null),
  ('n_c3', 'pilot', 0, 1, '2026-12-08 10:00:00+00');   -- 8 Dec PKT = 3 days away
insert into public.clinic_accounts (id, email, clinic_id, name, status) values
  ('00000000-0000-0000-0000-0000000009c1', 'n-clinic@asani.test', 'n_c1', 'Manager', 'active');
insert into public.invoices (id, clinic_id, month, amount, due_date, status) values
  ('inv_n_c2_2026-12', 'n_c2', '2026-12', 3000, '2026-12-02', 'overdue');

-- ================================================================== a PIN reset request
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000009c1", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "n_c1"}}';
select clinic_set_pin('1234');
select clinic_request_pin_reset();
select clinic_request_pin_reset();   -- again within 5 minutes: nothing new
select is((select count(*)::int from admin_notifications), 0, 'a clinic cannot read the notifications');
select throws_ok($$ select admin_mark_all_notifications_read() $$, 'P0001', 'permission-denied', 'a clinic cannot mark them read');

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000009a1", "role": "authenticated", "app_metadata": {}}';
select is((select count(*)::int from admin_notifications), 0, 'a patient cannot read them either');

set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000009ad", "role": "authenticated", "app_metadata": {"role": "superAdmin"}}';
select is((select count(*)::int from admin_notifications where kind = 'pin_reset' and clinic_id = 'n_c1'), 1, 'the Super Admin sees one PIN reset notification');
select is((select body from admin_notifications where kind = 'pin_reset' and clinic_id = 'n_c1'), 'asked to reset the manager PIN. Phone the manager first.', 'with plain words');
select is((select clinic_name from admin_notifications where kind = 'pin_reset' and clinic_id = 'n_c1'), 'Note Clinic', 'and the clinic name');
select ok((select read_at is null and resolved_at is null from admin_notifications where kind = 'pin_reset' and clinic_id = 'n_c1'), 'unread, not done');

-- ================================================================== the daily job
reset role;
select is(private.notification_jobs(), 2, 'the job: one overdue invoice and one ending pilot');
select is(private.notification_jobs(), 2, 'a second run');
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000009ad", "role": "authenticated", "app_metadata": {"role": "superAdmin"}}';
select is((select body from admin_notifications where kind = 'payment_overdue'), 'payment is 3 days overdue.', 'payment overdue counts the days');
select is((select count(*)::int from admin_notifications where kind = 'payment_overdue'), 1, 'a second run on the same day writes nothing new');
select is((select body from admin_notifications where kind = 'pilot_ending'), 'pilot ends in 3 days.', 'pilot ending');

reset role;
set local asani.test_now = '2026-12-06 05:00:00+00';   -- the next day
select private.notification_jobs();
select is((select string_agg(body, ' | ' order by body) from admin_notifications where kind = 'payment_overdue'),
          'payment is 3 days overdue. | payment is 4 days overdue.', 'the next day gets its own row');
set local asani.test_now = '2026-12-07 05:00:00+00';
select private.notification_jobs();
select ok(exists (select 1 from admin_notifications where body = 'pilot ends tomorrow.'), 'one day before: "tomorrow"');

-- ================================================================== the system moves a clinic to Grace
set local request.jwt.claims = '';   -- the billing job has no login
update public.clinics set status = 'grace' where id = 'n_c1';
select is((select body from admin_notifications where kind = 'clinic_status' and clinic_id = 'n_c1'), 'moved to Grace. Invoice is overdue.', 'the system moved a clinic to Grace');
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000009ad", "role": "authenticated", "app_metadata": {"role": "superAdmin"}}';
select admin_set_clinic_status('n_c2', 'suspended', 'test');
select is((select count(*)::int from admin_notifications where kind = 'clinic_status' and clinic_id = 'n_c2'), 0, 'suspending by hand does not notify the Super Admin');

-- ================================================================== reading
select is((admin_mark_clinic_notifications_read('n_c2')) ->> 'marked', '3', 'opening a clinic marks its notifications read');
select ok((select bool_and(read_at is not null) from admin_notifications where clinic_id = 'n_c2'), 'they are read');
select ok((select count(*) > 0 from admin_notifications where read_at is null), 'other clinics stay unread');

-- ================================================================== Reset PIN answers the request
select admin_reset_clinic_pin('n_c1');
select ok((select resolved_at is not null and read_at is not null from admin_notifications where kind = 'pin_reset' and clinic_id = 'n_c1'), 'Reset PIN marks the request done and read');

select * from finish();
rollback;
