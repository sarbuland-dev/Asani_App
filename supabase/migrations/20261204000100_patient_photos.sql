-- D-87: profile photos, private to the family (board P17).
--
-- One JPEG per person in the private bucket "patient-photos", at  <login id>/<patient id>.jpg .
-- public.patient_photos says who has a photo and when it last changed, so the app can cache it.
-- Only the account that owns the profile can read or write either one. Clinics, other accounts and
-- the Super Admin cannot: not the table, not the files.

-- ---------------------------------------------------------------- who has a photo
create table public.patient_photos (
  patient_id text primary key references public.patients (id) on delete cascade,
  owner_uid  uuid not null references public.users (id) on delete cascade,
  updated_at timestamptz not null default now()
);
create index patient_photos_owner on public.patient_photos (owner_uid);

alter table public.patient_photos enable row level security;
revoke all on public.patient_photos from anon, authenticated;
grant select on public.patient_photos to authenticated;
create policy patient_photos_read_own on public.patient_photos for select to authenticated
  using (owner_uid = auth.uid() and private.is_patient());

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'patient_photos') then
    alter publication supabase_realtime add table public.patient_photos;
  end if;
end $$;

-- ---------------------------------------------------------------- the files
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('patient-photos', 'patient-photos', false, 1048576, array['image/jpeg'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- A path is the signed-in account's own: its login id as the folder, and (to read or write) the
-- file named after an active profile of that account.
create or replace function private.own_photo_path(p_name text, p_profile_must_be_active boolean) returns boolean
language sql stable set search_path = '' as $$
  select auth.uid() is not null
     and private.is_patient()
     and (storage.foldername(p_name))[1] = auth.uid()::text
     and (not p_profile_must_be_active or exists (
           select 1 from public.patients p
            where p.id = split_part(storage.filename(p_name), '.', 1)
              and p.owner_uid = auth.uid() and p.status = 'active'))
$$;
grant execute on function private.own_photo_path(text, boolean) to authenticated;

create policy patient_photos_files_read on storage.objects for select to authenticated
  using (bucket_id = 'patient-photos' and private.own_photo_path(name, true));
create policy patient_photos_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'patient-photos' and private.own_photo_path(name, true));
create policy patient_photos_files_update on storage.objects for update to authenticated
  using (bucket_id = 'patient-photos' and private.own_photo_path(name, true))
  with check (bucket_id = 'patient-photos' and private.own_photo_path(name, true));
-- Deleting stays possible after a profile was removed, so no photo is left behind.
create policy patient_photos_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'patient-photos' and private.own_photo_path(name, false));

-- ---------------------------------------------------------------- functions
-- Called after the app uploaded the file. The database checks that the file really is there.
create or replace function public.set_patient_photo(p_patient_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not private.is_patient() then
    raise exception 'unauthenticated' using hint = 'Please log in again.';
  end if;
  if not exists (select 1 from public.patients p where p.id = p_patient_id and p.owner_uid = v_uid and p.status = 'active') then
    raise exception 'not-found' using hint = 'This profile was not found.';
  end if;
  if not exists (select 1 from storage.objects o
                  where o.bucket_id = 'patient-photos' and o.name = v_uid::text || '/' || p_patient_id || '.jpg') then
    raise exception 'photo-missing' using hint = 'The photo was not uploaded. Please try again.';
  end if;
  insert into public.patient_photos (patient_id, owner_uid, updated_at)
  values (p_patient_id, v_uid, private.now_utc())
  on conflict (patient_id) do update set updated_at = excluded.updated_at;
  return jsonb_build_object('ok', true);
end $$;

-- The app removes the file itself (the storage API), then calls this.
create or replace function public.remove_patient_photo(p_patient_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not private.is_patient() then
    raise exception 'unauthenticated' using hint = 'Please log in again.';
  end if;
  delete from public.patient_photos where patient_id = p_patient_id and owner_uid = v_uid;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.set_patient_photo(text), public.remove_patient_photo(text) from public, anon;
grant execute on function public.set_patient_photo(text), public.remove_patient_photo(text) to authenticated;

-- A removed profile loses its photo entry (the app also deletes the file).
create or replace function private.drop_photo_of_removed_patient() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.patient_photos where patient_id = new.id;
  return null;
end $$;

create trigger patients_drop_photo after update of status on public.patients
  for each row when (new.status <> 'active') execute function private.drop_photo_of_removed_patient();
