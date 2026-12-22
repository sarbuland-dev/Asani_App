# PRD — Asani Patient App (Phase 1)

| | |
|---|---|
| **Product** | Asani: smart clinic token & live queue |
| **Document** | Product Requirements, Patient App |
| **Version** | 0.1 (draft) |
| **Date** | 2026-11-07 |
| **Owner** | Sarbuland |
| **Status** | Patient app in scope. Desktop app and super admin panel are later phases. |

---

## 1. Problem

In small private clinics in Pakistan, the queue is managed with a register or paper slips:

- Patients wait 1–2 hours without knowing when their turn will come.
- They cannot leave the clinic even briefly, in case they miss their turn.
- "I came first" disputes are common.
- Receptionists spend time answering phone calls about token numbers.
- Doctors have no clear data on patient load or returning patients.

## 2. Solution (this phase)

A **patient mobile app** that lets a patient:

1. Find a clinic → pick a doctor at that clinic, **or** pick a speciality → pick a doctor near them (D-31)
2. Book a token for themselves or a family member
3. See the live queue ("Now serving #7 · You are #11")
4. Get notified when their turn is near, so they can arrive on time
5. See their family's visit history and follow-ups

The clinic side (desktop app) comes next. Until then the queue is moved by a developer tool (`tools/queue-sim`), which writes exactly what the desktop app will write later.

## 3. Goals and non-goals

### Goals (Phase 1)
- G1: A patient can go from opening the app to holding a token in **under 60 seconds** (returning user).
- G2: Live queue position updates within **3 seconds** of the queue moving.
- G3: Queue notifications reach the patient reliably on Android (including Xiaomi/MIUI) and iOS.
- G4: Family members are booked under their own name, not the account owner's.

### Non-goals (Phase 1)
- Clinic desktop app, receptionist screens, printing (Phase 2)
- Super admin panel, invoices, subscriptions, activity logs (Phase 3)
- Payments inside the app (patients never pay)
- Medical records, prescriptions, diagnosis (Stage 3, needs consent and legal review)
- ~~Direct doctor search across clinics~~: now **in scope** as search by speciality (D-31, F-13). Free-text doctor-name search is still not built.
- Urdu UI (decided: English only)
- SMS/WhatsApp tokens, AI features

## 4. Users

| User | Description | Phase 1 needs |
|---|---|---|
| **Account owner** | Person who logs in with their phone number. Often books for parents/children. | Fast booking, clear notifications |
| **Patient (profile)** | The person who will see the doctor. May never use the app (e.g. elderly mother). | Correct name/age/gender on token |
| **Clinic staff** | Receptionist/doctor | Not in this phase. Represented by `queue-sim`. |

Design for older and less tech-comfortable users: large text, few steps, clear status.

## 5. Features and requirements

Priority: **P0** = MVP must-have · **P1** = in Phase 1 if time allows · **P2** = later

