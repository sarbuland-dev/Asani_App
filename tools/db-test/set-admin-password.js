#!/usr/bin/env node
// DEV ONLY (asani-dev): sets the Super Admin's password to one YOU type (D-75).
//   node tools/db-test/set-admin-password.js
// The password is typed twice and only * is shown (three tries). It is not printed, not saved to any file and not
// accepted as a command-line argument (that would keep it in the terminal history). Other signed-in browsers
// of this login are signed out.
const fs = require('node:fs');
const path = require('node:path');
const { Client } = require('pg');

const root = path.resolve(__dirname, '..', '..');
const DEV_REF = 'lgnbxxcmogbbzmuqyrgu';
const EMAIL = 'asanisupport@gmail.com';
// Anyone who knows the /admin address can try this login, so the password is the only protection.
const MIN_LENGTH = 12;

function askHidden(question) {
  return new Promise((resolve, reject) => {
    const input = process.stdin;
    if (!input.isTTY) return reject(new Error('Run this yourself in a terminal window, so the password can be typed hidden.'));
    process.stdout.write(question);
    let typed = '';
    const onData = (chunk) => {
      // Arrow keys and paste markers arrive as escape codes, not as typed text.
      for (const ch of chunk.replace(/\u001b(\[[0-9;]*[A-Za-z~])?/g, '')) {
        if (ch === '\r' || ch === '\n' || ch === '\u0004') {
          // The second half of a Windows line ending must not answer the next question.
          if (ch === '\n' && typed === '') continue;
          input.removeListener('data', onData);
          input.setRawMode(false);
          input.pause();
          process.stdout.write('\n');
          return resolve(typed);
        }
        if (ch === '\u0003') {
          process.stdout.write('\nCancelled. Nothing changed.\n');
          process.exit(130);
        }
        if (ch === '\u007f' || ch === '\b') {
          if (typed) {
            typed = typed.slice(0, -1);
            process.stdout.write('\b \b');
          }
        } else if (ch >= ' ') {
          typed += ch;
          process.stdout.write('*'); // shows that the key arrived, never what it was
        }
      }
    };
    input.setRawMode(true);
    input.setEncoding('utf8');
    input.resume();
    input.on('data', onData);
  });
}

/** Asks until two entries are good and equal; three tries. */
async function askNewPassword() {
  for (let attempt = 1; attempt <= 3; attempt++) {
    const password = await askHidden('New password: ');
    let problem = null;
    if (password.length < MIN_LENGTH) problem = `Too short: you typed ${password.length} characters, use at least ${MIN_LENGTH}.`;
    else if (password !== password.trim()) problem = 'Do not start or end with a space.';
    else if ((await askHidden('Type it again: ')) !== password) problem = 'The two did not match.';
    if (!problem) return password;
    console.log(`${problem}${attempt < 3 ? ' Try again.' : ''}`);
  }
  throw new Error('Nothing changed. Run the command again when you are ready.');
}

(async () => {
  const url = (process.env.SUPABASE_DB_URL ?? fs.readFileSync(path.join(root, 'supabase', '.db-url.local'), 'utf8')).trim();
  if (!url.includes(DEV_REF)) throw new Error('This tool only works on asani-dev.');

  console.log(`New password for ${EMAIL} (at least ${MIN_LENGTH} characters). Only * shows while you type.`);
  console.log('Type it only after "New password:" appears, then press Enter.');
  const password = await askNewPassword();

  const pg = new Client({ connectionString: url, ssl: { rejectUnauthorized: false } });
  await pg.connect();
  try {
    await pg.query('begin');
    const r = await pg.query(
      `update auth.users set encrypted_password = extensions.crypt($2, extensions.gen_salt('bf')), updated_at = now()
       where email = $1 and raw_app_meta_data->>'role' = 'superAdmin' returning id`,
      [EMAIL, password],
    );
    if (r.rowCount !== 1) throw new Error(`No Super Admin login ${EMAIL}. Nothing changed.`);
    await pg.query('delete from auth.sessions where user_id = $1', [r.rows[0].id]);
    await pg.query('commit');
    console.log('Done. Open the clinic website at /admin and use your new password.');
    console.log('The old line in tools/admin-scripts/dev-test-logins.local.txt no longer works.');
  } catch (e) {
    await pg.query('rollback').catch(() => {});
    throw e;
  } finally {
    await pg.end();
  }
})().catch((e) => {
  // Only our own message or the database's: never the values that were sent.
  console.error(e.message);
  process.exit(1);
});
