-- D-79: "Create clinic" must wait until the clinic has really chosen its password. Supabase gives an invited login
-- a throw-away password as soon as its email link is opened (even by a mail scanner), so "has a password" is not
-- enough. The clinic web reports the real save.

alter table public.clinic_accounts add column password_set_at timestamptz;

create or replace function public.clinic_password_saved() returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or private.jwt_role() <> 'clinic' then
    raise exception 'permission-denied' using hint = 'Clinic login only.';
  end if;
  update public.clinic_accounts
     set password_set_at = private.now_utc(), status = case when status = 'invited' then 'active' else status end
   where id = auth.uid() and status <> 'disabled';
  if not found then raise exception 'permission-denied' using hint = 'This login cannot be used.'; end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_clinic_setup(p_clinic_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a jsonb := private.admin_actor();
  r record;
begin
  select x.email, x.status, u.email_confirmed_at is not null as opened, x.password_set_at is not null as has_password
    into r
    from public.clinic_accounts x join auth.users u on u.id = x.id
   where x.clinic_id = p_clinic_id;
  if r.email is null then raise exception 'not-found' using hint = 'This clinic has no login yet.'; end if;
  return jsonb_build_object('email', r.email, 'linkOpened', r.opened, 'passwordSet', r.has_password,
                            'disabled', r.status = 'disabled');
end $$;

revoke execute on function public.clinic_password_saved() from public, anon;
grant execute on function public.clinic_password_saved() to authenticated;
