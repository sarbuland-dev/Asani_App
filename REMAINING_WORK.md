# Remaining work

Last updated: 2026-11-28. Only open items are listed here; finished work is in git history and PRD.md §9.
The backend is Supabase (D-52, `docs/10-supabase-migration.md`). Firebase is used only for FCM push.

The old Firebase items are **replaced by D-52** and were removed from this list: §2 Blaze plan, §3 Firebase
production project, §5 emulator rules tests and functions lint, §11 Firestore rules / TTL, and the Firebase
items of the old §6 (demo bridges, double triggers, functions engines), §7 (Cloud Functions, emulator runs,
Firebase console and Hosting) and §8 (emulator speed, findings already decided as D-21…D-24 and rebuilt in
Postgres). Section numbers are kept so older notes still point to the right place.

## 1. Push notifications (phone tests)
- [ ] Push on Supabase on a real phone: login → book → live queue → push, also with the app fully killed.
      Since 2026-11-28 the app registers with `register()` / `onRegistered` (Firebase Installation ID, D-61) and
      `send-push` (deployed to asani-dev the same day) sends to `fid`. **No real push to an ID has been seen yet.**
      This needs a new Android build.
- [ ] Follow-up reminder tap opens a pre-filled booking.
- [ ] Skip and clinic-cancel pushes on a real phone (D-23, D-34; QA-4b in docs/07).
- [ ] The Vivo's saved device token (22 Nov) is dead; it is replaced when the new build saves its ID.
- [ ] iPhone: not tested at all.
- [ ] With the app open, a cancel or skip push shows no in-app banner (the screens update live). Decide if it should.

## 2b. Profile photos (D-87)
- [ ] Try on a real Android phone and an iPhone: Camera and Gallery (permission asks, the photo fits and saves), the
      Family album, Change photo / Remove, and the first sign-up step. Photos are stored in Supabase (dev project), private.
- [ ] Account → Delete account does not list the photos on its panel (board P15 unchanged); the privacy page says they go.
- [ ] Offline: a photo that was never opened on this phone shows the initials until the phone is online (no disk cache).

## 3. Left from the 28 November QA run (`qa-bug-hunt/`, local only)
- [ ] Clinic QR / deep link (F-11): left out on purpose; waits for a real domain (Q-06).
- [ ] Support phone / WhatsApp number for the clinic Help page (it shows the support email only, D-73).
- [ ] A suspended clinic can only bulk-cancel on days already marked as leave, and has no cancel button for other
      future days (Upcoming has no actions, as for any clinic).
- [ ] **Privacy page** (D-71, D-73): before release add the responsible person or company and have the text
      checked.
- [ ] The app's short summaries say less than the page: reception can find profiles by phone number, and a clinic's
      activity history or walk-in records can keep a name after account deletion. Decide whether to change the wording.
- [ ] **Terms** link is still the `asani.app` placeholder (no Terms page yet).
- [ ] Opening without internet (D-74): test on a real phone (flight mode, and Wi-Fi with no internet; also after the
      app has been closed for over an hour, when the login needs renewing).
- [ ] Android's phone backup may include the saved tokens and the login; decide whether to exclude them.
- [ ] Not tested: a real phone (including Save to gallery and swipe back), iPhone, real TalkBack.

## 4. Launch preparation
- [ ] Crash reporting + basic analytics (PRD F-12).
- [ ] Privacy Policy and Terms pages, real domain for links (PRD Q-06).
- [ ] Play Store listing, screenshots, data-safety form; App Store later. **Postponed (2026-12-06, Sarbuland):** no store release for now; the app is shared as an APK (TESTER_INSTALL.md). The upload keystore is also postponed.
- [ ] Prod Supabase project in **Mumbai** (`ap-south-1`); dev landed in Tokyo, which is fine for dev only.
- [ ] Prod Firebase project for FCM; add `lib/firebase_options_prod.dart` and the prod
      `google-services.json` to `.gitignore` first (never commit).
- [ ] (Postponed with the stores) Release keystore (signing config is ready, docs/02-setup.md §7b; Sarbuland creates the keystore).
- [ ] Before the pilot: the free-plan pause risk (Pro plan or keep-alive) and backups.

## 5. Testing gaps
- [ ] Visit counts on the Family tab (cards and the D-65 summary) come from the latest 150 tokens the app loads on
      Supabase, so an account with more would show too few. Counting all visits needs a query or database function.
- [ ] No automated tests for the patient app's Supabase repositories or `PushService`
      (`tools/db-test/client-smoke.js` covers the main calls from outside; its first Realtime check can fail on a
      slow connection and pass on a rerun).
- [ ] `apps/clinic_web` tests cover only the basic queue rules and the suspended clinic, on demo data; no screen or
      Supabase tests.

## 7. Clinic web
- [ ] The Super Admin's 12-character minimum is checked on screen only (the server's minimum is 8, set 1 Dec). Check a
      real invite and reset email in an inbox with the new Asani wording.
- [ ] D-76 on asani-dev: apply migration `20261130000100`, deploy `admin-clinic-login`, and (dashboard, owner) set Site URL
      and redirect list to `http://localhost:8092`, Email OTP expiration 3600, and "1 hour" in the two code emails.
      Then try a real New clinic: invite, set password, Create clinic, edit, change email.
- [x] Admin login at /admin stays password only (D-94, 2026-12-06). Hosting serves `index.html` for every path
      (done: `vercel.json`). Use a long unique password.
