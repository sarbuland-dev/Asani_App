// admin-clinic-login (D-52, phase 6): the Super Admin's clinic-login actions that need the Auth admin API.
//   create  (A-04): clinic + billing (SQL svc_create_clinic, status 'pending' until "Create clinic", D-76) → invite
//                   email → app_metadata {role: clinic, clinic_id} → clinic_accounts row. Anything that fails undoes
//                   what was made, so no login without a clinic.
//   change-email (D-76): invites the new address as the clinic's login and deletes the old login.
//   resend  (A-03): sends a "set your password" email again.
//   disable / enable (A-03): bans / unbans the login (it cannot sign in or refresh; current access tokens expire
//                   within the hour).
// Caller: a signed-in Super Admin (app_metadata.role = superAdmin), checked here from their JWT.
// Body: {action: 'create', clinic: {...A-04 fields, email, lat, lng}} | {action: 'resend'|'disable'|'enable', clinicId}
//       | {action: 'change-email', clinicId, email}.
// Errors: {error: code, message}; codes: unauthenticated, permission-denied, invalid-argument, email-taken, not-found, failed.
//
// Secrets: CLINIC_WEB_URL (the clinic web's address, e.g. http://localhost:8092). That URL must be in
// Auth → URL Configuration → Redirect URLs. Provided by Supabase: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY.
import { createClient } from 'npm:@supabase/supabase-js@2';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!;
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const WEB_URL = (Deno.env.get('CLINIC_WEB_URL') ?? 'http://localhost:8092').replace(/\/$/, '');
// The web uses #/ routes and reads the invite / reset link on its root page, then shows #/set-password.
const SET_PASSWORD = `${WEB_URL}/`;
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });
const fail = (status: number, error: string, message: string) => reply(status, { error, message });

const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });

const TAKEN = 'An account with this email already exists. To email this clinic again, open it and use "Send link again".';

/**
 * D-80: invites [email] as a NEW login, or says why not. For an address that was invited but never opened,
 * `inviteUserByEmail` does not fail: it hands back the EXISTING user. Using (and later deleting) that user destroyed
 * another clinic's login, so any existing account is refused BEFORE inviting, and a user that already belongs
 * somewhere is never touched.
 */
async function inviteNewLogin(email: string, name?: string): Promise<{ uid: string } | { refused: Response }> {
  const known = await admin.rpc('svc_email_has_account', { p_email: email });
  if (known.error) return { refused: fail(500, 'failed', `Could not check the email: ${known.error.message}`) };
  if (known.data === true) return { refused: fail(409, 'email-taken', TAKEN) };

  const invited = await admin.auth.admin.inviteUserByEmail(email, {
    redirectTo: SET_PASSWORD,
    ...(name === undefined ? {} : { data: { name } }),
  });
  if (invited.error || !invited.data.user) {
    const taken = /already (been )?registered|already exists/i.test(invited.error?.message ?? '');
    return {
      refused: taken
        ? fail(409, 'email-taken', TAKEN)
        : fail(500, 'failed', `Could not send the invite: ${invited.error?.message ?? 'unknown error'}`),
    };
  }
  // Someone else made it between the check and the invite: not ours, leave it alone.
  if (invited.data.user.app_metadata?.role) return { refused: fail(409, 'email-taken', TAKEN) };
  return { uid: invited.data.user.id };
}

