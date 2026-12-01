#!/usr/bin/env node
// Phase 6 check of the admin-clinic-login Edge Function (D-52) against asani-dev, WITHOUT sending a real email:
//  - a patient login is refused (403), a bad email is refused (400),
//  - "create" with an @asani.test address: Supabase refuses to email it, and the function must undo the clinic it
//    already created (no clinic without a login),
//  - "resend" for a clinic without a login → not-found.
// Temporary password logins and rows are deleted afterwards. Usage: node tools/db-test/admin-login-smoke.js
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { Client } = require('pg');
const { createClient } = require('@supabase/supabase-js');

const root = path.resolve(__dirname, '..', '..');
const dbUrl = process.env.SUPABASE_DB_URL ?? fs.readFileSync(path.join(root, 'supabase', '.db-url.local'), 'utf8').trim();
const URL = 'https://lgnbxxcmogbbzmuqyrgu.supabase.co';
const KEY = 'sb_publishable_Hgin4aABXeUBXqu02QODMg_81Loge4G';
const ADMIN = { id: '00000000-0000-0000-0000-0000000007ad', email: 'smoke-admin@asani.test', meta: { provider: 'email', providers: ['email'], role: 'superAdmin' } };
const PATIENT = { id: '00000000-0000-0000-0000-0000000007a1', email: 'smoke-patient@asani.test', meta: { provider: 'email', providers: ['email'] } };
const PASSWORD = crypto.randomBytes(18).toString('base64url');
const CLINIC_NAME = 'Smoke Rollback Clinic';

let failures = 0;
const check = (ok, label, extra = '') => {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${label}${extra ? ` (${extra})` : ''}`);
  if (!ok) failures++;
};

const NO_LOGIN_ID = 'sm_no_login';

async function cleanup(pg) {
  await pg.query(`delete from public.clinics where name = $1`, [CLINIC_NAME]);
  await pg.query(`delete from public.admin_users where id = $1`, [ADMIN.id]);
  await pg.query(`delete from auth.users where id in ($1, $2) or email in ('rollback-smoke@asani.test', 'rollback-smoke-2@asani.test')`, [ADMIN.id, PATIENT.id]);
}

async function createLogin(pg, u) {
  await pg.query(
    `insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data,
       raw_user_meta_data, created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
     values ('00000000-0000-0000-0000-000000000000', $1, 'authenticated', 'authenticated', $2,
       extensions.crypt($3, extensions.gen_salt('bf')), now(), $4::jsonb, '{}', now(), now(), '', '', '', '')`,
    [u.id, u.email, PASSWORD, JSON.stringify(u.meta)],
  );
  await pg.query(
    `insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
     values (gen_random_uuid(), $1::text::uuid, $1::text, jsonb_build_object('sub', $1::text, 'email', $2::text), 'email', now(), now(), now())`,
    [u.id, u.email],
  );
}

async function call(u, body) {
  const c = createClient(URL, KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await c.auth.signInWithPassword({ email: u.email, password: PASSWORD });
  if (error) throw new Error(`sign-in ${u.email}: ${error.message}`);
  const res = await fetch(`${URL}/functions/v1/admin-clinic-login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: KEY, Authorization: `Bearer ${data.session.access_token}` },
    body: JSON.stringify(body),
  });
  return { status: res.status, body: await res.json().catch(() => ({})) };
}

