-- D-76 (Sarbuland, 30 Nov 2026):
--  1. New clinic: details + plan → invite → the clinic sets its password → the Super Admin presses "Create clinic".
--     Until then the clinic is 'pending': patients cannot see it, it cannot be used and it is not billed.
--  2. The Super Admin can correct a clinic's details, including its login email.

alter table public.clinics drop constraint clinics_status_check;
alter table public.clinics add constraint clinics_status_check
  check (status in ('pending', 'pilot', 'active', 'grace', 'suspended', 'cancelled'));

alter table public.clinic_billing add column pilot_days integer not null default 0 check (pilot_days between 0 and 365);

-- Patients (and other clinics) never receive a pending clinic, not even in an older app.
drop policy clinics_read on public.clinics;
create policy clinics_read on public.clinics for select to authenticated
  using (status <> 'pending' or private.staff_of(id));

-- A pending clinic cannot change anything (doctors, settings, queue, walk-ins).
create or replace function private.require_writable(p_clinic text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if exists (select 1 from public.clinics c where c.id = p_clinic and c.status = 'pending') then
    raise exception 'not-ready' using hint = 'This clinic is not open yet. The Asani team will finish the setup.';
  end if;
  if exists (select 1 from public.clinics c where c.id = p_clinic and c.status in ('suspended', 'cancelled')) then
    raise exception 'suspended' using hint = 'This clinic is suspended. It is read-only until the payment is recorded; you can still cancel tokens.';
  end if;
end $$;

create or replace function private.billing_jobs() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s        public.billing_settings;
  v_today  date := (private.now_utc() at time zone 'Asia/Karachi')::date;
  v_month  text := to_char((private.now_utc() at time zone 'Asia/Karachi')::date, 'YYYY-MM');
  v_system jsonb := jsonb_build_object('uid', 'system', 'role', 'superAdmin', 'name', 'System');
  v_log    jsonb := '[]';
  r        record;
  v_plan   text;
  v_late   integer;
begin
  select * into s from public.billing_settings where id = 'billing';
  if s.id is null then insert into public.billing_settings (id) values ('billing') returning * into s; end if;

  for r in select c.id, c.status, c.name, b.* from public.clinics c join public.clinic_billing b on b.clinic_id = c.id
            where c.status not in ('cancelled', 'pending') loop
    v_plan := r.plan;
    -- Pilot over → the plan after pilot.
    if v_plan = 'pilot' and r.pilot_ends_at is not null and r.pilot_ends_at <= private.now_utc() then
      v_plan := coalesce(r.plan_after_pilot, 'basic');
      update public.clinic_billing set plan = v_plan where clinic_id = r.id;
      update public.clinics set status = 'active' where id = r.id and status = 'pilot';
      v_log := v_log || to_jsonb(r.id || ': pilot ended → ' || v_plan);
    end if;
    -- Billing day: one invoice per month (not during pilot).
    if v_plan <> 'pilot' and extract(day from v_today) >= r.billing_day then
      insert into public.invoices (id, clinic_id, month, amount, due_date, status)
      values ('inv_' || r.id || '_' || v_month, r.id, v_month,
              coalesce(r.monthly_fee, (s.prices ->> v_plan)::integer, 0),
              to_char(v_today + s.due_days, 'YYYY-MM-DD'), 'unpaid')
      on conflict (id) do nothing;
      if found then v_log := v_log || to_jsonb(r.id || ': invoice ' || v_month); end if;
    end if;
  end loop;

  -- Overdue → Grace; +grace days reminder; +suspend days Suspended.
  for r in select i.*, c.status as clinic_status, c.name as clinic_name
             from public.invoices i join public.clinics c on c.id = i.clinic_id
            where i.status in ('unpaid', 'overdue') and i.due_date::date <= v_today loop
    v_late := v_today - r.due_date::date;
    if r.status = 'unpaid' then update public.invoices set status = 'overdue' where id = r.id; end if;
    if v_late >= s.suspend_days and r.clinic_status not in ('suspended', 'cancelled') then
      update public.clinics set status = 'suspended' where id = r.clinic_id;
      perform private.log_activity(v_system, r.clinic_id, 'suspended clinic', r.clinic_name || ' · unpaid ' || v_late || ' days');
      v_log := v_log || to_jsonb(r.clinic_id || ': suspended');
    elsif r.clinic_status in ('active', 'pilot') then
      update public.clinics set status = 'grace' where id = r.clinic_id;
      perform private.log_activity(v_system, r.clinic_id, 'moved to grace', r.clinic_name || ' · invoice overdue');
      v_log := v_log || to_jsonb(r.clinic_id || ': grace');
    end if;
    if v_late >= s.grace_days and r.reminder_sent_at is null then
      -- Reminder email: needs a mail service; recorded here for now (REMAINING_WORK §10).
      update public.invoices set reminder_sent_at = private.now_utc() where id = r.id;
      v_log := v_log || to_jsonb(r.clinic_id || ': reminder due');
    end if;
  end loop;
  return v_log;
end $$;

create or replace function public.admin_set_clinic_status(p_clinic_id text, p_status text, p_reason text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb := private.admin_actor(); c public.clinics; v_reason text := nullif(left(btrim(coalesce(p_reason, '')), 80), '');
begin
  if p_status not in ('pilot', 'active', 'grace', 'suspended', 'cancelled') then
    raise exception 'invalid-argument' using hint = 'Unknown status.';
  end if;
  select * into c from public.clinics where id = p_clinic_id;
  if c.id is null then raise exception 'not-found' using hint = 'Clinic not found.'; end if;
  -- D-76: only "Create clinic" opens a clinic that is still being set up.
  if c.status = 'pending' then
    raise exception 'not-ready' using hint = 'This clinic is not open yet. Finish its setup with Create clinic.';
  end if;
  update public.clinics set status = p_status where id = c.id;
  perform private.log_activity(a, c.id,
    case p_status when 'suspended' then 'suspended clinic' when 'cancelled' then 'cancelled clinic' else 'reactivated clinic' end,
    c.name || coalesce(' · ' || v_reason, ''));
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.svc_create_clinic(p jsonb, p_actor uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a      jsonb;
  s      public.billing_settings;
  v_id   text;
  v_name text := btrim(coalesce(p ->> 'name', ''));
  v_lat  double precision := nullif(p ->> 'lat', '')::double precision;
  v_lng  double precision := nullif(p ->> 'lng', '')::double precision;
begin
  a := jsonb_build_object('uid', p_actor, 'role', 'superAdmin',
                          'name', coalesce((select nullif(name, '') from public.admin_users where id = p_actor), 'Super Admin'));
  if v_name = '' or coalesce(btrim(p ->> 'area'), '') = '' or coalesce(btrim(p ->> 'city'), '') = ''
     or coalesce(btrim(p ->> 'address'), '') = '' or coalesce(btrim(p ->> 'phone'), '') = ''
     or coalesce(btrim(p ->> 'ownerName'), '') = '' or coalesce(btrim(p ->> 'ownerPhone'), '') = '' then
    raise exception 'invalid-argument' using hint = 'Fill in every field.';
  end if;
  if coalesce(p ->> 'printFormat', '') not in ('thermal80', 'a5', 'none') then raise exception 'invalid-argument' using hint = 'Unknown print format.'; end if;
  if coalesce(p ->> 'planAfterPilot', '') not in ('basic', 'premium') then raise exception 'invalid-argument' using hint = 'Unknown plan.'; end if;
  if (p ->> 'pilotDays')::integer not between 0 and 365 or (p ->> 'monthlyFee')::integer not between 0 and 1000000
     or (p ->> 'billingDay')::integer not between 1 and 28 then
    raise exception 'invalid-argument' using hint = 'Check pilot days, fee and billing day.';
  end if;
  perform private.require_location(v_lat, v_lng);   -- D-31, BW-12
  select * into s from public.billing_settings where id = 'billing';

  insert into public.clinics (name, area, city, address, phone, lat, lng, search_keywords, status, print_format)
  values (left(v_name, 80), left(btrim(p ->> 'area'), 60), left(btrim(p ->> 'city'), 40), left(btrim(p ->> 'address'), 120),
          left(btrim(p ->> 'phone'), 20), v_lat, v_lng,
          (select coalesce(array_agg(distinct w), '{}') from regexp_split_to_table(lower(v_name || ' ' || (p ->> 'area')), '[^a-z0-9]+') w
            where length(w) >= 2),
          'pending', p ->> 'printFormat')
  returning id into v_id;
  -- The pilot starts when the clinic is opened (admin_activate_clinic), not while it is being set up.
  insert into public.clinic_billing (clinic_id, plan, plan_after_pilot, monthly_fee, billing_day, pilot_days, owner_name, owner_phone, email)
  values (v_id, 'pilot', p ->> 'planAfterPilot', (p ->> 'monthlyFee')::integer, (p ->> 'billingDay')::integer,
          (p ->> 'pilotDays')::integer,
          left(btrim(p ->> 'ownerName'), 60), left(btrim(p ->> 'ownerPhone'), 20), lower(btrim(p ->> 'email')));
  perform private.log_activity(a, v_id, 'started clinic setup', v_name);
  return jsonb_build_object('clinicId', v_id);
end $$;

-- ================================================================ the waiting step

-- What the Super Admin sees while a clinic is being set up. "Password set" is read from the login itself.
create or replace function public.admin_clinic_setup(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a jsonb := private.admin_actor();
  r record;
begin
  select x.email, x.status, u.email_confirmed_at is not null as opened, coalesce(u.encrypted_password, '') <> '' as has_password
    into r
    from public.clinic_accounts x join auth.users u on u.id = x.id
   where x.clinic_id = p_clinic_id;
  if r.email is null then raise exception 'not-found' using hint = 'This clinic has no login yet.'; end if;
  return jsonb_build_object('email', r.email, 'linkOpened', r.opened, 'passwordSet', r.has_password,
                            'disabled', r.status = 'disabled');
end $$;

-- "Create clinic": opens a pending clinic, only once its login exists and has a password.
create or replace function public.admin_activate_clinic(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a jsonb := private.admin_actor();
  c public.clinics;
  v_setup jsonb;
  v_days integer;
begin
  select * into c from public.clinics where id = p_clinic_id for update;
  if c.id is null then raise exception 'not-found' using hint = 'Clinic not found.'; end if;
  if c.status <> 'pending' then return jsonb_build_object('ok', true); end if;
  v_setup := public.admin_clinic_setup(p_clinic_id);
  if not (v_setup ->> 'passwordSet')::boolean then
    raise exception 'password-not-set' using hint = 'The clinic has not set its password yet. Ask them to open the link in the invite email, or send it again.';
  end if;
  if (v_setup ->> 'disabled')::boolean then
    raise exception 'login-disabled' using hint = 'The clinic login is disabled. Enable it first.';
  end if;
  select pilot_days into v_days from public.clinic_billing where clinic_id = c.id;
  update public.clinic_billing set pilot_ends_at = private.now_utc() + make_interval(days => coalesce(v_days, 0))
   where clinic_id = c.id;
  update public.clinics set status = 'pilot' where id = c.id;
  perform private.log_activity(a, c.id, 'created clinic', c.name);
  return jsonb_build_object('ok', true);
end $$;

-- ================================================================ correcting a clinic

-- Every detail typed in the New clinic wizard except the plan, the fee (admin_change_plan) and the login email
-- (admin-clinic-login, action change-email).
create or replace function public.admin_update_clinic(p_clinic_id text, p jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a      jsonb := private.admin_actor();
  c      public.clinics;
  v_name text := btrim(coalesce(p ->> 'name', ''));
  v_lat  double precision := nullif(p ->> 'lat', '')::double precision;
  v_lng  double precision := nullif(p ->> 'lng', '')::double precision;
begin
  select * into c from public.clinics where id = p_clinic_id for update;
  if c.id is null then raise exception 'not-found' using hint = 'Clinic not found.'; end if;
  if v_name = '' or coalesce(btrim(p ->> 'area'), '') = '' or coalesce(btrim(p ->> 'city'), '') = ''
     or coalesce(btrim(p ->> 'address'), '') = '' or coalesce(btrim(p ->> 'phone'), '') = ''
     or coalesce(btrim(p ->> 'ownerName'), '') = '' or coalesce(btrim(p ->> 'ownerPhone'), '') = '' then
    raise exception 'invalid-argument' using hint = 'Fill in every field.';
  end if;
  if coalesce(p ->> 'printFormat', '') not in ('thermal80', 'a5', 'none') then raise exception 'invalid-argument' using hint = 'Unknown print format.'; end if;
  if coalesce((p ->> 'billingDay')::integer, 0) not between 1 and 28 then
    raise exception 'invalid-argument' using hint = 'The billing day is 1 to 28.';
  end if;
  perform private.require_location(v_lat, v_lng);   -- D-31, BW-12

  update public.clinics set
    name = left(v_name, 80), area = left(btrim(p ->> 'area'), 60), city = left(btrim(p ->> 'city'), 40),
    address = left(btrim(p ->> 'address'), 120), phone = left(btrim(p ->> 'phone'), 20), lat = v_lat, lng = v_lng,
    print_format = p ->> 'printFormat',
    search_keywords = (select coalesce(array_agg(distinct w), '{}') from regexp_split_to_table(lower(v_name || ' ' || (p ->> 'area')), '[^a-z0-9]+') w
                        where length(w) >= 2)
   where id = c.id;
  -- Doctors carry their clinic's city (doctor search).
  update public.doctors set city = left(btrim(p ->> 'city'), 40) where clinic_id = c.id and city is distinct from left(btrim(p ->> 'city'), 40);
  update public.clinic_billing set
    billing_day = (p ->> 'billingDay')::integer,
    owner_name = left(btrim(p ->> 'ownerName'), 60), owner_phone = left(btrim(p ->> 'ownerPhone'), 20)
   where clinic_id = c.id;
  update public.clinic_accounts set name = left(btrim(p ->> 'ownerName'), 60) where clinic_id = c.id;
  perform private.log_activity(a, c.id, 'edited clinic details', left(v_name, 80));
  return jsonb_build_object('ok', true);
end $$;

-- The Edge Function made and invited a new Auth user: it becomes the clinic's one login (D-18).
-- Returns the old user, which the function then deletes.
create or replace function public.svc_replace_clinic_login(p_clinic_id text, p_uid uuid, p_email text, p_actor uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a jsonb := jsonb_build_object('uid', p_actor, 'role', 'superAdmin',
               'name', coalesce((select nullif(name, '') from public.admin_users where id = p_actor), 'Super Admin'));
  acc public.clinic_accounts;
begin
  select * into acc from public.clinic_accounts where clinic_id = p_clinic_id for update;
  if acc.id is null then raise exception 'not-found' using hint = 'This clinic has no login yet.'; end if;
  delete from public.clinic_accounts where id = acc.id;
  insert into public.clinic_accounts (id, email, clinic_id, name, status, pin_set, invited_at)
  values (p_uid, lower(p_email), p_clinic_id, acc.name, 'invited', acc.pin_set, private.now_utc());
  update public.clinic_billing set email = lower(p_email) where clinic_id = p_clinic_id;
  perform private.log_activity(a, p_clinic_id, 'changed clinic login email', lower(p_email));
  return jsonb_build_object('oldUid', acc.id);
end $$;

-- ================================================================ grants
revoke execute on function public.admin_clinic_setup(text), public.admin_activate_clinic(text),
  public.admin_update_clinic(text, jsonb), public.svc_replace_clinic_login(text, uuid, text, uuid) from public, anon;
grant execute on function public.admin_clinic_setup(text), public.admin_activate_clinic(text),
  public.admin_update_clinic(text, jsonb) to authenticated;
revoke execute on function public.svc_replace_clinic_login(text, uuid, text, uuid) from authenticated;
grant execute on function public.svc_replace_clinic_login(text, uuid, text, uuid) to service_role;