### F-01 Email code login (P0) (D-52, was phone OTP)
- On the very first launch, three short intro pages explain the app before login; they can be skipped and are not shown again (D-29).
- **"Continue with email"**: the user enters an email and receives a **6-digit code** by email (Supabase email OTP; no password, no magic link). The code is valid **10 minutes**.
- Resend after 60 seconds, at most 3 times per login. Clear error messages for invalid email, wrong code, expired code, too many attempts and no internet.
- First login ("Tell us about you"): **name, age, gender and mobile number** (`+92 3XX XXXXXXX`), accept the **Terms and Privacy Policy** (checkbox, links). A `self` patient profile is created from this (D-15). The back arrow at the top signs out, to use another email (D-62).
- The mobile number is **required but not verified** (`phoneVerified = false`). **One phone = one app account**: a number already used by another account shows "This number is already used by another Asani account" (`phone-taken`). The field accepts `3001234567`, `03001234567`, `923001234567` and `+92 300 1234567`.
- The number can be changed later in **Account → Mobile number** (same checks; the account's family profiles get the new number).
- **No auto-linking**: walk-in profiles a clinic created with the same number are **not** attached on login (the number is not verified). Reception links them in person (D-52, phase 6).
- Clinic or Super Admin logins cannot use the patient app (they are signed out).
- Session persists; the user stays logged in until logout.

**Acceptance:** valid email + correct code → profile setup (first time) or Home. Wrong code → error, can retry. Returning user is not asked for details again. A number already on another account is refused.

### F-02 Clinic search and discovery (P0)
- Search has two tabs: **Clinics** | **Doctors** (D-31). Both use the selected city. This feature (F-02) is the **Clinics** tab and stays exactly as it is; the Doctors tab is F-13.
- Home shows: search bar, **active token banner** (if any), **Recent clinics** (where the user booked before, latest first, max 5), then **All clinics** in the user's city.
- City: **Lahore only for now** (D-64). The city pill opens a sheet that says Asani is in Lahore for now; no other city can be picked.
- Search matches clinic **name** or **area** (case-insensitive, partial match).
- Only clinics with status `active`, `pilot` or `grace` are listed. `suspended` clinics are hidden from search but still visible in Recent with a "Online booking not available" state.
- Clinic card: name, area, number of doctors, "Open today" / "Closed today".

**Acceptance:** typing "shifa" shows "Al-Shifa Clinic"; typing "johar" shows clinics in Johar Town.

### F-03 Clinic page and doctor selection (P0)
- Shows clinic name, address, phone (tap to call), and the **list of active doctors**.
- Each doctor card shows: name, speciality, today's timing, availability badge and **live queue** (now serving, number waiting, estimated wait).
- Availability states: `Available today`, `Not started yet` (session later today), `On leave today`, `Not available today` (no schedule), `Tokens full`.
- The clinic page **always shows**, also when the clinic has only one doctor (D-66); booking starts when the patient taps **Book token**.
- Speciality is shown with its patient label, e.g. "Heart (Cardiologist)" (fixed list, F-13).
- If the doctor is linked to the same doctor at another Asani clinic (F-14), the card shows "Also sits at: {clinic} · {days/timing}", tappable.
- Patients can also find doctors across clinics by **speciality** (F-13, D-31).

### F-04 Book a token (P0)
Flow: **Doctor → Who is the patient? → Date → Confirm → Token**

1. **Who is the patient?** List of the account's profiles (Self first). Option "+ Add family member" (F-07 form inline).
2. **Date:** Today + the next days allowed by the doctor's `bookingWindowDays` (default 7). Days with no schedule, leave, or full tokens are disabled with a reason.
3. **Confirm:** clinic, doctor, patient name, date, expected token number not shown (assigned on confirm).
4. On confirm, the app calls `bookToken`. On success show the **Token screen** with the assigned number.

**Business rules (enforced in `bookToken`):**
- BR-1: Clinic status must be `active`, `pilot` or `grace`.
- BR-2: Doctor must be active, scheduled that day, and not on leave.
- BR-3: Same-day booking is allowed until the doctor's session **end time**.
- BR-4: Tokens for a doctor/day cannot exceed `maxTokensPerDay`.
- BR-5: One patient profile can hold only **one active token per doctor per day**. (Active = `booked`, `arrived`, `called`, `onHold`.)
- BR-6: One account can hold at most **5 active tokens in total** (abuse protection).
- BR-7: Token numbers are sequential per doctor per day, starting at 1, shared with walk-ins (future desktop).

**Acceptance:** two users booking the same doctor at the same moment never get the same number.

### F-05 Live token screen (P0)
- Big token number, patient name, doctor, clinic, date.
- Live: **Now serving #N**, **patients ahead of you**, **estimated wait** (= patients ahead × doctor's `avgConsultMinutes`, shown as "about 25 min").
- Status chip: Booked · Arrived · Called (your turn) · Completed · Cancelled · No-show · Skipped · On hold.
- **QR code** of the token ID (the receptionist will scan it in the desktop phase).
- Actions: **Cancel token** (only while `booked` or `arrived`, with confirmation), **Call clinic**, **Directions** (opens maps at the clinic location, which every clinic now has, D-31).
- Session states: "Doctor has not started yet", "Queue paused", "Session ended".
- Updates in real time via Firestore streams.

### F-06 Queue notifications (P0), fixed decision
For each token with status `booked` or `arrived`, the account owner receives:

| Step | Trigger | Title | Body |
|---|---|---|---|
| 1 | 3 patients ahead | "3 patients ahead of you" | "Token #11 · Dr. Ayesha Malik. Please start heading to the clinic." |
| 2 | 2 patients ahead | "2 patients ahead of you" | "Token #11 · Dr. Ayesha Malik" |
| 3 | 1 patient ahead | "You're next" | "Token #11 · Please be at the reception." |
| 4 | Token status → `called` | "Your turn now" | "Token #11 · Please go to Dr. Ayesha Malik." |

Rules:
- N-1: "Ahead" = number of tokens for the same doctor/day with a **lower number** and status `booked`, `arrived` or `onHold`, plus none for the patient currently `called`. (Cancelled, completed, skipped, no-show do not count.)
- N-2: Each step is sent **at most once** per token (tracked in `token.notified`).
- N-3: If the queue jumps (e.g. from 4 ahead to 1 ahead), send **only** the step that now applies and mark skipped steps as done. Max 4 queue notifications per token.
- N-4: A token booked when fewer than 3 are already ahead gets only the step that applies at that moment (e.g. booked with 2 ahead → starts at step 2).
- N-5: Notifications go to the **account owner** (`bookedByUserId`), on all their registered devices.
- N-6: Tapping a notification opens that token's live screen.
- N-7: No queue notifications for walk-in tokens without an app account (future SMS).
- N-8 (D-34): When the clinic **skips** a token, the account owner gets **one** push: "You missed your turn" · "Token #11 · Go to reception to be called next." Sent at most once per token (`skipNotifiedAt`). It is **outside** the 4 queue notifications.
- N-9 (D-35): Exception to N-2: if a token that already got "Your turn now" is skipped, it gets **one** more "Your turn now" when it is called again (recall, or Next after checking in again). At most once per token (`turnRepeatUsed`).
- N-10 (D-39): 0 ahead counts as step 3 ("You're next") when a patient is with the doctor (a `called` token on that doctor/day).
- N-11 (D-38): undoing the Next that called a token sends nothing and allows one more "Your turn now" (shares `turnRepeatUsed` with N-9).

### F-07 Family profiles (P0)
- Account owner can add, edit and remove patient profiles: **name, age, gender, relation** (Self, Mother, Father, Spouse, Son, Daughter, Brother, Sister, Other). Optional: patient's own phone.
- Age is entered in years and stored as `birthYear`.
- Duplicate warning: when adding a profile whose name closely matches an existing one on the same account, show "Looks like *Shazia Begum* already exists. Use that instead?"
- "Self" profile cannot be removed.
- Removing a profile is a soft delete (`status: deleted`); its history is kept for clinics.
- Merging profiles: **not in Phase 1** (see Decisions log).
- **Family summary** (D-65): above the profiles, completed visits as a bar per member, plus the family's live tokens and pending follow-ups.

### F-08 Visit history (P0)
- Per profile: list of past tokens: date, clinic, doctor, token number, status, wait time.
- "My Tokens" tab: **Active** and **Past** tokens across all profiles.

### F-09 Follow-ups (P1)
- Created by clinic staff (desktop phase); in Phase 1 they are created by the admin script for testing.
- Patient sees upcoming follow-ups on Home and in the profile.
- Reminders: **1 day before** and **on the due date morning** (max 2), at 9:00 AM PKT.
- Tapping a reminder opens booking **pre-filled** with clinic, doctor, patient and date; the user only confirms.
- Statuses: `pending`, `booked`, `done`, `missed`.

### F-10 Account and settings (P0)
- Edit own name. View phone number (read-only).
- Notification permission status + "Open settings" shortcut.
- Links: Privacy Policy, Terms, Contact support.
- **Delete account** (required by Google Play and the App Store): confirmation, then `deleteAccount` function removes the user, devices and app-created profiles' personal fields; clinic visit records are anonymised.
- Logout.

### F-11 Clinic QR deep link (P1)
- `https://asani.app/c/{clinicId}` opens the clinic page directly (after login if needed). Clinics will display this QR at reception.

### F-12 Crash reporting and basic analytics (P0)
- Crashlytics on. Analytics events: `login_success`, `token_booked`, `token_cancelled`, `notification_opened`, `doctor_search` (speciality key only). No personal data in events.

### F-15 Notifications list (P1) (D-45)
- Home header: bell with the unread count → **Notifications** (S-19): every push of the last 30 days, newest first (title, text, time).
- Saved by the backend with every push (`users/{uid}/notifications`), even if the push was blocked or alerts are off.
- Opening the list marks all read (`users.notificationsSeenAt`); a tap opens the token, or booking for follow-ups / clinic cancel.

### F-13 Search by doctor speciality (P0) (D-31)
Flow: **Search → Doctors tab → speciality chip → doctor card → booking for that clinic + doctor** → the same steps as F-04 (patient, date, confirm) with the same rules (BR-1..BR-7).

- The **Doctors** tab shows speciality **chips** only; there is **no free-text** doctor search.
- Only doctors who are `active`, at clinics with status `active`, `pilot` or `grace`, in the **selected city**, are shown. Each doctor has **one** speciality (D-33).
- Doctors **not available today** (no schedule, on leave, full, session ended) are shown **greyed at the end** with **Book another day** (D-33).
- Doctors at clinics **without a location** are shown after the others, without distance (D-33).
- **Fixed speciality list** (the clinic picks one from a picker, never free text):

| Key | Patient label | Icon (Material Symbols) |
|---|---|---|
| `generalPhysician` | General Physician | `stethoscope` |
| `child` | Child Specialist | `child_care` |
| `heart` | Heart (Cardiologist) | `cardiology` |
| `teeth` | Teeth (Dentist) | `dentistry` |
| `skin` | Skin (Dermatologist) | `dermatology` |
| `womensHealth` | Women's Health (Gynecologist) | `gynecology` |
| `eye` | Eye (Eye Specialist) | `ophthalmology` |
| `ent` | Ear Nose Throat (ENT) | `hearing` |
| `bones` | Bones & Joints (Orthopedic) | `orthopedics` |
| `diabetes` | Diabetes & Hormones (Endocrinologist) | `glucose` |
| `stomach` | Stomach & Liver (Gastro) | `gastroenterology` |
| `chest` | Chest & Lungs (Pulmonologist) | `pulmonology` |
| `kidney` | Kidney (Nephrologist) | `nephrology` |
| `brain` | Brain & Nerves (Neurologist) | `neurology` |
| `mentalHealth` | Mental Health (Psychiatrist) | `psychology` |
| `physio` | Physiotherapy | `physical_therapy` |
| `other` | Other | `medical_services` |

- **Order: nearest clinic first**, by the distance from the patient's location to `clinics.location`. Distance is calculated **in the app** for the selected city's doctors (no server geo-query).
- **Location permission** is asked the **first time** the Doctors tab is opened, after a short primer (DESIGN S-18). If it is denied or unavailable: doctors in the **same area** as the patient's last-used area come first, then the rest of the city (A–Z by area); no distance is shown.
- **Doctor card** shows: name, speciality label, clinic name + area + **distance** ("2.4 km"), **available today** or not, today's timing, **tokens booked / max** ("18 of 40"), **now serving** and **estimated wait** (same numbers as F-03).
- The patient can book for **today or a future date** (same date rules as F-04).
- One card per doctor **group** (F-14): the nearest clinic is the main card.
- Empty: "No {label} doctors on Asani in {city} yet." + [Search clinics].

**Acceptance:** with location on, picking "Heart (Cardiologist)" lists heart doctors in Lahore, nearest clinic first; tapping a card opens booking for that clinic and doctor.

### F-14 Same doctor at two clinics (P0) (D-32)
- If one doctor works at two (or more) Asani clinics **in the same city** and the records are **linked** by the Super Admin, the Doctors tab shows **one card**. The nearest clinic is the main one; below it: **"Also sits at: {clinic} · {days/timing}"**, one line per other **same-city** clinic (D-33), each **tappable to book there**.
- The same "Also sits at" line appears on the doctor card of the clinic page (F-03).
- Each clinic keeps its **own** doctor record, queue, timings, token letter and numbering; linking only groups the cards (`doctorGroupId`).
- Until linked, the doctor shows as **separate cards**. Linking never blocks booking.
- How records get linked (Super Admin, clinic web A-09): the system **suggests**, it never links on its own.

**Acceptance:** after the Super Admin links Dr. X at Clinic A and Clinic B, the Doctors tab shows one Dr. X card with "Also sits at: Clinic B"; after Unlink it shows two cards again.

## 6. Non-functional requirements

| Area | Requirement |
|---|---|
| Performance | Cold start < 3 s on a mid-range Android (Redmi). Home first content < 1.5 s on 4G. |
| Real-time | Queue updates on screen ≤ 3 s after a change. |
| Offline | Show last known data with an "Offline, showing last update at 4:32 PM" banner. Booking requires internet. |
| Devices | Android 8.0+ (API 26+), iOS 15+. Phones only; no tablet layout in Phase 1. |
| Accessibility | Text scaling up to 1.3× without broken layouts; tap targets ≥ 48 dp; colour is never the only signal. |
| Privacy | Collect minimum data; no medical data; see docs/04. |
| Reliability | `bookToken` must never assign duplicate numbers. |
| Cost | Stay on Firebase Blaze with budget alerts; phone OTP is the main variable cost. |

## 7. Success metrics (pilot)

- % of a pilot clinic's patients who book via the app
- Average time from app open to token booked
- Notification delivery/open rate
- Reduction in token-related phone calls (reported by the clinic)
- Token cancellation and no-show rates

## 8. Dependencies

- A Firebase project on the **Blaze** plan (phone auth SMS + Cloud Functions).
- Apple Developer account + a Mac (or cloud Mac CI) for iOS builds, push (APNs) and phone auth.
- Google Play Console account.
- A hosted Privacy Policy and Terms page before store release.

## 9. Decisions log

| # | Date | Decision |
|---|---|---|
| D-01 | 2026-11-07 | Product name is **Asani** (was ClinicQ). |
| D-02 | 2026-11-07 | Patient app in Flutter for **Android and iOS**. |
| D-03 | 2026-11-07 | Flow is clinic first → doctor. **No direct doctor search.** *(Replaced by D-31.)* |
| D-04 | 2026-11-07 | Queue notifications: **3, 2, 1 ahead + "Your turn now"** (4 total). |
| D-05 | 2026-11-07 | English only. |
| D-06 | 2026-11-07 | Clinic side will be a **Windows .exe**. Exact technology **not confirmed** (FlutterFire on Windows is development-only). Build order: app → desktop → super admin. |
| D-07 | 2026-11-07 | Clinic staff will log in with **phone/username + password**. |
| D-08 | 2026-11-07 | Phone number identifies the family account; each patient is a profile. Profile merge is postponed. |
| D-09 | 2026-11-07 | Printed slip is produced on patient **arrival** by the desktop app (Phase 2). |
| D-10 | 2026-11-07 | Any unclear behaviour must be **confirmed with Sarbuland before building**. |
| D-11 | 2026-11-10 | Patient app first built against an in-app **demo backend** (`lib/data/demo/`) that mirrors `bookToken`, `cancelToken`, `onTokenWrite` and queue-sim. Firebase replaces it behind the same repository interfaces. |
| D-12 | 2026-11-10 | App icon and logo: the lowercase **"a" monogram with a small plus** (logo concept 06), as in the UI design. |
| D-13 | 2026-11-10 | Token numbers are shown with the doctor's letter, e.g. **A-11** (`doctors.tokenPrefix`), as in the UI design. Numbering is still per doctor per day. |
| D-14 | 2026-11-10 | The live token screen shows the token code instead of a QR code (UI design). QR returns with the desktop app if reception needs scanning. |
| D-15 | 2026-11-10 | First login asks **name, age and gender** (asani_auth screens), so the Self profile is complete for booking. |
| D-16 | 2026-11-11 | **Intro pages** (S-00): three skippable pages on first launch only, before phone login. Stored on the device, not in Firestore. |
| D-17 | 2026-11-12 | Until the dev project is on **Blaze**, Cloud Functions run on the **local Functions emulator** against the dev database (`USE_FUNCTIONS_EMULATOR=true`). `bookToken` / `cancelToken` and `tools/queue-sim` also update `day.activeNumbers` in their transaction, because Firestore triggers (`onTokenWrite`) do not fire from the live database into the emulator. |
| D-18 | 2026-11-12 | **Queue alerts on/off is account-wide** (`users.queueAlertsEnabled`), so turning it off on one phone turns it off everywhere. Intro, primer and notification permission stay per phone. Account shows "On" only when the account switch is on **and** this phone allows notifications. |
| D-19 | 2026-11-12 | Queue notifications are sent by one shared function (`functions/src/queue/notify.ts`), called by `bookToken`, `cancelToken`, the `onTokenWrite`/`onQueueDayWrite` triggers (Blaze) and `tools/queue-sim` (until Blaze). Token labels in alerts use the doctor's letter: "Token A-11" (D-13). The primer's "Allow" opens the phone's own permission popup; if the phone says no, the app offers to open the phone's settings. |
| D-20 | 2026-11-12 | Booking a doctor for a patient with a **pending follow-up** with that doctor marks the follow-up `booked` (any date) and the token gets `source: followUp`. Until Blaze, the 9 AM follow-up reminders are run by hand with `tools/admin-scripts/run-followup-reminders.js` (same code as the scheduled function). |
| D-21 | 2026-11-14 | **Old tokens are closed automatically.** A job runs every night at **3:00 AM Pakistan time** and closes only tokens whose date is **before today** (clinics may run past midnight): *Booked* → **No-show**; *Arrived*, *On hold* and *Called* → **Completed**. Every token it changes gets `autoClosed: true` so reports can tell them apart. Skipped, Completed, Cancelled and No-show are left as they are. |
| D-22 | 2026-11-14 | **Walk-in of an app user is linked to the app.** At the clinic web, typing the **full phone number** shows that number's family profiles from **any** clinic, but **only name, relation, age and gender**; visits and history from other clinics are never shown. A partial number or a name still searches only this clinic's patients. The full-number lookup goes through a **Cloud Function** with a **rate limit per clinic** (not direct Firestore reads; default 30 lookups per 10 minutes). When staff pick a profile, this `clinicId` is added to the patient's `clinicIds`, the token gets the account in `patientOwnerUid`, the app lists it in My Tokens and queue alerts go to that account. |
| D-23 | 2026-11-14 | **Clinic cancel notification** (closes Q-W08). When the clinic cancels a token (one token or a leave-day bulk cancel), the account gets a push: "Token A-5 cancelled by Al-Shifa Clinic: {reason}". Tapping it opens booking for the **same clinic and doctor** ("Book another day"). The app shows "Cancelled by clinic · {reason}" and the slip shows the **CANCELLED** stamp. No push for No-show. This push is **separate** from the 4 queue notifications (F-06), which stay at max 4 per token. |
| D-24 | 2026-11-14 | **Next follows the token number** (closes Q-W03). Next calls the **lowest number** among Booked and Arrived. If that token is not Arrived, the receptionist sees "A-7 has not arrived. **Skip** / **Call anyway**". A **Skipped** patient who checks in later is called **right after the patient now with the doctor**. The 3-2-1 alerts keep counting by token number, as now. |
| D-25 | 2026-11-14 | **Splash on every launch.** S-01 (logo, "asani", tagline on teal) stays about **1.5 s** on every app start, longer only while login state loads. The Android system splash (before Flutter) is the same teal with the white "a" mark, also on Android 12+. A notification tap that opens a token is not held back. |
| D-26 | 2026-11-14 | **Arrived only after the slip check.** On the clinic web every "Arrived" (board row, token panel, check-in by code) opens the check-in dialog with the patient's token slip; the token is marked Arrived and the form printed only when the receptionist confirms **"Slip matches · Arrived & Print"**. The row/panel button is called **Check in**. |
| D-27 | 2026-11-14 | **Closed now + session over.** A clinic shows **"Closed now"** (not "Open today") once every doctor working today is past their session end time; "Open now" is the search filter. A today token leaves **Active** (Home banner, My Tokens) **1 hour after its doctor's session end time**, or when the clinic ended the session; it then shows under Past as **"Session over"** until the 3 AM job (D-21) closes it. |
| D-28 | 2026-11-14 | **Intro pages removed** (replaces D-16). App start is Splash (S-01) → phone login, or Home when signed in. *(Replaced by D-29.)* |
| D-29 | 2026-11-17 | **Intro pages back** (replaces D-28), in the **"Bold type"** style: three skippable pages on the first launch only, before phone login ("Book your token." · "Wait at home." · "Go when called."). Stored on the device (`introSeen`). |
| D-30 | 2026-11-17 | **New brand colours.** Logo is forest green `#004741` + cream; the app uses palette **"Monochrome green"** (shades of `#004741`). **Dark mode is approved** (closes Q-07); it follows the phone's setting, no in-app switch. Built screen by screen after the light palette. |
| D-31 | 2026-11-19 | **Search by doctor speciality** (replaces D-03). Search has two tabs, **Clinics** \| **Doctors**, both for the selected city. Doctors tab: **speciality chips only** (no free text), from a **fixed list** with patient labels + icons (F-13); the clinic web picks speciality from a picker. Only doctors at Asani clinics. **Nearest clinic first** (patient's location, distance computed in the app); location permission is asked the first time the Doctors tab is used; if denied, same area first, then the rest of the city. Card: name, speciality, clinic + area + distance, available today, timing, booked/max, now serving, estimated wait; book today or a future date with the normal flow. Search by Clinic is unchanged. `clinics.location` becomes **required** (onboarding + clinic settings). |
| D-32 | 2026-11-19 | **Same doctor at two clinics = one card.** Linked doctor records share `doctors.doctorGroupId`; the nearest clinic is the main card, others show as "Also sits at: {clinic} · {timing}" (tappable). Each clinic keeps its own record, queue, timings and letter. Clinic web "Add doctor" gets an **optional PMDC number** (loose format check, e.g. `12345-P`; admin-only storage, D-33). A doctor is bookable **immediately**; linking never blocks. The system **never links automatically**: it creates **suggestions** for the Super Admin (strong = same PMDC at different clinics; weak = same normalised name + same speciality at different clinics). Super Admin: "Possible same doctor" list, side by side, **Link** / **Not the same** (remembered, never suggested again); linked records can be **Unlinked**. Link, Not the same and Unlink go into the activity log. |
| D-33 | 2026-11-19 | **Doctor search details** (closes Q-08..Q-14). **One** speciality per doctor. Doctors **not available today** are shown **greyed at the end** with "Book another day". Old free-text specialities are **mapped by a script**; unknown → `other`, flagged for the clinic. Clinics **without a location**: their doctors come **last, without distance**. "Also sits at" lists **same-city** clinics only. **PMDC number** lives in `doctors/{id}/private/admin`: the clinic writes it through `saveDoctor`, **only the Super Admin can read it**, patients never receive it. **Unlink = Not the same**: that pair is never suggested again. Approved dependencies: `geolocator` (permission text: "Asani uses your location to show clinics and doctors near you.") and Material Symbols icons. Roles: UI by Claude; backend (functions, rules, indexes, migration, native permission setup) by the integration side, task list in `docs/09-doctor-search-integration.md`. |
| D-34 | 2026-11-21 | **Push when skipped.** When the clinic skips a token, the patient's account gets one push: "You missed your turn · Token #11 · Go to reception to be called next." Sent **once per token** (claim `skipNotifiedAt`, then send, like D-23). Tap opens the token screen. **Outside** the 4 queue notifications (N-8). |
| D-35 | 2026-11-21 | **Skipped is a paused state in the app**, and one repeat "Your turn now". The token stays under **Active** with an amber card "Your turn passed · Go to reception. You'll be called right after the patient now with the doctor."; the slip stays, no "Book again". After the patient checks in again (`priorityAt` set), the app shows **"You're next · called right after the current patient"** instead of the number count. Exception to N-2: on recall, **one** extra "Your turn now" push, max once per token (`turnRepeatUsed`, N-9). Clinic web: re-checked-in Skipped patients are listed right after the Called patient with a **"Next up"** label. |
| D-36 | 2026-11-21 | **Logo loading indicator.** The plain circular spinner is replaced everywhere (both apps) by `AsaniLoader` in `asani_ui`, option **A "Draw"**: the logo "a" bowl, then the stem, write themselves like a pen, hold, then wipe away (2.4 s loop). Logo colours only (green on cream, cream on green); shown still when the phone asks for reduced motion. Full-screen waits show it over a **blurred** placeholder of the screen, with the message at the bottom (`LoadingScreen`). |
| D-37 | 2026-11-22 | **On hold in the app.** A token the reception puts **On hold** stays under **Active** with an amber note "You're on hold · The reception paused your turn. You'll be called when they're ready." No queue numbers and **no push**. |
| D-38 | 2026-11-22 | **Undo last Next.** If the clinic undoes the Next that called a patient, **no push** is sent; the app simply shows the queue again. When the patient is really called, they get **"Your turn now" once more** (the same one-time repeat as D-35, `turnRepeatUsed`). |
| D-39 | 2026-11-22 | **"You're next" at 0 ahead** (closes the open N-1 gap). A Booked/Arrived patient with **nobody waiting before them while someone is with the doctor** gets "You're next" (step 3 of the 4 queue pushes), once. With nobody at the doctor there is no early alert; "Your turn now" comes when called. |
| D-40 | 2026-11-22 | **Clinic edits walk-ins only** (closes Q-W07). The clinic web may fix the name, age and gender only of patients **without an app account**. Profiles that belong to an app family are read-only at the clinic ("Managed by the patient in the Asani app"); `clinicUpdatePatient` refuses them. Tokens keep the name as booked. |
| D-41 | 2026-11-22 | **Manager PIN** (closes Q-W11). The manager sets a **4-digit PIN** (Change password page). It protects **Billing, Export, Add doctor, Deactivate doctor and Change password**; never queue work, **leave or timings** (the reception must mark leave quickly). Stored **hashed** (salted scrypt) in `clinicPins/{clinicId}` and **checked by a Cloud Function**; a correct PIN unlocks for **15 minutes**; **5 wrong tries lock it for 15 minutes**. The **Super Admin can reset** it. No PIN set = nothing is locked. |
| D-42 | 2026-11-23 | **Upcoming bookings page** (clinic web, C-17). The clinic picks a day from tomorrow up to its longest booking window and sees each doctor's tokens for that day (token, patient, app or walk-in, when booked, cancelled marked), with booked / max. **View only**: check-in still happens on the day (BW-5). |
| D-43 | 2026-11-22 | **Palette "Deep forest"** replaces D-30's "Monochrome green" in **both apps** (shared `asani_ui` tokens): logo forest `#004741` + cream `#F0EDE4`; lime 400 for follow-ups; blue only for "Your turn"; logo never recoloured. The patient app UI is rebuilt from the Artifacts screens board **batch by batch** (palette, then P1…P9), each batch reviewed before the next. Maps are a **drawn map tile** (no map library, no API key); tap / Directions open Google Maps. |
| D-44 | 2026-11-22 | **Clinic web keeps the old colours for now** (narrows D-43). Only the patient app moves to Deep forest. The old "Monochrome green" palette lives in `asani_ui` as `WebColors`; the desktop theme and clinic web code use it (`AppColors` in the clinic web is an alias for `WebColors`). Shared widgets drawn on the web (loader, chips) may show small Deep forest differences. The web is redesigned later. |
| D-45 | 2026-11-23 | **Notifications list in the app** (S-19). A bell on Home with the **unread count** opens a list of **every push we send** (the 4 queue alerts, cancelled by clinic, missed your turn, follow-up reminders), saved by the backend **even when the phone blocks pushes or queue alerts are off**. Kept **30 days**. Opening the list **marks all read** (unread ones bold on that visit). A tap opens the same place as the push. |
| D-46 | 2026-11-23 | **flutter_svg in the patient app** (new dependency, approved by Sarbuland). Used for the speciality icons copied from the screens board (Doctors tab). The S-18 location primer becomes a **bottom sheet** (board P3), still shown once per phone. |
| D-47 | 2026-11-23 | **Doctor profile (S-07b, board P3b).** In the Doctors tab, Book token / Book another day / Also sits at open the doctor's profile at that clinic (`/doctor/{clinicId}/{doctorId}`) instead of going straight to booking: clinic header with call, address and drawn map; the doctor card with today's queue, or the reason (on leave / session ended / not today) and the **next available** day; the week's timings at this clinic; **Book for today** (or **Book for {day}**, opening booking on that date) and **Another day**. Search by clinic still books from the clinic page. |
| D-48 | 2026-11-23 | **No "Edit name" on Account.** Names are edited only in **Family → profile → Edit**. Editing the **Self** profile also updates the account name (as before). |
| D-49 | 2026-11-23 | **No Clinics / Doctors tabs** (amends D-31, follows the UI board). Home has two cards: **Search by clinic** opens the clinic search screen, **Search by doctor** opens the doctor search screen. They are two separate screens; neither shows tabs. |
| D-50 | 2026-11-23 | **App follows the UI board on these gaps** (Sarbuland's answers). Clinic search: field inside the green header, "Recent" search chips, "N clinics match '...'"; the area / Open now filter chips are **dropped**. Search by doctor: city chip + "Pick a speciality to see doctors near you". Pick a date: **month arrows**. Notification primer: a **bottom sheet** ("Open settings" when the phone already refused). Profile form: preview card **in the green header** (full-screen form; the add sheet keeps it at the top). Checked in again: "Checked in at reception · {time}" from `priorityAt`. Details tab: each alert's **sent time** from `token.notified` timestamps. Full-screen slip: **designed on the board first**, built after approval. |
| D-51 | 2026-11-24 | **Clinic web has no QR standee and no print templates screen.** Clinics make their own standees and printed forms. W-19 Settings drops the "Clinic QR standee" card; W-22 Print templates is removed from the board and the screen list. On the web screens **lime is used only for follow-ups** (D-43); everything else uses forest and cream. |
| D-52 | 2026-11-24 | **Backend moves from Firebase to Supabase** (Sarbuland and his senior; Blaze not needed). Firestore → Postgres + Row Level Security; Cloud Functions → Postgres functions (atomic booking/queue, token numbers stay atomic) + Edge Functions; listeners → Realtime; scheduled jobs → `pg_cron`; roles in `app_metadata`, set only on the server. **Push stays on FCM** (free Spark plan, HTTP v1 from an Edge Function). **Patient login = "Continue with email" + 6-digit email code** (no password, no magic link, 10 min expiry), replacing phone SMS OTP (F-01). **Phone is required in profile setup but not verified** (`phoneVerified = false`, `+92 3XX XXXXXXX`); **one phone = one app account** (`phone-taken`). **No auto-linking** of walk-in profiles by phone: reception links them in person (search by phone → confirm → "Link to app account", logged). Clinic web: email + password, invite email, forgot password; manager PIN unchanged. Dev data is reseeded fresh; the Firebase project is kept for FCM. Plan and risks (free project pauses after 1 week without use): docs/10-supabase-migration.md. |
| D-53 | 2026-11-27 | **Clinic web is redesigned to the screens board** (page "Clinic web", Deep forest; ends D-44 for the clinic screens, the Super Admin keeps the old look). UI only. W-01 animation, W-23 and W-24 are approved. Board items with nothing behind them are **left out** until they work: *Send payment proof*, *Contact support* button, *Booked from reminder %*, *Excel* export (CSV stays). A doctor's week is edited by **clicking a day** (on/off, start, end, copy to all working days). Screens not on the board (Upcoming, Add doctor, Set follow-up, Set / forgot password, Link to app account) keep their content in the board's style. Change password, Manager PIN and Export now sit on **Settings** (W-18/19). |
| D-54 | 2026-11-27 | **Billing always needs the manager PIN** (changes D-41 for Billing only). With a PIN set, **every visit** to Billing asks for it (no 15-minute unlock). With **no PIN yet**, Billing first asks to **create one** (typed twice), then opens. Export, Add / Deactivate doctor and Change password keep D-41. UI check only; no backend change. |
| D-55 | 2026-11-28 | **Queue board rows have no action buttons** (board W-10/W-11, Sarbuland). Calling in order is only **Next patient**; check-in is only the **token code box** at the top. Clicking a row opens the token panel, which has Reprint, Hold, Skip, No-show and Cancel token (and Back to queue for a held token). **No Recall**: a Skipped patient who checks in is put right after the patient now with the doctor automatically (D-24, D-35). **Call now** stays only as a small **"Call out of turn (emergency)"** link in the panel. |
| D-56 | 2026-11-28 | **Queue board opens the current token by itself:** the *Now serving* patient (Next up when nobody is served). It follows when Next calls someone new or the doctor tab changes. Reception can still open any other token or close the panel; it stays so until the current token changes. The panel is **always side by side** (slimmer on small screens), never on top of the board. |
| D-57 | 2026-11-28 | **Next skips patients who have not arrived, without asking** (changes the D-24 dialog: no *Back / Skip / Call anyway*). In the same tap the next **arrived** patient is called; several in a row are all skipped. An **amber notice with OK** then says who "has not arrived yet". Skip rules are unchanged (the "You missed your turn" push, D-34; called right after the current patient on check-in, D-35). *Call out of turn* in the token panel stays for emergencies. |
| D-58 | 2026-11-28 | **Super Admin is redesigned to the screens board** (A-10 to A-18; replaces the "Super Admin keeps the old look" part of D-53). UI only. As in D-53, board items with nothing behind them are **left out**: invoice numbers, payment proof screenshot, a reason in *Give extension*, the reminder email preview, admin *Change password* / *Sign out on all computers*, *Pick on the map*, the *System* actor. Real features that are not drawn stay in the board style: *Mark as seen*, decided doctor pairs, *Invoice due after*. *Record payment* is a side panel on wide Payments screens and a dialog elsewhere. |
| D-59 | 2026-11-28 | **Patient names are capitalised when shown** ("ali khan" → "Ali Khan"), in the patient app and the clinic web, including old records: only the first letter of each part changes. The database keeps what was typed (push and in-app notification texts built there are unchanged). Names are capitalised as they are read, so printed slips and exports from the web show them capitalised too, and saving an edit form saves what it shows. The family profile button reads **Book a token** (no name). |
| D-60 | 2026-11-28 | **A clinic with no active doctor is hidden from patients** (clinic lists, search and city list). The clinic web and Super Admin still show it. |
| D-61 | 2026-11-28 | **FCM uses `register()` / `onRegistered`**: the app saves its Firebase Installation ID; `send-push` sends an ID in the `fid` field and an older registration token in `token`. Both are kept in `devices.fcm_token`. |
| D-62 | 2026-11-28 | **No "Use another email" button at the bottom of profile setup.** It sat where *Verify* is on the code screen; the code is checked on the sixth digit, so a tap meant for *Verify* signed the new user out (seen on Sarbuland's phone and in the auth logs). The back arrow at the top still signs out. |
| D-63 | 2026-11-28 | **Patient app page transition = board P11** (iPhone-style slide, 300 ms, swipe back, off with "Remove animations"). Replaces "platform default" (DESIGN.md §9). |
| D-64 | 2026-11-28 | **Asani is in Lahore only for now.** The city pill (Home, Search, Account) opens the board P12 sheet: a Lahore sunset picture, a *Live now* chip, "Asani is in Lahore for now", the Lahore card ticked, and *Got it*. No other city can be chosen and Search no longer offers clinics in other cities; an old account with another city is moved back to Lahore when the sheet closes. The sunset colours are an illustration-only exception to the forest + cream palette. Replaces the city selector in F-02. When a second city goes live, the sheet becomes a picker again. |
| D-65 | 2026-11-28 | **Family tab summary** (board P13). A card over the header shows *N visits so far* (completed tokens, all profiles) with one bar per member, **most visits first**; with more than four members the bars **scroll sideways**. Below: **live tokens** (today, waiting or being served; opens the Tokens tab) and **pending follow-ups** (opens the profile of the member whose follow-up is next; booking stays a separate tap). A button that would show **0 is hidden**; with no visits there is no chart; with all three at zero there is no card. It uses data the app already loads. |
| D-66 | 2026-11-28 | **A clinic with one doctor shows its clinic page** like any other clinic. It no longer jumps straight to booking (replaces that rule in F-03), so the patient can see the clinic: address, map, call and the doctor. |
| D-67 | 2026-11-28 | **QA fixes.** **Save to gallery** really saves the token slip picture to the phone's photos (new free package `gal`; Android 9 and older and iPhone ask for permission once). A page that finds nothing says so, with **Go to Home**; a page that fails to load shows the error with **Retry**; an unknown link shows *Page not found*. The in-app queue banner and the clinic web's *Undo* banner close by themselves (6 s and 30 s; the web one also on log out). Touch targets in the patient app are 48 dp. |
| D-68 | 2026-11-28 | **Second QA round (Sarbuland's answers).** (1) A **suspended or cancelled clinic is read-only, but can still cancel tokens** (one, or the booked ones on a leave day) so patients are told; no doctor, leave, follow-up, patient, link or settings changes; viewing, export, billing, PIN and password keep working. (2) The walk-in form says these visits **don't appear in the app automatically** and points to *Patients → Link to app account*. (3) The Help page shows **no call / WhatsApp line** until there is a support number. (4) On a family profile, **Visits · n lists exactly the completed visits**; a live token is under *Active token*, and cancelled, no-show and missed ones under *Not visited*. Also fixed: *Book again* picks the first open day; a token can only be worked on its own day (cancel and reprint any day). |
| D-69 | 2026-11-29 | **The Family summary card always shows** once the profiles and tokens have loaded (replaces D-65's rule that hid it when everything was zero, so a new account never saw it). With no completed visits it says **No visits yet** over an empty bar for each member. A button that would show 0 is still hidden. |
| D-70 | 2026-11-29 | **Boards P2, P10, P14 and P15.** (1) Clinic cards have **pastel tops** (green, peach, lavender, blue by position in the list; an approved exception to forest + cream). (2) **Tokens → Active**: the token closest to its turn is a big card with a **queue ring** (served so far ÷ tokens up to yours) and bubbles *now serving → ahead → You* (more than three ahead: two and "+n"); the others are slim rows. A token for another day, or before the doctor starts, keeps the big card with an **empty ring, no bubbles** and the date or *Doctor hasn't started yet* (Sarbuland). New empty screens; Active offers *Find a clinic* and *Search by doctor*. Past is unchanged. (3) **Account**: *Queue alerts* is now **Notifications**; **Log out** and **Delete account** are cards that open bottom panels (Delete needs DELETE typed); **Privacy Policy** and **Terms** open short summaries with *Got it* and, under it, **Read the full Privacy Policy** / **Read the full Terms**, which open the website (added by Sarbuland the same day; the address is still the Q-06 placeholder). **Contact support is hidden** until there is a real support email. (4) **Edit mobile number** is a green bottom panel with one box per digit; Save only at ten digits. |
| D-71 | 2026-11-30 | **Privacy Policy on GitHub Pages** (Sarbuland, following Umer's advice): the page is `site/privacy/index.html`, published by `.github/workflows/pages.yml` (only the `site/` folder) at `https://sarbuland-dev.github.io/Asani_App/privacy/`; the app's Privacy Policy links open it. Defaults until Sarbuland says otherwise: it names **the Asani team**, shows **no contact email yet**, and there is **no Terms page** (the Terms link is still the placeholder). The text describes what the code does on this date; update it when data handling changes. |
| D-72 | 2026-11-30 | **Code screen and token slip (Sarbuland).** (1) The login code is **not** checked automatically on the 6th digit (replaces the note on board P10): the person presses **Verify**. The button keeps its spinner until the next page opens; after 8 s a line says it is taking longer and to check the internet. A refused login (clinic or admin email) stops the spinner and says so. The line "Check your spam folder too." is removed from this screen. (2) On **Token booked**, the top-right **download** button saves the slip to the gallery and **Share slip** opens the phone's share options, both without leaving the page. **Share slip** on a finished token does the same. **Show slip** still opens the full slip page, and the picture saved or shared is that page's slip card. (3) Accessibility (QA A3): every button now has a spoken name and can be pressed with a screen reader, and has at least a 48 dp tap area; the family Relation chips are 4 dp taller. The QA contrast findings (A4) were the checker misreading thin text: the real colours are 4.5:1 or better, so none changed. |
| D-73 | 2026-11-30 | **Support email (Sarbuland).** The clinic web **Help** page shows the support email with a **Copy email** button. The same email is behind **Account → Contact support** in the patient app, which is shown again (replaces that part of D-70; without a mail app a message shows the address), and on the public Privacy Policy page. There is no support phone or WhatsApp number yet. |
| D-74 | 2026-11-30 | **Opening the app without internet (Sarbuland, board P16).** The phone keeps a copy of **today's and upcoming token slips only** (no past visits, family list or clinics). A signed-in patient who opens the app and whose account cannot be read for lack of internet sees **Saved tokens**: last update time, "A token may have changed since then.", one card per token (soonest first, passed days hidden), **Show slip**, **Try again** ("Still no internet." if it fails). No queue numbers, no Live badge, no Book or Cancel, no bottom bar. The saved slip has no status label; Share and Save to gallery work. The app goes to Home by itself when the account loads. The copy is removed on log out and account deletion, and is shown only to the account that saved it. An app already open is unchanged (offline banner). |
| D-75 | 2026-11-30 | **Super Admin button (Sarbuland).** The clinic web login card has a **Super Admin** button; it asks only for the password (the admin email is fixed: `Env.adminEmail`, `--dart-define=ADMIN_EMAIL`). The server still checks the password. Anyone can open this card, so the admin password must be strong; on asani-dev it is set with `node tools/db-test/set-admin-password.js` (typed hidden, 12+ characters). Review this before release. The test login `admin@asani.test` is gone: the Super Admin on asani-dev is `asanisupport@gmail.com`. The demo accounts box is removed from the login card (demo mode itself stays; its logins are in `apps/clinic_web/README.md`). |
| D-76 | 2026-11-30 | **Super Admin fixes (Sarbuland).** (1) **New clinic:** details and plan → **Send invite link** → the clinic sets its password → the Super Admin presses **Create clinic**, which works only once the password is set. Until then the clinic is **Setup** (`pending`): patients cannot see it, it cannot change anything and is not billed; the pilot starts at Create clinic. A clinic that logs in while waiting sees "Password saved … when the Asani team finishes setup". (2) **Edit details:** every wizard detail, including the login email (the new address is invited, the old login is deleted); plan and fee keep their own button. (3) **Admin password:** change it in Settings, or **Forgot password?** on the Super Admin card (the link goes only to the admin email); 12+ characters. (4) **Email links:** asani-dev Site URL and redirect list are the clinic web (`http://localhost:8092`, this computer only); an expired link says so on the login page. (5) Email codes and links last **1 hour** (patient code too; was 10 minutes). |
| D-77 | 2026-12-01 | **Admin by address (Sarbuland, developer's advice; replaces the button of D-75).** The clinic login page has no admin button. The Super Admin opens **/admin** (`http://localhost:8092/admin`), which asks only for the password; admin addresses ask for it when signed out, and logging out returns there. Web addresses no longer use `#`, so the hosted site must serve `index.html` for every path. A hidden address is not protection: the strong password is. |
| D-78 | 2026-12-01 | **Patient login code: 1 minute (Sarbuland).** The patient app refuses a code older than 1 minute ("This code has expired. Please request a new one."); **Resend code** appears at the same moment. This is enforced by the app only: Supabase keeps one expiry (1 hour, D-76) for codes and for the clinic's invite and reset links, so the server itself would still accept a code for 1 hour. The code email says 1 minute. Replaces D-76 (5) for the patient app. |
| D-79 | 2026-12-01 | **Email links (bug fixes).** A link that fails in a signed-in browser shows "This email link didn't work" instead of that person's dashboard; a new password is asked only for the link's own login. **Create clinic** waits until the clinic saves a password on the website (opening the link is not enough: Supabase then gives the login a throw-away password). |
| D-80 | 2026-12-01 | **Fixes from the Super Admin test report.** (P1) An email that already has any account (also an unopened invite or an unfinished patient sign-up) is refused before anything is made, in New clinic and Change email; the function only removes a login it created. (P2) A new clinic stays on Set password until one is saved, also after a reload. (P3) Saving the same password again finishes a half-done save. (P6, P7) "Forgot password?" needs an email and shows why nothing was sent. (P8) Activity records a link only after it was sent; a second try within a minute says to wait. (P9) The wizard checks the email at its step and limits pilot days to 365 and the fee to Rs 1,000,000. P4 (email wording) and P5 (minimum password length 8) are Supabase dashboard settings. |
| D-81 | 2026-12-01 | **Continue before the email link is used (Sarbuland).** Invite and reset emails open the clinic web's **/confirm** page; the one-time link is used only when the person presses **Continue**, so a phone's mail app or a link checker that merely opens it cannot use it up. A dead link says so on that page and signs nobody out. A browser signed in as someone else is warned that Continue signs it out. Older emails keep working. |
| D-82 | 2026-12-01 | **Reset requests are visible (Sarbuland: "Request and done").** A clinic's "Forgot password?" still emails the clinic directly. Activity shows **asked for a password reset** and later **set a new password** (first time: set its password); the clinic's page and a dashboard card list unfinished requests (the card: last 7 days). Recorded at most once per 5 minutes; the signed-out form never says whether an address exists. Anyone who knows a clinic's email could create such a request (it changes nothing else). |
| D-83 | 2026-12-01 | **Reset password popup (Sarbuland).** Short and plain: headline **Enter your clinic email**, "We'll send you a link to set a new password.", the email box, and "Use the email you log in with." |
| D-84 | 2026-12-01 | **Age and mobile number (Sarbuland, boards P2, P6, P10).** Age is a number box (tap to type) beside a ruler to slide, on profile setup and the family form; limit **0 to 120** (as the database), with "Age must be 0 to 120." under a wrong number. Account → Mobile number is a white panel with one +92 field, Save number (off until 10 digits starting with 3) and Cancel; it replaces the green panel with digit boxes (D-70). |
| D-85 | 2026-12-03 | **Queue board: session bar, follow-up question, Start queue (Sarbuland; boards W-10, W-10b, W-10c).** (1) A **session bar** above Now serving shows the doctor's session status with **Pause session** (or **Resume session**) and **End session**; Now serving keeps only **Next patient**, the lime **Set follow-up** and **Undo**. (2) Before the queue is started the big button reads **Start queue** (**Resume queue** when paused); there is no greyed-out Next patient beside it. (3) Pressing **Next patient** while a patient is Now serving, with no follow-up set or declined for that visit, asks **"Does <name> need a follow-up?"**: **Yes, set follow-up** / **No, call next patient** (focus starts here) / Cancel (nothing changes). Yes opens **Set follow-up** with a reminder and a calendar (presets with their dates, days the doctor is not in are marked OFF and cannot be picked) and the button **Save and call next**. Setting a follow-up with the lime button first means Next does not ask. The answer is remembered only while the page is open. (4) A running queue with nobody waiting and nobody with the doctor shows the big button greyed out as **No one waiting** (and "No one is waiting yet" in the card). Not built yet: **Change doctor** in the panel (a follow-up with another doctor needs a backend change) and "Started 5:02 PM" in the session bar (the start time is not stored). |
| D-86 | 2026-12-03 | **Upcoming bookings and loading (Sarbuland; boards W-26, W-26b, W-24).** Upcoming bookings gets the day pills (**Tomorrow** first), a donut of that day's follow-ups (booked / not booked yet), a **Bookings per day** bar chart for the window, the day's list per doctor, and an empty card ("No bookings yet"); still view only. Loading uses the drawing logo everywhere on the clinic web and Super Admin: the page start (web boot), whole pages (blurred placeholder, loader, "Loading the dashboard…"), buttons, and the "Please wait" card; shimmer only for cards. Green on cream, cream on green. **Sidebar (board W-10):** a cream block at the top with asani, an **Open** chip (Paused when the clinic cannot take bookings), the clinic name in a serif type on two lines, the area and a lime line; the menu; and a **Log out** button at the bottom (the "Reception / Clinic login" card is gone). |
| D-87 | 2026-12-04 | **Profile photos, private in Supabase (Sarbuland; board P17).** Each person (Self and family) can have one photo. First sign-up has **Step 1 of 2 "Put a face to your profile"** (Camera, Gallery, **Skip for now**) before the details (Step 2 of 2); anyone can add, change or remove a photo later from their page (**Change photo**: Camera / Gallery / Remove). The photo is fitted in a polaroid (pinch to zoom, drag to move) and stored as a small **512 px JPEG** (limit 1 MB) in the **private** bucket `patient-photos`; only the account that owns the profile can read or write it. **Clinics, other accounts and the Super Admin screens never see photos.** Faces show on the Family tab (a "family album" header of polaroids and a row per person), the person's page (full photo header, glass cards), the booking "who is this for" list, the token, Home and Account. Removing a profile or deleting the account deletes the photos. New: migration `20261204000100_patient_photos.sql`, tests `10_patient_photos.test.sql`, `image_picker` (camera and gallery). |
| D-88 | 2026-12-05 | **Four fixes (Sarbuland).** (1) **The email is checked before a code is sent:** a clinic or Super Admin login cannot use the patient app, so the app now asks the database (`patient_email_allowed`) when you press Send code and shows "This email belongs to a clinic login and can't be used in the app. Please use a different email." under the email box; no code is sent, so the code limit is not wasted. (2) A person's page has **one** way to edit (the **Edit details** button); the pencil in the corner is gone. (3) The doctor page buttons use short words, **Book today** / **Book Sat** and **Other day** (was "Book for today ›" and "Another day"), and shrink instead of being cut off at large text. (4) **Fit your photo** has more ways to adjust: a **zoom slider** with − and +, **Turn left**, **Turn right** and **Reset**, besides pinch and drag. |
| D-89 | 2026-12-05 | **Clinic web fixes (Sarbuland).** (1) The follow-up question: the **No, call next patient** button is plain (no lime outline), the "Enter" hint is gone and **Cancel** is red. (2) A follow-up **note holds several suggestions**: tap Review, BP check, Sugar test, Bring reports as many as needed (a second tap takes one out) or type; up to **80 letters** (was 40; migration `20261205000200`). (3) In **New walk-in token**, a patient who has a follow-up shows a chip: lime **Follow-up today · Dr. X**, or **Follow-up due Sat, 19 Dec**, or **Follow-up was due …**. (4) **Patients**: no Book token button (walk-in tokens are made from the Queue board). (5) **Date ranges** (Settings → Export) use our own dialog: quick choices (Today, Last 7 days, Last 30 days, This month, Last month) and a month calendar, tap a first and a last day. (6) After a clinic sets its password from the **invite**, the page says **Your password is set** (no Log out button). After a **forgotten-password** link, it says **Your new password is set** and the person logs in again; the browser is signed out first. (7) **Manager PIN**: **Show PIN / Hide PIN** under the boxes when creating, changing or entering it. A forgotten PIN: only Asani can reset it (Super Admin, Reset PIN); a self-service way is a question for Sarbuland (see REMAINING_WORK). |
| D-90 | 2026-12-05 | **Forgotten manager PIN (Sarbuland).** In **Settings → Manager PIN** a **Forgot PIN?** link (not in Billing, which has its own timer) asks the Asani team: "The Asani team will phone <the manager's number> to check it is the manager, then reset the PIN." The old PIN keeps working until then. The Super Admin dashboard shows **Manager PIN reset requests** (clinic, how long ago, manager name and phone) and the clinic page says whom to phone and has **Reset PIN**; pressing it answers the request and the clinic sets a new PIN. Asking is written to Activity; one request per 5 minutes. Database: `clinic_request_pin_reset`, column `pin_reset_requested_at`. |
| D-91 | 2026-12-05 | **Cancel in red; PIN rules (Sarbuland).** (1) Every **Cancel** button in the clinic web and the Super Admin screens is **red** (dialogs, forms, the system date picker, "Cancel and log out"); the reason dialog's "Back" is now a red **Cancel**. The patient app is unchanged. (2) **Deactivating and reactivating a doctor both ask for the manager PIN, every time** (before, only deactivating did, and a recent unlock skipped it). (3) **Change password** (Settings) asks for the manager PIN every time when the button is pressed. Billing, Deactivate / Reactivate and Change password ask every time; Export and Add doctor stay unlocked for 15 minutes. |
| D-92 | 2026-12-06 | **Reopen session and clinic opening hours (Sarbuland).** (1) After **End session** the session bar shows **Reopen session** for the rest of that day. It asks first ("N patients marked No-show when the session ended will be back in the queue"), puts the patients that **End** marked No-show back to Booked and sets the session to Running. Patients the receptionist marked No-show herself stay as they were. Written to the token history ("Back in queue (session reopened)"). Database: `queue_action` action `reopen`. (2) **Settings → Clinic hours**: for each day an open and close time, or closed (the same week blocks as a doctor's timings). Patients see it on the clinic page in the app (e.g. "Mon–Sat · 9:00 AM – 9:00 PM", "Sun · Closed"); nothing is shown until the clinic sets it. Information only: booking still follows the doctors' timings. Database: `clinics.hours`, `update_clinic_settings(..., p_hours)`. |
| D-93 | 2026-12-05 | **Super Admin notifications (Sarbuland, board A-22, A-22b, A-22c, A-22d).** (1) A **Notifications** item with a bell sits under Dashboard in every Super Admin sidebar. A cream badge shows the unread count (**9+** above 9, no badge when everything is read). When a new one arrives the bell rings once (rocks, clapper swings, sound waves, soft glow) and the badge bounces. (2) **What creates one** (only Asani super admins see them): **PIN reset** when a clinic presses Forgot PIN, once per request; **Payment overdue** every day while the invoice is unpaid, one new row per day carrying the days ("Noor Clinic payment is 3 days overdue.", next day "... 4 days overdue."), older days stay as read rows; **Pilot ending** 7, 3 and 1 day before the pilot ends ("... ends in 7 days.", "... in 3 days.", "... ends tomorrow."); **Clinic status** when the system moves a clinic to Grace or Suspended, once. Actions the admin takes (for example suspending a clinic) never notify the admin. (3) The **Notifications page**: "N unread" in the header, the line "A notification is marked read when you open the clinic.", **Mark all as read**, filter chips All, Unread, PIN reset, Payments, Pilot ending (with unread counts), Clinic status; groups Today, Yesterday, Earlier; no search box on this page. Each row: type icon, clinic name, one plain sentence, time, unread dot on a light green tint. A row is marked read **only** when the admin opens that clinic (from the row or the toast), not by opening the page. Resetting the PIN marks its row read and shows a green chip "PIN reset done · <time>". Loading (logo loader), empty ("You are all caught up."), error with Retry and offline states. (4) A **live toast** at the top right of any admin page: clinic, one line, **View** and close. It hides after 6 s, hover pauses the timer, at most 3 stacked, newest on top; clicking it opens the clinic and marks it read. (5) The clinic page opens scrolled to the matching card, outlined in deep green for 2 s, with "← Notifications (N unread)" in the top bar: PIN reset → Clinic login (whom to phone and **Reset PIN**; after it, "PIN reset done" and the request banner goes); payment and pilot → Plan and billing (payment shows a red "Invoice N days overdue · Rs …" with **Record payment** and **Call owner**); status → top of the page. No lime on these screens. Respects "reduce motion". |
| D-94 | 2026-12-06 | **Super Admin login stays password only (Sarbuland).** No second sign-in step for /admin before release. The protection is one long, unique password set in Supabase (never reused, never in the code). Revisit if more than one person gets admin access. |
| D-95 | 2026-12-06 | **Doctor weekly schedule as day tiles (Sarbuland, board W-17).** The clinic web's Doctors → Weekly schedule shows 7 day tiles instead of the time grid: each open day has a small 12-hour clock ring (green arc = the doctor's hours), the time and the hours; off days are dashed with +; today is outlined; a chip beside the title sums it ("5 days · 19 h a week"). Pointing at a tile shows a tip with the exact times and max tokens. Clicking a tile or its ring opens a big clock: drag S (start) and E (end) in 30-minute steps, or click the Starts / Ends box and use the arrow keys; an AM/PM switch; "Same hours on" day buttons copy the hours; Cancel / Done. Clicking an off day offers "Same as <day>" buttons or other times. End before start shows a red error and Done stays off. Hours end by 12:00 AM on the same day. A day with booked tokens can't be switched off here: it asks to add leave for those dates. After Done the tile says Changed and a "N days changed · Save" bar shows; nothing is stored until Save. Still one open and close time per day. |
| D-96 | 2026-12-06 | **Time ring on the clinic page in the app (Sarbuland, boards P3 S-07, P3c and P3b S-07b).** A doctor's card on the clinic page shows today's hours as a 12-hour clock ring (84 px) beside "Today · 5:00 – 9:00 PM": hour dots round the edge, the part already done in a green gradient with a soft glow, the rest light green, small start / end numbers, a white "now" dot that pulses, and the time left in the centre ("2:40 LEFT"). A doctor on leave shows a grey dashed ring. The doctor profile (S-07b) uses the same ring; after the session it shows a muted full ring with "Ended" in the centre and no now dot. Breaks (Jumma on Friday, lunch on any day; see the W-17 break design) are cream gaps with a gold edge and a moon or cup icon. Before a break the centre counts down to it ("1:30 TO BREAK"); during it the gap glows, the now dot turns gold and the centre shows "BACK IN" with "Doctor is back at 3:00 PM"; booking stays open during a break. Reduce motion turns off the pulse, glow and draw-in. The card itself is unchanged. |
| D-97 | 2026-12-06 | **Breaks: lunch every day, Jumma on Friday (Sarbuland, boards W-17 frames 7-9 and W-19b).** In the day-tile schedule (D-95) each open day has a **Lunch break** tick box (default 1:00 – 2:00 PM); Friday also has a **Jumma break** tick box (default 1:00 – 2:00 PM, with lunch 2:00 – 3:00 PM). Tick one or both, each with its own times (up to 2 breaks on Friday, 1 on other days; Jumma never shows on other days). A break is at least 30 minutes, inside the day's hours, and Jumma and lunch may touch but not overlap ("Lunch overlaps Jumma. Move one of them."). On the big clock a break is a gold gap with B handles; on the tile a gold chip (moon for Jumma, cup for lunch). No tokens are given inside a break: expected times skip it, the queue board shows "Jumma break · back at 3:00 PM" with Next / Call paused and **End break now**, and the app shows "Doctor is back at 3:00 PM" (D-96). Adding a break where tokens are already booked asks first and moves them to after the break in the same order. Max tokens a day is unchanged. **Clinic hours** (Settings, W-19b) use the same tiles and clock; there the box is called "Closed for" (Jumma and Lunch tick boxes on Friday, Lunch on other days), shown to patients under that day ("Closed 1:00 – 2:00 PM for Jumma"); still information only (D-92). Database: breaks added to the doctor's week schedule and to `clinics.hours`. |
| D-98 | 2026-12-07 | **Live data comes back by itself (Sarbuland: "I refresh the app manually in every page").** When the internet returns, the network changes (Wi-Fi to mobile data or back) or the app / browser tab comes back after 30 s or more in the background, the patient app and the clinic web open their live feeds (Supabase Realtime) again and reload the data. The last data stays on screen meanwhile; no page needs a manual refresh. |
| D-99 | 2026-12-20 | **Family tab chart is a heartbeat line (Sarbuland, board P13).** The "visits by member" card on the Family tab shows a heart-monitor line instead of bars: one beat per member, a taller beat for more visits, the line coloured per member, a light ECG grid and a soft shade under it, and under each beat the avatar, name and "6 visits" (no numbers on the beat tips). A "Family pulse" chip with a beating heart sits by the title. Animation: on the first open of the Family tab after the app starts, the line draws left to right (about 2.4 s), each avatar pops up as its beat is reached, the shade fades in, the end dot blinks, then a glow runs along the line every 3.2 s; later opens show the finished chart with only the glow, dot and heart moving. **No visits yet:** no numbers and no flat line; the line draws in and loops into a heart that fills and keeps beating, text "Your family's pulse starts with the first visit", family avatars in their colours with a ring pulsing round each in turn, and a tips card that changes every 4 s (3 tips with dots). No Book button; member cards say "No visits yet"; live token / follow-up chips hidden while 0. **Some members with 0 visits:** normal beats for members with visits; a member with none gets only a small pale ripple, a grey avatar and "No visits". Reduce motion: everything shows at once, tips do not rotate. |
| D-100 | 2026-12-20 | **Tokens tab: the queue ring is a live heartbeat (Sarbuland, board P14).** In the live token card the progress ring around the token number is a thin circular heart-monitor line (10 beats, not bold, no glow): green from the top clockwise = how close your turn is, light cream = still to go, a small dark dot at the end. On open the green line draws in (about 1.8 s), then the heartbeat comes alive: the line slowly flows round the ring and a beat travels along the green part to the dot, spiking as it passes; the token number gives a soft "lub-dub" with each beat. Speed stays slow like a resting heart: one beat every 2.5 s at 3+ ahead, 2.2 s at 2 ahead, 1.9 s at "You're next", 1.6 s at "Your turn now". When the queue moves the green line grows to the new point in 1 s and the pill and bubbles update. Reduce motion: no movement, the line shows at its place. |
| D-101 | 2026-12-21 | **Time rings use "hour beads"; the clinic page gets a Clinic hours card (Sarbuland, board P3).** Every time ring (patient doctor cards P3/P3b, break rings P3c, clinic web doctor schedule W17 and clinic hours W19b) is cut into one bead per hour on the 12-hour face: past hours dark green, the current hour fills up, future hours pale, breaks (Jumma, lunch) a gold bead with their icon. On open the beads pop in one by one clockwise (0.07 s apart); afterwards only the current-hour bead glows softly and the now dot pulses; reduce motion shows them at once. The clinic page (S-07) keeps its location card as it is and adds a separate white "Clinic hours" card under the header (only when the clinic set hours in W-19b): bead ring for today with hour numbers, lime now dot, time left to close in the centre, Open/Closed chip, Jumma chip on Friday, and "All days ›" that opens the week inside the card. Closed: grey beads, "Shut / OPENS 9 AM"; closed day: dashed ring "Off". The header "Open now / Opens 9 AM" follows the clinic hours. |
| D-102 | 2026-12-21 | **Entry animations replay on every return (Sarbuland).** Cards, rings and graphs that animate when they appear (Family heartbeat chart, Tokens heartbeat ring, doctor and clinic hour beads) play again every time the user comes back to the tab or page, not only the first time after the app starts. Reduce motion shows everything at once. Replaces the D-99 "first time only" rule. |
| D-103 | 2026-12-21 | **Dark theme with a lamp switch (Sarbuland, board P18).** Patient app only. Account tab has an **Appearance** row (System / Light / Dark). It opens a bottom sheet with a hanging lamp: the user holds the brass knob and pulls down (a tap does nothing, a short pull springs back). Lamp on = Light, lamp off = Dark. The new theme spreads from the bulb over 0.8 s. Until the first pull the app follows the phone (row says System); after that it keeps the choice. Reduce motion: no swing or flicker, the theme changes at once. Dark colours: page `#051F20`, card `#0B2B26`, line `#163832`, text `#DAF1DE`, muted `#8EB69B`, accent mint `#6BD1B5`. Headers stay forest `#004741`. The clinic web has no dark mode. |
| D-104 | 2026-12-22 | **Depth like the board (patient app, light and dark).** Cards, headers, tiles, tickets and the bottom bar have the board's soft shadows, near-vertical gradients and light edges; cards sink a little when pressed. Dark screens use the board's own dark colours for every card, ticket, map and picture. The clinic web stays flat and light (`AppDepth` is only in the patient app's theme). |
| D-105 | 2026-12-22 | **Motion (Sarbuland: "unique animations and transitions"). Replaces the plain slide of D-63 and "tabs switch instantly".** A page slides in as a rounded card with a shadow while the old page moves back, shrinks and dims (380 ms, back 320 ms, swipe back kept). *Token booked* rises from below; intro and login settle in. Tabs slide a little from their side. Cards of a page come in one after another, once only. With "Remove animations" on, all of it is off. |
| D-106 | 2026-12-22 | **Logo slider instead of the lamp (board P18 as redrawn; replaces the lamp of D-103).** The Appearance row has a small slider with the Asani logo as its knob: drag right for Dark, left for Light. The old screen tears away like a paper token while dragging; past halfway the theme changes, let go earlier and it goes back. A tap only wiggles. Screen readers get a normal switch. |
| D-107 | 2026-12-22 | **No "System" theme (Sarbuland). Replaces that part of D-103.** The first time the app opens it is always **Light**, whatever the phone's own setting is. The user can change to Dark with the slider; the app keeps that choice. |

## 10. Open questions (confirm before building the related part)

| # | Question | Affects |
|---|---|---|
| Q-01 | Clinic desktop technology (web dashboard in .exe shell vs native Flutter Windows vs API-only) | Phase 2 |
| Q-02 | Where the super admin panel lives | Phase 3 |
| Q-03 | Booking window: is 7 days right, or same-day only for the pilot? | F-04 |
| Q-04 | Should patients be allowed to book after the doctor's session has started? (Currently yes, until end time.) | F-04 |
| Q-05 | Max active tokens per account: is 5 right? | F-04 |
| Q-06 | Domain name for deep links and policy pages (`asani.app` is a placeholder) | F-11, store release |
| ~~Q-07~~ | ~~Dark mode in Phase 1?~~ **Closed**: yes, follows the phone setting (D-30). | DESIGN |
| ~~Q-08~~ | ~~One or two specialities?~~ **Closed**: **one** speciality per doctor (D-33). | F-13, C-11 |
| ~~Q-09~~ | ~~Doctors not available today?~~ **Closed**: shown **greyed, at the end**, with "Book another day" (D-33). | F-13 |
| ~~Q-10~~ | ~~Old free-text specialities?~~ **Closed**: mapped by a script; unknown → `other`, flagged for the clinic (D-33). | Migration |
| ~~Q-11~~ | ~~Clinics without a location?~~ **Closed**: their doctors are shown **last, without distance**, until the location is added (D-33). | F-13 |
| ~~Q-12~~ | ~~"Also sits at" city?~~ **Closed**: **same city only** (D-33). | F-14 |
| ~~Q-13~~ | ~~PMDC visible to patients?~~ **Closed**: stored in an **admin-only** place, `doctors/{id}/private/admin`; the clinic can write it (through `saveDoctor`), only the Super Admin can read it; patients never receive it (D-33). | F-14, DATABASE, rules |
| ~~Q-14~~ | ~~Re-suggest after Unlink?~~ **Closed**: Unlink counts as "Not the same": that pair is **never suggested again** (D-33). | F-14, A-09 |
