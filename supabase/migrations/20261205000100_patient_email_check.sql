-- D-88: the app asks, BEFORE it sends a login code, whether an email may sign in to the patient app.
-- A clinic or Super Admin login (a role in app_metadata) never can; until now the app sent the code, the person
-- typed it, and only then was signed out again, which wasted the email code limit.
--
-- Callable without a login (that is the point: nobody is signed in yet). It answers one yes / no and nothing else.
-- It does tell a stranger that an address is a staff login; a clinic's login email is not a secret to its own
-- patients, and the answer is the same one the app would give after the code.

create or replace function public.patient_email_allowed(p_email text) returns boolean
language sql security definer stable set search_path = '' as $$
  select not exists (
    select 1 from auth.users u
     where lower(u.email) = lower(btrim(coalesce(p_email, '')))
       and coalesce(u.raw_app_meta_data ->> 'role', '') <> '');
$$;

revoke all on function public.patient_email_allowed(text) from public;
grant execute on function public.patient_email_allowed(text) to anon, authenticated;
