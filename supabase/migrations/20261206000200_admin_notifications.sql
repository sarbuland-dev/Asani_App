-- D-93: notifications for the Super Admin (board A22). Until now a PIN reset request, an overdue payment or
-- an ending pilot was only visible after opening that clinic. Now each one is a row the Super Admin sees in the
-- app (bell badge, Notifications page, live toast). One shared list: all Super Admins see the same rows.
--
--   pin_reset        a clinic pressed "Forgot PIN" (once per request)
--   payment_overdue  one row per overdue invoice per day, e.g. "payment is 3 days overdue"
--   pilot_ending     7, 3 and 1 day before the pilot ends
--   clinic_status    the system moved a clinic to Grace or Suspended (not when the Super Admin does it)
--
-- A notification is marked read when the Super Admin opens that clinic (admin_mark_clinic_notifications_read).
-- A PIN reset request is also marked done (resolved_at) when the Super Admin presses Reset PIN.

create table public.admin_notifications (
  id          text primary key default gen_random_uuid()::text,
  kind        text not null check (kind in ('pin_reset', 'payment_overdue', 'pilot_ending', 'clinic_status')),
  clinic_id   text not null references public.clinics (id) on delete cascade,
  clinic_name text not null,
  body        text not null,                 -- the sentence after the clinic name
  dedupe_key  text unique,                   -- a job that runs twice never writes the same row twice
  created_at  timestamptz not null default now(),
  read_at     timestamptz,
  resolved_at timestamptz                    -- PIN reset: answered with Reset PIN
);
create index admin_notifications_created on public.admin_notifications (created_at desc);
create index admin_notifications_clinic_unread on public.admin_notifications (clinic_id) where read_at is null;

alter table public.admin_notifications enable row level security;
revoke all on public.admin_notifications from anon, authenticated;
grant select on public.admin_notifications to authenticated;
create policy admin_notifications_read on public.admin_notifications for select to authenticated
  using (private.is_super_admin());

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'admin_notifications') then
    alter publication supabase_realtime add table public.admin_notifications;
  end if;
end $$;

