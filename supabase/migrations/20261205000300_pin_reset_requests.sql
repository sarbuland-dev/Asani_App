-- D-90: a manager who forgot the PIN can ASK for a reset (Settings → Manager PIN). The Super Admin sees the
-- request, checks with the manager by phone, and presses Reset PIN; the clinic then sets a new PIN.
-- Like the password reset requests of D-82, the request only tells the Super Admin: nothing is reset by asking.

alter table public.clinic_accounts add column pin_reset_requested_at timestamptz;

-- Called by the clinic's own login. At most one request in 5 minutes.
create or replace function public.clinic_request_pin_reset() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a   jsonb := private.clinic_actor();
  acc public.clinic_accounts;
begin
  select * into acc from public.clinic_accounts where id = auth.uid() and clinic_id = a ->> 'clinicId' for update;
  if acc.id is null then raise exception 'permission-denied' using hint = 'This login cannot be used.'; end if;
  if not acc.pin_set then raise exception 'no-pin' using hint = 'No manager PIN is set yet.'; end if;
  if acc.pin_reset_requested_at > private.now_utc() - interval '5 minutes' then
    return jsonb_build_object('ok', true, 'again', true);
  end if;
  update public.clinic_accounts set pin_reset_requested_at = private.now_utc() where id = acc.id;
  perform private.log_activity(a, acc.clinic_id, 'asked to reset the manager PIN', acc.email);
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.clinic_request_pin_reset() from public, anon;
grant execute on function public.clinic_request_pin_reset() to authenticated;

-- As before (20261126000300), and the request is answered.
create or replace function public.admin_reset_clinic_pin(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a jsonb := private.admin_actor();
begin
  delete from public.clinic_pins where clinic_id = p_clinic_id;
  update public.clinic_accounts set pin_set = false, pin_reset_requested_at = null where clinic_id = p_clinic_id;
  perform private.log_activity(a, p_clinic_id, 'reset manager PIN', coalesce((select name from public.clinics where id = p_clinic_id), p_clinic_id));
  return jsonb_build_object('ok', true);
end $$;
