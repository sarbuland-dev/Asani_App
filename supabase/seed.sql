-- Dev seed (D-52). No demo clinics, doctors or accounts (removed 2026-11-30): add clinics with the
-- Super Admin's "New clinic" on the clinic web; patients sign up in the app. The database tests make
-- their own data and roll it back.
-- Safe to run again.

insert into public.billing_settings (id) values ('billing') on conflict (id) do nothing;
