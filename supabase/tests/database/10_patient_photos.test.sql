-- D-87: profile photos are private to the family (patient_photos + the private bucket "patient-photos").
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
set local asani.test_now = '2026-12-04 07:00:00+00';

select plan(23);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000000d1', 'd1@asani.test', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000d2', 'd2@asani.test', 'authenticated', 'authenticated');

-- the bucket
select is((select public from storage.buckets where id = 'patient-photos'), false, 'the bucket is private');
select is((select file_size_limit from storage.buckets where id = 'patient-photos'), 1048576::bigint, 'one photo is at most 1 MB');
select is((select allowed_mime_types from storage.buckets where id = 'patient-photos'), array['image/jpeg'], 'JPEG only');

-- ================================================================== owner d1
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000000d1", "role": "authenticated", "email": "d1@asani.test", "app_metadata": {}}';
select create_profile('Ali Raza', 34, 'male', '3001230001');
insert into patients (name, birth_year, gender, relation) values ('Shazia Begum', 1965, 'female', 'mother');
select set_config('asani.me', (select id from patients where relation = 'self'), true);
select set_config('asani.mother', (select id from patients where relation = 'mother'), true);

select throws_ok($$ select set_patient_photo(current_setting('asani.me')) $$, 'P0001', 'photo-missing', 'no file yet: the database refuses the entry');

select lives_ok($$ insert into storage.objects (bucket_id, name, owner)
                   values ('patient-photos', '00000000-0000-0000-0000-0000000000d1/' || current_setting('asani.me') || '.jpg', auth.uid()) $$,
                'owner uploads the photo of their own profile');
select is((set_patient_photo(current_setting('asani.me'))) ->> 'ok', 'true', 'the entry is saved once the file is there');
select is((select count(*)::int from patient_photos), 1, 'owner sees the entry');
select is((select count(*)::int from storage.objects where bucket_id = 'patient-photos'), 1, 'owner sees the file');

select throws_ok($$ insert into storage.objects (bucket_id, name, owner)
                    values ('patient-photos', '00000000-0000-0000-0000-0000000000d2/' || current_setting('asani.me') || '.jpg', auth.uid()) $$,
                 '42501', null, 'cannot write into another account''s folder');
select throws_ok($$ insert into storage.objects (bucket_id, name, owner)
                    values ('patient-photos', '00000000-0000-0000-0000-0000000000d1/not-a-profile.jpg', auth.uid()) $$,
                 '42501', null, 'cannot upload a photo for a profile that is not theirs');
select throws_ok($$ select set_patient_photo('not-a-profile') $$, 'P0001', 'not-found', 'unknown profile');

-- a second profile, then change the first photo
select lives_ok($$ insert into storage.objects (bucket_id, name, owner)
                   values ('patient-photos', '00000000-0000-0000-0000-0000000000d1/' || current_setting('asani.mother') || '.jpg', auth.uid()) $$,
                'photo for the mother');
select is((set_patient_photo(current_setting('asani.mother'))) ->> 'ok', 'true', 'entry for the mother');
select is((select count(*)::int from patient_photos), 2, 'two entries');

-- ================================================================== another account
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000000d2", "role": "authenticated", "email": "d2@asani.test", "app_metadata": {}}';
select is((select count(*)::int from patient_photos), 0, 'another account sees no entries');
select is((select count(*)::int from storage.objects where bucket_id = 'patient-photos'), 0, 'another account sees no files');
select throws_ok($$ select set_patient_photo(current_setting('asani.mother')) $$, 'P0001', 'not-found',
                 'cannot set a photo on someone else''s profile');

-- ================================================================== a clinic login
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000000d2", "role": "authenticated", "app_metadata": {"role": "clinic", "clinic_id": "x"}}';
select is((select count(*)::int from patient_photos), 0, 'a clinic sees no entries');
select is((select count(*)::int from storage.objects where bucket_id = 'patient-photos'), 0, 'a clinic sees no files');
select throws_ok($$ select remove_patient_photo('x') $$, 'P0001', 'unauthenticated', 'staff logins cannot use the photo functions');

-- ================================================================== owner again: remove and clean up
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-0000000000d1", "role": "authenticated", "email": "d1@asani.test", "app_metadata": {}}';
select is((remove_patient_photo(current_setting('asani.me'))) ->> 'ok', 'true', 'owner removes the entry');
select is((select count(*)::int from patient_photos), 1, 'one entry left');
update patients set status = 'deleted' where id = current_setting('asani.mother');
select is((select count(*)::int from patient_photos), 0, 'removing a profile drops its photo entry');

select * from finish();
rollback;
