-- D-80: the clinic login function must know, BEFORE inviting, whether an address already has an account. For an
-- unopened invite Supabase hands back the existing user instead of an error, and the function then deleted it,
-- destroying another clinic's login. Also: "Send link again" is recorded only after the link really went out.

create or replace function public.svc_email_has_account(p_email text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.users u where lower(u.email) = lower(btrim(coalesce(p_email, '')))) $$;

-- The clinic's login, without writing anything (svc_clinic_login_event records an action after it happened).
create or replace function public.svc_clinic_login_get(p_clinic_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare acc public.clinic_accounts;
begin
  select * into acc from public.clinic_accounts where clinic_id = p_clinic_id;
  if acc.id is null then raise exception 'not-found' using hint = 'This clinic has no login yet.'; end if;
  return jsonb_build_object('uid', acc.id, 'email', acc.email);
end $$;

-- The New clinic wizard says "already used" at the email step instead of after the last button.
create or replace function public.admin_email_in_use(p_email text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare a jsonb := private.admin_actor();
begin
  return public.svc_email_has_account(p_email);
end $$;

revoke execute on function public.svc_email_has_account(text), public.svc_clinic_login_get(text),
  public.admin_email_in_use(text) from public, anon;
revoke execute on function public.svc_email_has_account(text), public.svc_clinic_login_get(text) from authenticated;
grant execute on function public.svc_email_has_account(text), public.svc_clinic_login_get(text) to service_role;
grant execute on function public.admin_email_in_use(text) to authenticated;
