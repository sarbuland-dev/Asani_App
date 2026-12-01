-- D-82: the Super Admin sees when a clinic asks for a password reset and when it has set a new password.
-- The clinic still resets by itself; nothing waits for the admin.

alter table public.clinic_accounts add column reset_requested_at timestamptz;

-- Called by the clinic web's "Forgot password?", where nobody is signed in. It never answers whether the address
-- exists, and records at most one request per clinic in 5 minutes.
create or replace function public.clinic_reset_requested(p_email text) returns void
language plpgsql security definer set search_path = '' as $$
declare acc public.clinic_accounts;
begin
  select * into acc from public.clinic_accounts where lower(email) = lower(btrim(coalesce(p_email, ''))) limit 1 for update;
  if acc.id is null then return; end if;
  if acc.reset_requested_at > private.now_utc() - interval '5 minutes' then return; end if;
  update public.clinic_accounts set reset_requested_at = private.now_utc() where id = acc.id;
  perform private.log_activity(jsonb_build_object('uid', acc.id, 'name', coalesce(nullif(acc.name, ''), acc.email), 'role', 'clinic'),
    acc.clinic_id, 'asked for a password reset', acc.email);
end $$;

-- As before (D-79), and now written to Activity.
create or replace function public.clinic_password_saved() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare acc public.clinic_accounts;
begin
  if auth.uid() is null or private.jwt_role() <> 'clinic' then
    raise exception 'permission-denied' using hint = 'Clinic login only.';
  end if;
  select * into acc from public.clinic_accounts where id = auth.uid() and status <> 'disabled' for update;
  if acc.id is null then raise exception 'permission-denied' using hint = 'This login cannot be used.'; end if;
  update public.clinic_accounts
     set password_set_at = private.now_utc(), status = case when status = 'invited' then 'active' else status end
   where id = acc.id;
  perform private.log_activity(jsonb_build_object('uid', acc.id, 'name', coalesce(nullif(acc.name, ''), acc.email), 'role', 'clinic'),
    acc.clinic_id, case when acc.password_set_at is null and acc.reset_requested_at is null then 'set its password'
                        else 'set a new password' end, acc.email);
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.clinic_reset_requested(text) from public;
grant execute on function public.clinic_reset_requested(text) to anon, authenticated;