(async () => {
  const pg = new Client({ connectionString: dbUrl, ssl: { rejectUnauthorized: false } });
  await pg.connect();
  try {
    await cleanup(pg);
    await createLogin(pg, ADMIN);
    await createLogin(pg, PATIENT);
    await pg.query(`insert into public.admin_users (id, email, name) values ($1, $2, 'Smoke Admin')`, [ADMIN.id, ADMIN.email]);

    let r = await call(PATIENT, { action: 'resend', clinicId: 'x' });
    check(r.status === 403 && r.body.error === 'permission-denied', 'a patient is refused', `${r.status} ${r.body.error}`);

    r = await call(ADMIN, { action: 'create', clinic: { email: 'not-an-email' } });
    check(r.status === 400 && r.body.error === 'invalid-argument', 'a bad email is refused', `${r.status} ${r.body.error}`);

    r = await call(ADMIN, { action: 'create', clinic: { email: 'x@asani.test', name: 'No Location' } });
    check(r.status === 400 && r.body.error === 'invalid-argument', 'missing fields are refused before anything is made', `${r.status} ${r.body.message}`);

    // D-76: the deployed function knows change-email (both are refused before any email is sent).
    r = await call(ADMIN, { action: 'change-email', clinicId: 'x', email: 'not-an-email' });
    check(r.status === 400 && /valid clinic email/i.test(r.body.message ?? ''), 'change-email checks the address', `${r.status} ${r.body.message}`);
    r = await call(PATIENT, { action: 'change-email', clinicId: 'x', email: 'x@asani.test' });
    check(r.status === 403 && r.body.error === 'permission-denied', 'a patient cannot change a clinic login', `${r.status} ${r.body.error}`);

    const clinic = {
      email: 'rollback-smoke@asani.test', name: CLINIC_NAME, area: 'Test', city: 'Lahore', address: 'Test road', phone: '042-0',
      lat: 31.5, lng: 74.3, printFormat: 'thermal80', planAfterPilot: 'basic', pilotDays: 30, monthlyFee: 3000, billingDay: 1,
      ownerName: 'Smoke Owner', ownerPhone: '03000000000',
    };
    r = await call(ADMIN, { action: 'create', clinic });
    const left = (await pg.query(`select count(*)::int n from public.clinics where name = $1`, [CLINIC_NAME])).rows[0].n;
    if (r.status === 200) {
      check(true, 'create worked (the invite email was accepted)', JSON.stringify(r.body));
      // D-76: it waits as 'pending'; then the login moves to another address and the old one is gone.
      const id = r.body.clinicId;
      const one = async (sql, args) => (await pg.query(sql, args)).rows[0];
      const made = await one('select status from public.clinics where id = $1', [id]);
      check(made?.status === 'pending', 'a new clinic is pending until Create clinic', made?.status);
      // D-80 (P1): the address of an invite nobody opened must never be reused, and nothing may be lost.
      const loginOf = async () => (await one('select string_agg(id::text, \',\') ids from public.clinic_accounts where clinic_id = $1', [id])).ids;
      const before = await loginOf();
      r = await call(ADMIN, { action: 'create', clinic: { ...clinic, name: CLINIC_NAME } });
      const copies = (await one('select count(*)::int n from public.clinics where name = $1', [CLINIC_NAME])).n;
      check(r.status === 409 && r.body.error === 'email-taken' && copies === 1 && (await loginOf()) === before,
        'a second clinic with an unopened invite\'s email is refused; the first keeps its login', `${r.status} ${r.body.error} clinics=${copies}`);
      await pg.query(`insert into public.clinics (id, name, city, status, lat, lng) values ('smoke_other', $1, 'Lahore', 'active', 31.5, 74.3)`, [CLINIC_NAME]);
      await pg.query(
        `insert into public.clinic_accounts (id, email, clinic_id, name, status) values ($1, 'smoke-admin@asani.test', 'smoke_other', 'X', 'invited')`,
        [ADMIN.id],
      );
      r = await call(ADMIN, { action: 'change-email', clinicId: 'smoke_other', email: 'rollback-smoke@asani.test' });
      const kept = (await one('select count(*)::int n from public.clinic_accounts where clinic_id in ($1, \'smoke_other\')', [id])).n;
      check(r.status === 409 && r.body.error === 'email-taken' && kept === 2 && (await loginOf()) === before,
        'changing another clinic to that email is refused; both keep their logins', `${r.status} ${r.body.error} logins=${kept}`);
      await pg.query(`delete from public.clinics where id = 'smoke_other'`);
      r = await call(ADMIN, { action: 'change-email', clinicId: id, email: 'rollback-smoke-2@asani.test' });
      check(r.status === 200, 'change-email worked', `${r.status} ${JSON.stringify(r.body)}`);
      const now = await one(
        `select (select string_agg(x.email, ',') from public.clinic_accounts x where x.clinic_id = $1) logins,
                (select count(*)::int from auth.users where email = 'rollback-smoke@asani.test') old_users,
                (select u.raw_app_meta_data->>'clinic_id' from auth.users u where u.email = 'rollback-smoke-2@asani.test') new_claim`,
        [id],
      );
      check(now.logins === 'rollback-smoke-2@asani.test' && now.old_users === 0 && now.new_claim === id,
        'one login, on the new address; the old one is deleted', JSON.stringify({ logins: now.logins, oldUsers: now.old_users }));
    } else {
      check(left === 0, 'invite refused → the half-made clinic was removed (no clinic without a login)', `${r.status} ${r.body.message}`);
    }

    // A clinic of our own with no login: using a real clinic would email its login a password link.
    await pg.query(`insert into public.clinics (id, name, city, status, lat, lng) values ($1, $2, 'Lahore', 'active', 31.5, 74.3)`, [
      NO_LOGIN_ID,
      CLINIC_NAME,
    ]);
    r = await call(ADMIN, { action: 'resend', clinicId: NO_LOGIN_ID });
    check(r.status === 400 && r.body.error === 'not-found', 'resend for a clinic without a login → not-found', `${r.status} ${r.body.error}`);
  } catch (e) {
    console.error('ERROR', e.message);
    failures++;
  } finally {
    await cleanup(pg).catch((e) => console.error('cleanup failed', e.message));
    await pg.end();
    console.log(failures ? `\n${failures} check(s) failed` : '\nPASS');
    process.exit(failures ? 1 : 0);
  }
})();
