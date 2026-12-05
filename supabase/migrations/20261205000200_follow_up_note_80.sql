-- D-89: a follow-up note can hold several suggestions ("Review, BP check, Sugar test"), so it may be 80 characters
-- (was 40). Nothing else changes: the function below is the one of 20261128000100 with the longer limit.

create or replace function public.set_follow_up(p_token_id text, p_due_date text, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a     jsonb := private.clinic_actor();
  t     public.tokens;
  v_id  text;
  v_own uuid;
  v_note text := nullif(left(btrim(coalesce(p_note, '')), 80), '');
begin
  perform private.require_writable(a ->> 'clinicId');  -- D-68
  select * into t from public.tokens where id = p_token_id;
  if t.id is null or t.clinic_id <> a ->> 'clinicId' then raise exception 'not-found' using hint = 'Token not found.'; end if;
  if p_due_date is null or p_due_date !~ '^\d{4}-\d{2}-\d{2}$' or p_due_date <= private.pkt_today() then
    raise exception 'invalid-argument' using hint = 'Pick a date after today.';
  end if;
  select p.owner_uid into v_own from public.patients p where p.id = t.patient_id;
  select f.id into v_id from public.follow_ups f
   where f.patient_id = t.patient_id and f.doctor_id = t.doctor_id and f.status = 'pending' limit 1 for update;
  if v_id is null then
    insert into public.follow_ups (clinic_id, doctor_id, patient_id, owner_uid, source_token_id, due_date, note)
    values (t.clinic_id, t.doctor_id, t.patient_id, v_own, t.id, p_due_date, v_note)
    returning id into v_id;
  else
    update public.follow_ups set source_token_id = t.id, due_date = p_due_date, note = v_note, owner_uid = v_own,
           reminders_sent = 0, booked_token_id = null
     where id = v_id;
  end if;
  update public.tokens set history = history || jsonb_build_array(private.history_entry('Follow-up set', a, p_due_date))
   where id = t.id;
  return jsonb_build_object('ok', true, 'followUpId', v_id);
end $$;
