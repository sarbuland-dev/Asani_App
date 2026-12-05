-- D-92: Reopen session (undo "End session" for the rest of the day) and clinic opening hours.
--
-- queue_action: a copy of the D-68 version with one new action, 'reopen'.
-- clinics.hours: {"mon": {"start": "09:00", "end": "21:00"}, "sun": null, ...}; a missing day also means closed.
-- It is information for patients only; booking still follows the doctors' timings.

create or replace function public.queue_action(
  p_action text, p_doctor_id text default null, p_token_id text default null,
  p_reason text default null, p_call_not_arrived text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a        jsonb := private.clinic_actor();
  v_clinic text := a ->> 'clinicId';
  v_today  text := private.pkt_today();
  v_now    timestamptz := private.now_utc();
  v_reason text := nullif(left(btrim(coalesce(p_reason, '')), 80), '');
  v_day    public.queue_days;
  v_cur    public.tokens;
  v_next   public.tokens;
  t        public.tokens;
  v_undo   jsonb;
  v_called jsonb := null;
begin
  if p_action not in ('start', 'pause', 'end', 'next', 'undo',
                      'arrive', 'callNow', 'skip', 'hold', 'backToQueue', 'cancel', 'noShow', 'reprint', 'reopen') then
    raise exception 'invalid-argument' using hint = 'Unknown action.';
  end if;
  -- D-68: a suspended clinic can still cancel.
  if p_action not in ('reprint', 'cancel') then perform private.require_writable(v_clinic); end if;

  -- ---------------------------------------------------------------- session actions (one doctor, today)
  if p_action in ('start', 'pause', 'end', 'next', 'undo', 'reopen') then
    if not exists (select 1 from public.doctors d where d.id = p_doctor_id and d.clinic_id = v_clinic) then
      raise exception 'not-found' using hint = 'Doctor not found.';
    end if;
    v_day := private.lock_day(p_doctor_id, v_today, v_clinic);

    if p_action in ('start', 'pause') then
      update public.queue_days set session_status = case when p_action = 'start' then 'running' else 'paused' end
       where doctor_id = p_doctor_id and date = v_today;

    elsif p_action = 'end' then
      -- C-02: remaining Booked → No-show; the patient being seen is completed.
      update public.tokens x
         set status = case when x.status = 'called' then 'completed' else 'noShow' end,
             completed_at = case when x.status = 'called' then v_now else x.completed_at end,
             history = x.history || jsonb_build_array(private.history_entry(
                         case when x.status = 'called' then 'Completed' else 'No-show (session ended)' end, a))
       where x.doctor_id = p_doctor_id and x.date = v_today and x.status in ('booked', 'called');
      update public.queue_days set session_status = 'ended', undo = null where doctor_id = p_doctor_id and date = v_today;

    elsif p_action = 'reopen' then
      -- D-92: undo "End session", all day. Only the patients that End itself marked No-show come back
      -- (their last history entry says so); anyone the receptionist marked No-show stays as they were.
      if v_day.session_status <> 'ended' then
        raise exception 'bad-status' using hint = 'The session is not ended.';
      end if;
      update public.tokens x
         set status = 'booked',
             history = x.history || jsonb_build_array(private.history_entry('Back in queue (session reopened)', a))
       where x.doctor_id = p_doctor_id and x.date = v_today and x.status = 'noShow'
         and x.history -> (jsonb_array_length(x.history) - 1) ->> 'action' = 'No-show (session ended)';
      update public.queue_days set session_status = 'running' where doctor_id = p_doctor_id and date = v_today;

    elsif p_action = 'next' then
      if v_day.session_status = 'notStarted' then raise exception 'not-started' using hint = 'Start the session first.'; end if;
      if v_day.session_status = 'paused' then raise exception 'paused' using hint = 'The session is paused. Resume it first.'; end if;
      if v_day.session_status = 'ended' then raise exception 'ended' using hint = 'Today''s session has ended.'; end if;

      select * into v_cur from public.tokens x
       where x.doctor_id = p_doctor_id and x.date = v_today and x.status = 'called' limit 1 for update;
      -- D-24: a Skipped patient who checked in again (priority_at) first, else the lowest Booked / Arrived number.
      select * into v_next from public.tokens x
       where x.doctor_id = p_doctor_id and x.date = v_today
         and ((x.status = 'arrived' and x.priority_at is not null) or x.status in ('arrived', 'booked'))
       order by (x.status = 'arrived' and x.priority_at is not null) desc, x.priority_at nulls last, x.number
       limit 1 for update;
      if v_cur.id is null and v_next.id is null then raise exception 'empty' using hint = 'No patients waiting.'; end if;

      if v_next.id is not null and v_next.status = 'booked' and v_next.id is distinct from p_call_not_arrived then
        -- Nothing is written; the web asks "Skip / Call anyway" and calls again.
        raise exception 'not-arrived'
          using hint = private.token_label(v_next.token_prefix, v_next.number) || ' has not arrived.',
                detail = jsonb_build_object('tokenId', v_next.id, 'label', private.token_label(v_next.token_prefix, v_next.number),
                                            'name', v_next.patient_snapshot ->> 'name')::text;
      end if;

      if v_cur.id is not null then
        update public.tokens set status = 'completed', completed_at = v_now,
               history = history || jsonb_build_array(private.history_entry('Completed', a))
         where id = v_cur.id;
      end if;
      if v_next.id is not null then
        update public.tokens set status = 'called', called_at = v_now,
               wait_minutes = private.minutes_since(coalesce(v_next.arrived_at, v_next.created_at)),
               history = history || jsonb_build_array(private.history_entry('Called (Next)', a))
         where id = v_next.id;
        v_called := jsonb_build_object('id', v_next.id, 'label', private.token_label(v_next.token_prefix, v_next.number),
                                       'name', v_next.patient_snapshot ->> 'name');
      end if;
      -- C-03 "Undo last Next" for 30 seconds.
      update public.queue_days
         set current_token = coalesce(v_next.number, v_day.current_token),
             undo = jsonb_build_object('at', v_now, 'completedId', v_cur.id, 'calledId', v_next.id,
                                       'calledPrevStatus', v_next.status, 'prevCurrent', v_day.current_token)
       where doctor_id = p_doctor_id and date = v_today;

    else -- undo
      v_undo := v_day.undo;
      if v_undo is null or (v_undo ->> 'at') is null or v_now - (v_undo ->> 'at')::timestamptz > interval '30 seconds' then
        raise exception 'undo-expired' using hint = 'Undo is no longer available.';
      end if;
      if v_undo ->> 'calledId' is not null then
        select * into t from public.tokens where id = v_undo ->> 'calledId' for update;
        -- D-38: no push on undo; one more "Your turn now" when really called.
        update public.tokens set status = coalesce(v_undo ->> 'calledPrevStatus', 'arrived'), called_at = null, wait_minutes = null,
               notified = case when private.turn_repeat(t) then notified - 'yourTurn' else notified end,
               turn_repeat_used = turn_repeat_used or private.turn_repeat(t),
               history = history || jsonb_build_array(private.history_entry('Undo last Next', a))
         where id = t.id;
      end if;
      if v_undo ->> 'completedId' is not null then
        update public.tokens set status = 'called', completed_at = null,
               history = history || jsonb_build_array(private.history_entry('Undo last Next', a))
         where id = v_undo ->> 'completedId';
      end if;
      update public.queue_days set current_token = coalesce((v_undo ->> 'prevCurrent')::integer, 0), undo = null
       where doctor_id = p_doctor_id and date = v_today;
    end if;

    return jsonb_build_object('ok', true, 'called', v_called);
  end if;

  -- ---------------------------------------------------------------- one token
  select * into t from public.tokens where id = p_token_id;
  if t.id is null or t.clinic_id <> v_clinic then raise exception 'not-found' using hint = 'Token not found.'; end if;
  perform private.lock_day(t.doctor_id, t.date, t.clinic_id);
  select * into t from public.tokens where id = p_token_id for update;

  if t.status = 'completed' and p_action <> 'reprint' then
    raise exception 'completed' using hint = 'A completed token cannot be changed.';   -- BW-4
  end if;
  if not (t.status = any (case p_action
            when 'arrive'      then array['booked', 'skipped']       -- D-24: a Skipped patient may check in later
            when 'callNow'     then array['booked', 'arrived', 'onHold', 'skipped']
            when 'skip'        then array['booked', 'arrived', 'called']
            when 'hold'        then array['booked', 'arrived', 'called']
            when 'backToQueue' then array['onHold', 'skipped']
            when 'cancel'      then array['booked', 'arrived', 'onHold']
            when 'noShow'      then array['booked', 'arrived', 'onHold', 'skipped']
            when 'reprint'     then array['arrived', 'called', 'completed', 'onHold'] end)) then
    raise exception 'bad-status' using hint = 'This token is ' || t.status || '; that action is not possible now.';
  end if;

  -- D-68: calling a patient on another day would send "Your turn now" on the wrong day. Cancel and reprint work on
  -- any day; No-show also for a past day.
  if (p_action in ('arrive', 'callNow', 'skip', 'hold', 'backToQueue') and t.date <> v_today)
     or (p_action = 'noShow' and t.date > v_today) then
    raise exception 'not-today' using hint = 'This token is for another day.';
  end if;

  if p_action = 'arrive' then
    update public.tokens set status = 'arrived', arrived_at = v_now,
           priority_at = case when t.status = 'skipped' then v_now else priority_at end,
           history = history || jsonb_build_array(private.history_entry(
                       case when t.status = 'skipped' then 'Arrived after skip · called next' else 'Arrived' end, a))
     where id = t.id;
  elsif p_action = 'callNow' then
    -- BW-3: one Called token per doctor; the current one is completed.
    update public.tokens set status = 'completed', completed_at = v_now,
           history = history || jsonb_build_array(private.history_entry('Completed', a))
     where doctor_id = t.doctor_id and date = t.date and status = 'called' and id <> t.id;
    update public.tokens set status = 'called', called_at = v_now, arrived_at = coalesce(arrived_at, v_now),
           wait_minutes = private.minutes_since(coalesce(t.arrived_at, t.created_at)),
           history = history || jsonb_build_array(private.history_entry(
                       case when t.status = 'skipped' then 'Recalled' else 'Called (out of order)' end, a))
     where id = t.id;
    update public.queue_days set current_token = t.number, undo = null where doctor_id = t.doctor_id and date = t.date;
  elsif p_action = 'skip' then
    -- D-35: one more "Your turn now" when recalled (max once per token). The skip push is sent by the trigger (D-34).
    update public.tokens set status = 'skipped', priority_at = null,
           notified = case when private.turn_repeat(t) then notified - 'yourTurn' else notified end,
           turn_repeat_used = turn_repeat_used or private.turn_repeat(t),
           history = history || jsonb_build_array(private.history_entry('Skipped', a))
     where id = t.id;
  elsif p_action = 'hold' then
    update public.tokens set status = 'onHold', priority_at = null,
           history = history || jsonb_build_array(private.history_entry('On hold', a, v_reason))
     where id = t.id;
  elsif p_action = 'backToQueue' then
    -- D-24: back from Skipped = checked in again → called right after the current patient.
    update public.tokens set status = 'arrived', arrived_at = coalesce(arrived_at, v_now),
           priority_at = case when t.status = 'skipped' then v_now else priority_at end,
           history = history || jsonb_build_array(private.history_entry(
                       case when t.status = 'skipped' then 'Back to queue · called next' else 'Back to queue' end, a))
     where id = t.id;
  elsif p_action = 'cancel' then
    -- The "cancelled by clinic" push is sent by the trigger (D-23).
    update public.tokens set status = 'cancelled', cancelled_at = v_now, cancelled_by = 'clinic', cancel_reason = v_reason,
           history = history || jsonb_build_array(private.history_entry('Cancelled', a, v_reason))
     where id = t.id;
  elsif p_action = 'noShow' then
    update public.tokens set status = 'noShow', history = history || jsonb_build_array(private.history_entry('Marked No-show', a))
     where id = t.id;
  else -- reprint
    update public.tokens set history = history || jsonb_build_array(private.history_entry('Reprinted', a)) where id = t.id;
  end if;
  return jsonb_build_object('ok', true, 'called', null);
end $$;


alter table public.clinics add column hours jsonb not null default '{}'::jsonb;

create or replace function private.valid_clinic_hours(p jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare k text; v jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return false; end if;
  for k, v in select * from jsonb_each(p) loop
    if k not in ('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun') then return false; end if;
    if jsonb_typeof(v) = 'null' then continue; end if;
    if jsonb_typeof(v) <> 'object' then return false; end if;
    if coalesce(v ->> 'start', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or coalesce(v ->> 'end', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or (v ->> 'start') >= (v ->> 'end') then
      return false;
    end if;
  end loop;
  return true;
end $$;
revoke execute on function private.valid_clinic_hours(jsonb) from public, anon;
grant execute on function private.valid_clinic_hours(jsonb) to authenticated;

drop function public.update_clinic_settings(text, text, text, text, double precision, double precision);
create function public.update_clinic_settings(
  p_address text, p_area text, p_phone text, p_print_format text, p_lat double precision, p_lng double precision,
  p_hours jsonb default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb := private.clinic_actor();
begin
  perform private.require_writable(a ->> 'clinicId');  -- D-68
  if p_print_format not in ('thermal80', 'a5', 'none') then raise exception 'invalid-argument' using hint = 'Unknown print format.'; end if;
  if coalesce(btrim(p_address), '') = '' or coalesce(btrim(p_area), '') = '' or coalesce(btrim(p_phone), '') = '' then
    raise exception 'invalid-argument' using hint = 'Address, area and phone are required.';
  end if;
  if p_hours is not null and not private.valid_clinic_hours(p_hours) then   -- D-92
    raise exception 'invalid-argument' using hint = 'Opening hours are not valid. Each open day needs an opening time before its closing time.';
  end if;
  perform private.require_location(p_lat, p_lng);   -- D-31, BW-12
  update public.clinics
     set address = left(btrim(p_address), 120), area = left(btrim(p_area), 60), phone = left(btrim(p_phone), 20),
         print_format = p_print_format, lat = p_lat, lng = p_lng, hours = coalesce(p_hours, hours)
   where id = a ->> 'clinicId';
  perform private.log_activity(a, a ->> 'clinicId', 'updated clinic settings', a ->> 'name');
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.update_clinic_settings(text, text, text, text, double precision, double precision, jsonb) from public, anon;
grant execute on function public.update_clinic_settings(text, text, text, text, double precision, double precision, jsonb) to authenticated;