-- ---------------------------------------------------------------- writing (server side only)
create or replace function private.add_admin_notification(p_kind text, p_clinic text, p_body text, p_key text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.admin_notifications (kind, clinic_id, clinic_name, body, dedupe_key)
  select p_kind, c.id, c.name, p_body, p_key from public.clinics c where c.id = p_clinic
  on conflict (dedupe_key) do nothing;
end $$;

-- A PIN reset request: as 20261205000300, plus one notification.
create or replace function public.clinic_request_pin_reset() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a   jsonb := private.clinic_actor();
  acc public.clinic_accounts;
  v_now timestamptz := private.now_utc();
begin
  select * into acc from public.clinic_accounts where id = auth.uid() and clinic_id = a ->> 'clinicId' for update;
  if acc.id is null then raise exception 'permission-denied' using hint = 'This login cannot be used.'; end if;
  if not acc.pin_set then raise exception 'no-pin' using hint = 'No manager PIN is set yet.'; end if;
  if acc.pin_reset_requested_at > v_now - interval '5 minutes' then
    return jsonb_build_object('ok', true, 'again', true);
  end if;
  update public.clinic_accounts set pin_reset_requested_at = v_now where id = acc.id;
  perform private.log_activity(a, acc.clinic_id, 'asked to reset the manager PIN', acc.email);
  perform private.add_admin_notification('pin_reset', acc.clinic_id,
            'asked to reset the manager PIN. Phone the manager first.',
            'pin:' || acc.clinic_id || ':' || extract(epoch from v_now)::bigint);
  return jsonb_build_object('ok', true);
end $$;

-- Reset PIN: as 20261205000300, plus the request is marked done and read.
create or replace function public.admin_reset_clinic_pin(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb := private.admin_actor();
begin
  delete from public.clinic_pins where clinic_id = p_clinic_id;
  update public.clinic_accounts set pin_set = false, pin_reset_requested_at = null where clinic_id = p_clinic_id;
  update public.admin_notifications
     set resolved_at = private.now_utc(), read_at = coalesce(read_at, private.now_utc())
   where clinic_id = p_clinic_id and kind = 'pin_reset' and resolved_at is null;
  perform private.log_activity(a, p_clinic_id, 'reset manager PIN', coalesce((select name from public.clinics where id = p_clinic_id), p_clinic_id));
  return jsonb_build_object('ok', true);
end $$;

-- The system (billing job, not the Super Admin) moved a clinic to Grace or Suspended.
create or replace function private.notify_clinic_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status is distinct from old.status and not private.is_super_admin() then
    if new.status = 'grace' then
      perform private.add_admin_notification('clinic_status', new.id, 'moved to Grace. Invoice is overdue.');
    elsif new.status = 'suspended' then
      perform private.add_admin_notification('clinic_status', new.id, 'was suspended. Invoice is unpaid.');
    end if;
  end if;
  return null;
end $$;
create trigger clinics_notify_status after update of status on public.clinics
  for each row execute function private.notify_clinic_status();

-- ---------------------------------------------------------------- the daily job (09:00 PKT)
-- Idempotent: the dedupe key makes a second run on the same day write nothing.
create or replace function private.notification_jobs() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_today date := (private.now_utc() at time zone 'Asia/Karachi')::date;
  r       record;
  v_late  integer;
  v_days  integer;
  v_n     integer := 0;
begin
  -- payment overdue: one row per invoice per day
  for r in select i.id, i.clinic_id, i.due_date from public.invoices i
             join public.clinics c on c.id = i.clinic_id
            where i.status in ('unpaid', 'overdue') and i.due_date::date < v_today and c.status not in ('cancelled', 'pending') loop
    v_late := v_today - r.due_date::date;
    perform private.add_admin_notification('payment_overdue', r.clinic_id,
              'payment is ' || v_late || case when v_late = 1 then ' day' else ' days' end || ' overdue.',
              'pay:' || r.id || ':' || v_late);
    v_n := v_n + 1;
  end loop;

  -- pilot ending: 7, 3 and 1 day before
  for r in select b.clinic_id, b.pilot_ends_at from public.clinic_billing b
             join public.clinics c on c.id = b.clinic_id
            where b.plan = 'pilot' and b.pilot_ends_at is not null and c.status not in ('cancelled', 'pending') loop
    v_days := (r.pilot_ends_at at time zone 'Asia/Karachi')::date - v_today;
    if v_days in (7, 3, 1) then
      perform private.add_admin_notification('pilot_ending', r.clinic_id,
                case when v_days = 1 then 'pilot ends tomorrow.' else 'pilot ends in ' || v_days || ' days.' end,
                'pilot:' || r.clinic_id || ':' || v_days || ':' || to_char(r.pilot_ends_at at time zone 'Asia/Karachi', 'YYYYMMDD'));
      v_n := v_n + 1;
    end if;
  end loop;

  -- read ones older than 60 days go away
  delete from public.admin_notifications where read_at is not null and created_at < private.now_utc() - interval '60 days';
  return v_n;
end $$;

select cron.schedule('asani-notification-jobs', '0 4 * * *', $$select private.notification_jobs()$$);   -- 09:00 PKT

-- ---------------------------------------------------------------- reading state
-- Opening a clinic marks everything unread of that clinic read.
create or replace function public.admin_mark_clinic_notifications_read(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform private.admin_actor();
  update public.admin_notifications set read_at = private.now_utc() where clinic_id = p_clinic_id and read_at is null;
  get diagnostics v_n = row_count;
  return jsonb_build_object('ok', true, 'marked', v_n);
end $$;

create or replace function public.admin_mark_all_notifications_read() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform private.admin_actor();
  update public.admin_notifications set read_at = private.now_utc() where read_at is null;
  get diagnostics v_n = row_count;
  return jsonb_build_object('ok', true, 'marked', v_n);
end $$;

-- Running the job by hand (the Super Admin's own "Run billing jobs" sits next to it).
create or replace function public.admin_run_notification_jobs() returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.admin_actor();
  return jsonb_build_object('checked', private.notification_jobs());
end $$;

revoke execute on function public.clinic_request_pin_reset(), public.admin_reset_clinic_pin(text),
  public.admin_mark_clinic_notifications_read(text), public.admin_mark_all_notifications_read(),
  public.admin_run_notification_jobs() from public, anon;
grant execute on function public.clinic_request_pin_reset(), public.admin_reset_clinic_pin(text),
  public.admin_mark_clinic_notifications_read(text), public.admin_mark_all_notifications_read(),
  public.admin_run_notification_jobs() to authenticated;
revoke execute on all functions in schema private from public, anon;