- [ ] Board W-10b/W-10c (D-85): **Change doctor** in Set follow-up (needs a backend change: a follow-up with another doctor) and
      "Started 5:02 PM" in the session bar (store the session start time). Ask before building.
- [ ] Real print test on a thermal 80 mm printer and A5 with `--kiosk-printing`.
- [ ] Web domain / hosting (Q-W09).

## 8. App ↔ web
- [ ] Open question (from 2026-11-14): is anything else wanted for walk-ins in the app? Reception links them with
      **Link to app account** (D-52).

## 10. Payments (ON HOLD, 2026-11-22; ask before building)
- [ ] **Payment proof:** a reference form (method, amount, date, transaction ID, note), or a screenshot upload to
      Supabase Storage.
- [ ] **Defaulter reminder:** WhatsApp / Gmail buttons with the text ready, or an automatic email through Brevo
      (today the reminder is only recorded).
- [ ] **Bank details:** "How to pay" still has placeholder bank / IBAN / JazzCash numbers.
- [ ] Q-W05 grace / suspension days (7 and 15?), Q-W06 prices.

## 12. Clinic web and Super Admin UI
- [ ] Open question: does **Arrived & Print** still print the Asani clinic form (C-07), or nothing at all?
- [ ] Not checked yet on Supabase in Chrome: grace and suspended banners, Set password, Link to app account,
      Add doctor dialog, set follow-up dialog, "PIN locked" view. (2026-11-28: the clinic web's 30 database calls
      match the functions on asani-dev; the screens themselves need a signed-in browser.)
- [ ] Not checked yet (Super Admin): saving actions and dialogs, new clinic steps 2-4, Usage tab, 1180 px width,
      loading state on a slow connection, Supabase.
- [ ] Left out until they work (D-53): Send payment proof, Contact support button, Booked from reminder %,
      Excel export.
- [ ] Left out until they work (D-58): invoice numbers, payment proof screenshot, extension reason, reminder email
      preview, admin password / sign out everywhere, map picker.
- [ ] Build Super Admin notifications (D-93, board A-22 to A-22d, approved 2026-12-05): bell item and badge, page,
      live toast, clinic page landing with the outlined card. Needs a notifications table (or a view over PIN
      requests, payments, pilots and status) with read state, plus Realtime for the toast.
- [ ] Build the doctor weekly schedule as day tiles (D-95, board W-17, approved 2026-12-06): tiles with clock ring, tip,
      big clock editor (drag S / E, arrow keys, AM/PM, copy to days), off-day quick buttons, errors, Changed + Save bar.
      Check: block switching off a day with booked tokens (needs a count of future tokens on that weekday).

## 13. Supabase setup (Sarbuland; steps in docs/02 §2b)
- [ ] Auth settings: OTP 600 s and 6 digits, code-only email templates, Brevo SMTP; then log in on the phone with
      `BACKEND=supabase`.
- [ ] Auth URL Configuration (Site URL + redirect) and Invite / Reset email subjects; then a real "New clinic"
      with an invite email (needs Brevo).
- [ ] GitHub secret `SUPABASE_DB_URL` so CI runs the database tests.
- [ ] Android debug build of the patient app (only when Sarbuland asks).
- [ ] Optional: on the Supabase dev data only Shifa Family has no map location (the seed leaves one clinic without
      on purpose, to test "no distance"). Noor and Care Plus were old Firebase test data.
- [ ] Other open product questions: Q-03 booking window, Q-04 booking after the session starts, Q-05 max 5
      active tokens.

## 14. Go-live plan: move to asani-prod (decided 2026-12-06)
Order matters. `asani-dev` stays the test project; real clinics use `asani-prod`.
- [ ] 1. **Senior review on asani-dev** (web link + dev APK + review logins). Tell them it is a test system. No pushes to `main`
      or migrations while they test. After the review: fix what they found, then reset the test data on asani-dev.
- [ ] 2. **Create `asani-prod`** (Supabase dashboard, Mumbai `ap-south-1`, Free plan first, strong DB password kept in a
      password manager). Give the project ref; save the DB URL in `supabase/.db-url.prod.local` (git-ignored), never in chat.
- [ ] 3. Push all migrations to asani-prod (no seed, no test data); run the database checks; create the prod Super Admin login;
      deploy the Edge Functions and secrets (`send-push`, `admin-clinic-login`, `CLINIC_WEB_URL`); set Auth Site URL and redirect list.
- [ ] 4. Prod builds point at asani-prod (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `ENV=prod`); dev builds keep asani-dev.
      Deploy the prod web build to its own Vercel project (or switch the current one) and update the auto-deploy workflow.
- [ ] 5. Prod Firebase project for push (FCM) + prod `google-services.json` (never commit).
- [ ] 6. **Test prod yourself** (own test clinic + own phone), then delete the test clinic and test patient.
- [ ] 7. **Upgrade asani-prod to Pro ($25/month) before the first real clinic logs in** (daily backups, no pausing).
- [ ] 8. Crash reporting (Firebase Crashlytics) in the apps.
- [ ] 9. Terms page; name the responsible person or company on the privacy page; have the text checked.
- [ ] 10. Real-phone pass on the Redmi (new build) and **iPhone test before launch** (needs Apple Developer account, a Mac,
      TestFlight, APNs key in Firebase).
- [ ] 11. Pilot: 2 months free for the first clinics; watch crashes, load and Supabase usage; then decide pricing and payments.