/** Postgres raises the code as the message and the text as the hint (docs/10 §6b). */
function dbError(e: { message?: string; hint?: string } | null) {
  return fail(400, e?.message ?? 'failed', e?.hint ?? e?.message ?? 'Something went wrong.');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return fail(405, 'invalid-argument', 'POST only.');

  // ---- who is calling
  const auth = req.headers.get('Authorization') ?? '';
  const caller = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: who, error: whoErr } = await caller.auth.getUser();
  if (whoErr || !who.user) return fail(401, 'unauthenticated', 'Please log in again.');
  if (who.user.app_metadata?.role !== 'superAdmin') return fail(403, 'permission-denied', 'Super admin only.');
  const actor = who.user.id;

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, 'invalid-argument', 'Send JSON.');
  }
  const action = String(body.action ?? '');

  // ---- A-04 new clinic + its login
  if (action === 'create') {
    const c = (body.clinic ?? {}) as Record<string, unknown>;
    const email = String(c.email ?? '').trim().toLowerCase();
    if (!EMAIL.test(email) || email.length > 120) return fail(400, 'invalid-argument', 'Enter a valid clinic email.');

    // Before anything is made: a used address makes no clinic at all.
    const used = await admin.rpc('svc_email_has_account', { p_email: email });
    if (used.error) return fail(500, 'failed', `Could not check the email: ${used.error.message}`);
    if (used.data === true) return fail(409, 'email-taken', TAKEN);

    const made = await admin.rpc('svc_create_clinic', { p: { ...c, email }, p_actor: actor });
    if (made.error) return dbError(made.error);
    const clinicId = (made.data as { clinicId: string }).clinicId;

    const invited = await inviteNewLogin(email, String(c.name ?? ''));
    if ('refused' in invited) {
      await admin.rpc('svc_delete_new_clinic', { p_clinic_id: clinicId });
      return invited.refused;
    }
    const uid = invited.uid;

    const roled = await admin.auth.admin.updateUserById(uid, { app_metadata: { role: 'clinic', clinic_id: clinicId } });
    const attached = roled.error
      ? { error: roled.error }
      : await admin.rpc('svc_attach_clinic_login', {
          p_clinic_id: clinicId,
          p_uid: uid,
          p_email: email,
          p_name: String(c.ownerName ?? ''),
          p_actor: actor,
        });
    if (attached.error) {
      await admin.auth.admin.deleteUser(uid);
      await admin.rpc('svc_delete_new_clinic', { p_clinic_id: clinicId });
      return fail(500, 'failed', `Could not finish the clinic login: ${attached.error.message}`);
    }
    return reply(200, { clinicId, email });
  }

  // ---- D-76: the clinic's login moves to another email
  if (action === 'change-email') {
    const clinicId = String(body.clinicId ?? '');
    const email = String(body.email ?? '').trim().toLowerCase();
    if (!clinicId) return fail(400, 'invalid-argument', 'clinicId is required.');
    if (!EMAIL.test(email) || email.length > 120) return fail(400, 'invalid-argument', 'Enter a valid clinic email.');

    // No login to replace: say so before any email goes out.
    const current = await admin.rpc('svc_clinic_login_get', { p_clinic_id: clinicId });
    if (current.error) return dbError(current.error);

    // Invite the new address first: if that fails, the old login still works.
    const invited = await inviteNewLogin(email);
    if ('refused' in invited) return invited.refused;
    const uid = invited.uid;
    const roled = await admin.auth.admin.updateUserById(uid, { app_metadata: { role: 'clinic', clinic_id: clinicId } });
    const swapped = roled.error
      ? { error: roled.error, data: null }
      : await admin.rpc('svc_replace_clinic_login', { p_clinic_id: clinicId, p_uid: uid, p_email: email, p_actor: actor });
    if (swapped.error) {
      await admin.auth.admin.deleteUser(uid);
      return fail(500, 'failed', `Could not change the clinic login: ${swapped.error.message}`);
    }
    const oldUid = (swapped.data as { oldUid: string }).oldUid;
    const removed = await admin.auth.admin.deleteUser(oldUid);
    // The old login is already detached from the clinic; ban it if it could not be deleted.
    if (removed.error) await admin.auth.admin.updateUserById(oldUid, { ban_duration: '876000h', app_metadata: { role: 'removed' } });
    return reply(200, { ok: true, email });
  }

  // ---- A-03 resend / disable / enable
  if (action === 'resend' || action === 'disable' || action === 'enable') {
    const clinicId = String(body.clinicId ?? '');
    if (!clinicId) return fail(400, 'invalid-argument', 'clinicId is required.');
    const login = await admin.rpc('svc_clinic_login_get', { p_clinic_id: clinicId });
    if (login.error) return dbError(login.error);
    const { uid, email } = login.data as { uid: string; email: string };

    const res =
      action === 'resend'
        ? await admin.auth.resetPasswordForEmail(email, { redirectTo: SET_PASSWORD })
        : await admin.auth.admin.updateUserById(uid, { ban_duration: action === 'disable' ? '876000h' : 'none' });
    if (res.error) {
      // D-80: nothing is written to Activity for a link that was not sent.
      return /security purposes|rate limit/i.test(res.error.message)
        ? fail(429, 'too-soon', 'A link was just sent to this address. Wait one minute, then try again.')
        : fail(500, 'failed', res.error.message);
    }
    const ev = await admin.rpc('svc_clinic_login_event', { p_clinic_id: clinicId, p_event: action, p_actor: actor });
    if (ev.error) return dbError(ev.error);
    return reply(200, { ok: true, email });
  }

  return fail(400, 'invalid-argument', 'Unknown action.');
});
