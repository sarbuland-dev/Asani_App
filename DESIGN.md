# DESIGN — Asani Patient App

UI/UX specification for the patient app (Android + iOS). Behaviour rules live in PRD.md; this document defines **how it looks and feels**.

---

## 1. Design principles

1. **Calm, not clinical.** Waiting is stressful; the app should feel reassuring.
2. **One big answer per screen.** The token screen answers "when is my turn?" in one glance.
3. **Built for parents and grandparents too.** Large text, high contrast, few steps, no hidden gestures.
4. **Never leave the user guessing.** Every state (loading, empty, offline, error, closed clinic) has a clear message and a next action.
5. **Fast for repeat users.** Recent clinics on Home; booking a returning visit should take 4 taps.

---

## 2. Brand

- **Name:** Asani (Urdu: "ease"). Wordmark: "asani" in lowercase, bold.
- **Tone of copy:** short, polite, direct. "Your turn now", not "It is now your turn to be seen by the doctor."
- **Logo (2026-11-17):** a one-colour lowercase "a" (open bowl, stem, tail swinging up) + "asani" wordmark, in forest
  green `#004741` on cream `#F0EDE4`, or cream on green. No plus in the bowl any more. In the app it is drawn by
  `AsaniMark` (`packages/asani_ui`). The launcher icon and Android system splash still use the old mark and teal:
  they need new image files (open item).

---

## 3. Design tokens

All values live in `lib/core/theme/`. Widgets must use tokens, never raw values.

### 3.1 Colours

Palette **3 · Deep forest** (2026-11-21, D-43; replaces "Monochrome green"): only the logo colours, forest
`#004741` and cream `#F0EDE4`, plus red/amber/blue for status. Approved exceptions: **lime 400** for follow-up
cards, **blue** only for "Your turn". The logo itself is never recoloured (green on cream or cream on green).
Source of truth: `packages/asani_ui/lib/src/theme/colors.dart`; screens: the Artifacts screens board.

| Token | Hex | Use |
|---|---|---|
| `primary` | `#004741` | Logo green: headers, buttons, active states, token number |
| `primaryMid` | `#0B5A52` | Header gradient end, chips on green |
| `primaryLight` | `#2C6E66` | Card strokes on dark covers |
| `navy` / `primaryDeep` | `#00332E` / `#00221F` | Floating nav, clinic card covers |
| `primaryContainer` | `#DCE9E5` | Pale green tint: selected tiles, info strips |
| `primarySoft` | `#9FC0B8` | Inactive icons and dots on green |
| `onPrimary` | `#F0EDE4` | Text and icons on forest (logo cream) |
| `onPrimaryMuted` | `#C6D8D2` | Sub-lines on green headers |
| `cream` / `muted` | `#F0EDE4` | Cream cards, chips, quiet fills |
| `surface` | `#FFFFFF` | Cards |
| `background` | `#FAF8F3` | Screen background (light cream) |
| `textPrimary` | `#1A2A27` | Headings, body |
| `textSecondary` | `#5D6B66` | Captions, labels |
| `border` / `borderStrong` | `#E3DED1` / `#C9C2B0` | Card borders, dividers / phone frames |
| `success` | `#2F7D4F` (bg `#DCEFE3`, text `#1E5E3A`) | Completed, Open now |
| `warning` | `#B45309` (bg `#FEF3E2`, text `#92400E`) | Paused, Skipped, notifications off |
| `danger` | `#B91C1C` (bg `#FDE8E8`, text `#991B1B`) | Cancelled, errors |
| `info` | `#0369A1` | **Only** "Your turn" (called) |
| `lime` → `limeLight` | `#8DAE3A` → `#9DBB4C` (text `#1F3306`) | Follow-up cards |
| `textMuted` | `#9AA39F` | Decoration only (chevrons). **Never for text** |

Shapes: buttons are rounded rectangles (16, height 54), cards 18, green headers have a 30 bottom radius.

Dark mode (D-103, D-104; board, dark screens): page `#051F20`, card `#0B2B26`, raised / chips / line `#163832` (strong line `#235347`), text
`#DAF1DE`, muted text `#8EB69B`; headers are a green gradient, main buttons are mint `#DAF1DE` pills with `#051F20` text.
In code: `AppColors.dark` flips the tokens. Use `accent` for green text and icons on the page, `fill` / `onFill` / `onFillMuted` for main buttons
and filled cards, `raised` for chips, `turn` / `onTurn` for "Your turn". `onPrimary` is only for forest areas (headers): it is unreadable on `fill` in dark.
The clinic web uses `LightColors` and has no dark mode.

All text/background pairs must meet **WCAG AA** (4.5:1 for body text). Placeholders use `textSecondary`.

**Status bar (2026-11-16):** light icons on teal / coloured headers, dark icons on white screens (OTP, Tell us
about you, primer, booking success, search). Screens whose header scrolls away paint a solid strip behind the
status bar (`StatusBarScrim`) so content never runs under the clock.

### 3.2 Typography

Font: **Inter** (via `google_fonts`, bundled for offline).

| Style | Size / Weight | Use |
|---|---|---|
| `tokenDisplay` | 72 / 800 | Token number on live screen |
| `displayLarge` | 46 / 800 | Intro pages: one word per line ("Book / your / token.") |
| `tokenDisplayMedium` | 64 / 800 | Token number on the full slip |
| `tokenDisplaySmall` | 48 / 800 | Token number on the compact slip (booking success) |
| `displaySmall` | 32 / 700 | "Now serving #7" |
| `headline` | 28 / 700 | Big page titles ("Enter the code", "Pick a date", "My tokens") |
| `titleLarge` | 22 / 700 | Screen titles |
| `titleMedium` | 18 / 600 | Card titles (clinic, doctor names) |
| `titleSmall` | 16 / 600 | Names inside list rows (patient, token rows) |
| `bodyLarge` | 16 / 400 | Body text (minimum body size) |
| `bodyMedium` | 14 / 400 | Secondary text |
| `labelLarge` | 16 / 600 | Buttons |
| `labelSmall` | 12 / 500 | Chips, badges |

Support system text scale up to **1.3×** without overflow. Widgets never set `fontSize` directly; add a style
here instead. Nothing smaller than `labelSmall` (12).

### 3.3 Spacing, radius, elevation

- Spacing scale: `4, 8, 12, 16, 24, 32, 48`. Screen padding: `16`.
- Radius: cards `16`, buttons `12`, chips `999` (pill), bottom sheets `24` top corners.
- Elevation (patient app, D-104): cards `AppColors.cardShadow`, lifted cards and tickets `liftShadow`, tiles `tileShadow`. `AppCard` has it built in;
  wrap any other card in `CardDepth`. The clinic web stays flat: 1px `border`, no shadow.
- Minimum tap target: **48 × 48 dp**.

### 3.4 Icons

Material Symbols (Rounded). Always paired with a text label in navigation and status chips. Exception: the
bottom bar shows icons only (§4); its tabs name themselves on long-press and to screen readers.

Speciality icons (PRD F-13 table) use Material Symbols names such as `cardiology`, `dentistry`, `orthopedics`.
Most of them are **not** in Flutter's built-in `Icons` set, so they need the Material Symbols icon font package
(a new dependency, to be approved). Until then each chip falls back to `medical_services`.

---

## 4. Navigation

Bottom navigation with 4 tabs:

| Tab | Icon | Screen |
|---|---|---|
| **Home** | `home` | Search, active token, recent clinics, clinics list, upcoming follow-ups |
| **Tokens** | `confirmation_number` | Active / Past tokens |
| **Family** | `group` | Patient profiles, each with history and follow-ups |
| **Account** | `person` | Settings |

Look (2026-12-18): a compact floating dark green pill bar (`AppColors.navy`), centred above the bottom edge and only as wide as its four 60 px tabs, icons only. The selected tab has a filled `onPrimary` icon; the others have an outlined `primarySoft` icon. No highlight behind the selected icon and no ripple on tap. No tab shows its name: the label is kept for screen readers and shown as a tooltip on long-press.

Booking is a full-screen flow pushed on top of the tabs (no bottom bar), with a back arrow on each step.

Every page scrolls its last item clear of what covers the bottom: the floating bar on the tabs, and the phone's own buttons or gesture line everywhere (`bottomClearance` in `lib/core/widgets/bottom_clearance.dart`).

```
Splash → (first launch) Intro pages → Phone → OTP → Name & Consent → Home   (D-29)
Splash → (not logged in, intro seen) Phone → OTP → Name & Consent → Home
Splash → (logged in) Home

Home ─┬─ Search: Clinics tab ─┐
      ├─ Recent clinic ───────┼─→ Clinic page ─→ [Book flow] ─→ Token live screen
      ├─ Search: Doctors tab ─→ (first time: Location primer S-18) → speciality → doctor card ─→ [Book flow]
      └─ Active banner ───────────────────────────────────────→ Token live screen

[Book flow] = Who is the patient? → Pick date → Confirm
```

Routes (go_router):

| Route | Screen |
|---|---|
| `/splash` | Splash |
| `/login/phone`, `/login/otp`, `/login/profile` | Auth |
| `/home` | Home tab |
| `/search?q=` | Search, Clinics tab |
| `/search?tab=doctors&speciality=` | Search, Doctors tab (D-31); `speciality` = key from PRD F-13 |
| `/location` | Location permission primer (S-18), `?next=` like `/notifications` |
| `/clinic/:clinicId` | Clinic page (also deep link `/c/:clinicId`) |
| `/book/:clinicId/:doctorId` | Booking flow (steps as sub-routes `patient`, `date`, `confirm`) |
| `/token/:tokenId` | Live token screen (notification target) |
| `/tokens` | Tokens tab |
| `/family`, `/family/:patientId`, `/family/new`, `/family/:patientId/edit` | Profiles |
| `/account` | Account tab |

---

## 5. Screens

Wireframes are layout guides, not pixel specs.

### S-01 Splash
Logo tile, "asani" and the tagline "Book your clinic token without the long wait." centred on the teal header
gradient. Shown **about 1.5 s on every launch** (PRD D-25), longer only while the auth state still loads (then a
small spinner; after 10 s "Still connecting… Please check your internet."). Before Flutter starts, the Android
system splash is the same teal with the white "a" mark (Android 12+: `values-v31` theme; older: `launch_background`).
A notification tap that opens a token skips the wait.

### S-00 Intro pages (board P1, D-109)
Three swipeable pages, first launch only, before S-02; the page colour blends while swiping. 1: numbers roll and stop on **Token-11**.
2: a ring counts 3-2-1. 3: blue "Now!" with a bell. A round arrow button widens to **Get started** on the last page; **Skip** top right.

### S-02 Email (board P10, D-52, D-109)
Green top with an envelope whose letter carries the logo, then the email field and **Send code**. On send the envelope closes and flies off.

### S-03 OTP
- Board P10 (D-109): the envelope brings the code. While it is checked the line writes the logo; a right code turns it into a tick that
  opens the next page; on a wrong code the line runs back into the boxes, which shake.
- 6 separate boxes, auto-advance, one-time-code autofill.
- No auto-submit (D-72): the person presses **Verify**. The button keeps its spinner until the next page opens;
  after 8 s: "This is taking longer than usual. Check your internet connection."
- "Didn't get it? Resend in 0:59", then a "Resend code" link.
- "Wrong number? Change" link back to S-02.

### S-04 Tell us about you (first login only)
**Board P17 (D-109, changes the order of D-87).** Step 1 of 2: a line winds down the page and leaves the fields behind it: full name,
age (typed, 0 to 120), gender, mobile number. A field gets a tick when it is right. Step 2 of 2: the line draws a head and shoulders and
opens into the photo ring: Camera, Gallery or skip. "Fit your photo": pinch, drag, the line is the zoom slider, Turn left / right, Reset,
Choose again / Use photo. At the end the ring opens as Home. No photo = initials.
- Consent and **Continue** stay pinned at the bottom; the form scrolls above them.
- "Use another number" text button signs out.
- Checkbox: "I agree to the **Terms** and **Privacy Policy**" (links open in-app browser).
- [Continue] enabled when name ≥ 2 chars and checkbox ticked.

### S-05 Home
```
┌──────────────────────────────┐
│ Hi, Ali                Lahore▾│
│ ┌──────────────────────────┐ │
│ │ 🔍 Search clinic or area │ │
│ └──────────────────────────┘ │
│ ┌──────────────────────────┐ │  ← Active token banner
│ │ TOKEN #11 · Dr. Ayesha   │ │    (primaryContainer)
│ │ Now serving #7 · 4 ahead │ │
│ │ ~ 40 min        View  →  │ │
│ └──────────────────────────┘ │
│ Upcoming follow-up           │
│ ┌──────────────────────────┐ │
│ │ Shazia · Dr. Ayesha      │ │
│ │ Due Tue, 12 Nov  [Book]  │ │
│ └──────────────────────────┘ │
│ Recent clinics               │
│ [Al-Shifa ▸] [City Care ▸]   │  ← horizontal cards
│ All clinics in Lahore        │
│ ┌──────────────────────────┐ │
│ │ Al-Shifa Clinic          │ │
│ │ Johar Town · 3 doctors   │ │
│ │ 🟢 Open today            │ │
│ └──────────────────────────┘ │
│ ...                          │
├──────────────────────────────┤
│ Home  Tokens  Family  Account│
└──────────────────────────────┘
```
- Multiple active tokens → banner becomes a horizontal carousel.

**Design "ticket stack" (2026-11-17), replaces the wireframe above:**
- Green header (`primary`, rounded bottom): initials avatar, greeting ("Good evening,") over the first name, city pill.
- Active tokens sit inside the header as paper slips (`TokenTicket`): clinic + status chip (Live / Your turn /
  Paused / Not started / the date for a later day), a dashed tear line, then "patient · doctor" and the big token
  code on the left and "3 ahead" + "~ 25 min · serving A-8" on the right. With more than one token, two paler
  slips peek out behind (`primaryLight`, `primarySoft`) and the slips swipe sideways, with stretching dots.
- No active token → **"How Asani works"** in the same place: three step tiles (1 Find a clinic · 2 Book a token ·
  3 Come when called, white icon circle with a number badge); no button (the search bar right below is the way in).
  Animation: the tiles rise in one after another, then a
  highlight walks 1 → 2 → 3 (2.2 s each; the lit tile turns `primaryLight` and its icon hops), the arrows light up
  and a three-part bar fills underneath; it loops. Static (no highlight, bar full) with reduced motion. As soon as
  any token is active, today or a later date, the ticket cards replace it.
- Below the header: search pill, follow-up cards (green tint, **Book**), **Recent clinics** as one card of rows
  (clinic initials, name, area, Open/Closed), then **All clinics**.
- **Clinic cards are tickets** (`ClinicCard`, also in search results): the stub colour shows the status, **green**
  when open (`successContainer` / `success`), **red** when closed (`dangerContainer` / `danger`), grey when online
  booking is paused; with the clinic initials and "● Open" (solid dot) / "○ Closed" (hollow ring), so it is not
  colour alone. A thin outline (1.2 px, following the notches) in the same status colour goes round the whole ticket.
  The Recent clinics initials follow the same colours. a dashed tear line with half-circle notches top and bottom
  (`TicketBorder`), then the name, "area · N doctors" and today's hours or "Opens Wed, 18 Nov".

### S-06 Search results
- **Search field (D-109):** no box; a magnifier, the text and a line under it. The line jumps under each letter; waves run along it while searching.
- Two tabs under the header (D-31): **Clinics** | **Doctors** (segmented control, `primary` fill on the selected
  one). Both use the selected city. The Home search pill opens the Clinics tab; the last-used tab is not remembered.
- **Clinics tab** (unchanged): search field auto-focused; results filter as the user types (debounce 250 ms).
- Empty result: "No clinic found for 'xyz'. Check the spelling or try the area name."

### S-06b Search: Doctors tab (PRD F-13, F-14)
**Header (board P3, 2026-11-28; replaces the tabs and city chip drawn below):** green, rounded bottom, a round back
button. Before a speciality: "Search by doctor" + "Pick a speciality to see doctors near you". After: "Heart doctors" +
"4 in Lahore · nearest first" (no "nearest first" without location); back returns to the grid, or leaves the screen
when it was opened straight on a speciality.

```
┌──────────────────────────────┐
│ ←  Search            Lahore▾ │
│ [ Clinics ][■ Doctors ■]     │
│ (🩺 General) (👶 Child)  →   │  ← speciality chips, wrap in a grid
│ (❤ Heart)  (🦷 Teeth) ...    │     before one is picked
│                              │
│ Heart (Cardiologist) · 4     │
│ ┌──────────────────────────┐ │
│ │ (AK) Dr. Asif Khan    [B]│ │
│ │ Heart (Cardiologist)     │ │
│ │ City Care · DHA · 2.4 km │ │
│ │ ● Available · 5–9 PM     │ │
│ │ [Serving B-7][18/40][~25m]│ │
│ │ Also sits at:            │ │
│ │  Al-Shifa · Mon Wed 10–1 ›│ │
│ │ [      Book token      ] │ │
│ └──────────────────────────┘ │
└──────────────────────────────┘
```
- **No speciality picked yet:** the chips fill the page as a 2-column grid of tiles (icon in a `primaryContainer`
  circle + the patient label, e.g. "Heart" over "Cardiologist" in `textSecondary`). After a pick they collapse into
  one horizontally scrolling row with the picked chip selected, and the list appears below.
- List title: "{label} · {count}". Order (D-33): bookable today, nearest first → clinics without a location
  (no km) → **not available today**, greyed (`textMuted` text, no tiles), with an outlined **Book another day**
  that opens booking on the date step. Sorted nearest first; without location, a small note "Turn on location to see
  the nearest first" [Turn on] above the list.
- **Doctor card** reuses the S-07 doctor card (initials avatar, name + letter badge, availability pill, the three
  tiles, full-width **Book token**), plus a line with the clinic name, area and distance (`textSecondary`;
  distance hidden without location). The middle tile shows **"18 of 40"** (booked / max) instead of "Waiting".
  Tap the card body → clinic page; **Book token** → booking for that clinic + doctor.
- **"Also sits at"** (only for linked doctors, F-14): a divider, the label "Also sits at" (`labelSmall`,
  `textSecondary`), then one row per other **same-city** clinic (D-33): clinic name · area · days and timing, chevron. Tap → booking
  for that clinic + doctor. Max 2 rows, then "+1 more".
- Loading: the logo loader. Empty: icon + "No {label} doctors on Asani in {city} yet." [Search clinics]
  (switches to the Clinics tab). Offline: standard banner, cached list stays.

### S-19 Notifications list (D-45)
- Home header: bell (`notifications_outlined`) with a badge of the unread count (99+).
- `/inbox`: "Notifications"; the last 30 days, newest first: title (bold while unread on this visit), text and
  date-time; tap → the push's route. Empty: "No notifications in the last 30 days." Opening marks all read.

### S-18 Location permission primer (D-31)
Shown once, the first time the Doctors tab is opened (before the system prompt, like S-17):
icon `location_on` in a `primaryContainer` circle, title "Find doctors near you", body "We use your location
only to show the nearest clinics first. It is never saved or shared." → [Allow location] / [Not now].
The phone's own permission popup uses the approved text (D-33): "Asani uses your location to show clinics and
doctors near you." (Android has no custom text; iOS `NSLocationWhenInUseUsageDescription`.) Foreground only.
"Not now" or a refusal → the list shows same area first, then the rest of the city; the "Turn on location" note
stays above the list (opens the phone's settings if the phone already refused).

### S-07 Clinic page
```
┌──────────────────────────────┐
│ ←  Al-Shifa Clinic           │
│ Main Blvd, Johar Town        │
│ [📞 Call]  [📍 Directions]   │
│                              │
│ Choose a doctor              │
│ ┌──────────────────────────┐ │
│ │ Dr. Ayesha Malik         │ │
│ │ General Physician        │ │
│ │ 🟢 Available · 5–9 PM    │ │
│ │ Now serving #7           │ │
│ │ 12 waiting · ~45 min     │ │
│ │              [Book token]│ │
│ └──────────────────────────┘ │
│ ┌──────────────────────────┐ │
│ │ Dr. Kamran               │ │  ← greyed
│ │ Child Specialist         │ │
│ │ 🔴 On leave today        │ │
│ │       [Book another day] │ │
│ └──────────────────────────┘ │
└──────────────────────────────┘
```
- Suspended clinic: banner "Online booking is not available for this clinic right now." All book buttons hidden.
- Look (2026-11-17): flat green header with rounded bottom, clinic initials on a white tile, address in the green
  tint, white **Call** / **Directions** pills. Doctor cards: initials avatar, name + letter badge, speciality,
  availability pill, then three equal-height tiles (Now serving · Waiting · Est. wait; labels never wrap) and a
  full-width **Book token** button; doctors who can't be booked today get an outlined **Book another day**.
  The speciality shows its patient label ("Heart (Cardiologist)", PRD F-13). A linked doctor (F-14) shows the
  same **"Also sits at"** rows as S-06b above the button.
  No all-caps "LIVE QUEUE" label; a paused queue shows "Queue is paused for a moment".

### S-08 to S-10 Booking on one page (board P4, D-109)
One line (a tube that fills) runs down through **Who is the patient?**, **Pick a date** and **Confirm**; steps open and close in place.
- Patient: cards "name / relation · age · sex", Self first, "+ Add family member" (S-14). Someone with an active token that day is dimmed
  with "Already has token #9 today" (checked again at confirm).
- Date: a month calendar; closed days are struck through, a small bar shows how full a day is; the timing below.
- Confirm: the summary. **Confirm booking** shows a loader and is double-tap protected. Errors in plain words (§7).

### Token booked (end of S-10, same page)
The line travels on to the cream slip (`CreamSlip`, the same design as the clinic's), its circle becomes a tick and the number rolls in.
Close (top left), **download** (top right), **Share slip** and **Track token** (D-72). There is no separate page.

### S-11 Token screen (boards P5, P5b, P8, D-109)
Green header with Now serving · Ahead of you · Est. wait and the tabs **Live queue** | **Details**; clinic tile with map; "At reception" with
**Show slip**; **Cancel token** and **Call clinic** pinned at the bottom.
- **Queue line:** leaves the header at the left, runs down and turns through the open space. Circles are tokens, the filled one is you. If
  more people are ahead than fit: the first ones, one "+n" circle, then you. When the queue moves everyone slides along the line.
- **Called:** "Your turn now" on this screen, in `info` blue.
- **Turn passed (D-35):** your circle takes the side road through reception, in amber; after check-in it comes back.
- **On hold (D-37), Not started, Paused:** a note in words. **Offline:** banner "Offline, last updated 4:32 PM".
- **Finished:** cream header and a line that tells the visit: Booked, loops for the wait (only when booked for the same day), a tick at
  Called. No-show: two ends that don't meet. Cancelled: a red cross. Then the follow-up, **Share slip** / **Book again**.

### Saved tokens, opened without internet (board P16, D-74)
Screens `/offline` and `/offline/slip/:tokenId` (`features/offline/`). D-109: a broken line with the saved token hanging on it, "No
internet" and the update time; with two or more tokens a row of buttons picks one; **Show slip** and **Try again** ("Trying…", then "Still
no internet") are fixed at the bottom. Empty: a blank slip, "No saved tokens". Back online: the line joins, writes the logo, Home opens.
The global offline banner is not shown on these screens. PRD D-74 has the rules.

### S-12 Tokens tab
**Board P14 (D-70; ring is a live heartbeat, D-100):** Active = a queue-ring card for the token closest to its turn, slim rows for the others, and two drawn empty screens. Past as before. Details in PRD D-70.
- Segmented control: **Active** | **Past**.
- Empty (D-109): a line that becomes a stethoscope (Active: **Find a clinic**, **By doctor**) or rests rolled up round a clock (Past).
- Token list cards: number, patient, doctor, clinic, date, status chip.

### S-13 Family tab
- **Summary card** over the header's lower edge (board P13, D-65): "N visits so far" + a heart-monitor line, one beat per member (D-99: most first, four fit, more scroll sideways; avatar, first name, visits), then two buttons, "N live token(s)" and "N follow-up(s)" (lime tint). Zero buttons hidden. The card always shows (D-69): with no visits, the line loops into a beating heart with the avatars and rotating tips (D-99).
- **Everyone on one winding line (D-109, replaces the album of D-87):** a ring per person (photo or initials), left and right in turn, with
  name, relation · age · sex and a note (token, follow-up or visits). A tap flies the ring to the member page. "+" in the header.
- With only the account owner the summary card shows too (D-110); the line has three places to fill ("+") and **Add family member** stays at the bottom.

### S-14 Profile form (add/edit)
The same line and fields as S-04, plus Relation (a panel); then the photo step. The new person's ring lands on the Family tab. Edit details
shows the same fields, already ticked, with **Save changes**.
- Duplicate-name warning shown inline before saving.
- Edit mode has "Remove profile" (not for Self); "Removing…" while it works (D-111).
- S-04: the agreement circle on the line is a 48 dp button (D-111).

### S-15 Profile detail
- **Board P17b (D-109):** the person's ring with visits and clinics (or age) beside it and a camera badge; then the line with a coming
  follow-up on top, live tokens, visits and "Not visited". Before the first visit: three steps. **Book a token for <name>** at the bottom.
- **Edit** in the header is the only way to edit (D-88). The badge opens the photo page: Camera, Gallery, **Remove photo** (only with a photo).

### S-16 Account
**Boards P15 and P10 (D-70, replace what follows where they differ):** header with avatar, name and email; *Notifications*, City, Email, Mobile number; Privacy Policy and Terms open summary panels with *Got it* and a "Read the full …" link under it; Contact support opens an email (D-73); Log out (forest) and Delete account (soft red) cards open panels; footer "asani · Version". Edit mobile number is a white panel with one +92 field (D-84).
- Name (editable), phone (read-only).
- Notifications: status + "Open settings" if denied.
- "Using a Xiaomi/Redmi phone?" Autostart tip: shown **only** on Xiaomi / Redmi / POCO phones.
- Privacy Policy · Terms · Contact support · App version.
- Log out · **Delete account** (danger, double confirmation: type "DELETE"). The panel stays while it works ("Logging out…", "Deleting…") and
  shows the reason above the button when it fails; Notifications shows "Turning on…" / "Turning off…" in its row (D-111).

### S-17 Notification permission primer
Shown once before booking the first token (not at app launch):
"Get notified when your turn is near. We'll send at most 4 alerts per token." → [Allow notifications] / [Not now].
The list on the page shows all four steps: 3 ahead, 2 ahead, 1 ahead (you're next), your turn.
On iOS this precedes the system prompt; on Android 13+ it precedes `POST_NOTIFICATIONS`.

---

## 6. Standard states (every data screen)

| State | Pattern |
|---|---|
| Loading | **No skeletons in the patient app (D-108).** Lists and cards: `LoadingArea` (the logo loader centred in the space the content will take, one per screen). Pull to refresh: `AsaniRefresh`. Anywhere else a spinner is needed (buttons, full-screen waits, splash, clinic web busy dialog) use the **logo loader** `AsaniLoader` (D-36, "Draw": the "a" writes itself, holds, wipes away; 2.4 s loop; green on cream or cream on green; still when reduce motion is on). A **full-screen wait** uses `LoadingScreen`: a blurred placeholder of the screen with the loader in the middle and a short message ("Loading your token…") at the bottom, no card. Never the plain circular spinner. **No data after 15 s (board P9, D-112):** pass `onRetry` (and `onBack` on a full page) and the logo stands still with "This is taking longer than usual. Check your internet connection.", Retry and, on a full page, Go back |
| Empty | Icon + one-line message + one action. E.g. Tokens/Active: "No active tokens. Find a clinic to book one." [Find clinic] |
| Error | "Something went wrong. Please try again." + [Retry]. Never show raw exception text. |
| Offline | Top banner, cached data stays visible, booking button disabled with "Needs internet" |
| Permission denied (notifications) | Inline card on token screen: "Notifications are off. You might miss your turn." [Turn on] |

---

## 7. Copy: errors from `bookToken`

| Error code | Message shown |
|---|---|
| `clinic-unavailable` | "This clinic isn't taking online bookings right now." |
| `doctor-unavailable` | "The doctor isn't available on this day. Please pick another date." |
| `session-ended` | "Today's session has ended. Please pick another date." |
| `tokens-full` | "All tokens for this day are booked. Please pick another date." |
| `duplicate-token` | "{name} already has token #{n} with this doctor on this day." |
| `too-many-active` | "You already have 5 active tokens. Cancel one to book another." |
| `network` | "No internet connection. Your booking was not made." |
| other | "Booking failed. Please try again." |

## 8. Copy: notifications

Fixed by PRD F-06. Keep titles under 40 characters, bodies under 90.

| Step | Title | Body |
|---|---|---|
| 3 ahead | 3 patients ahead of you | Token #{n} · {doctor}. Please start heading to the clinic. |
| 2 ahead | 2 patients ahead of you | Token #{n} · {doctor} |
| 1 ahead | You're next | Token #{n} · Please be at the reception. |
| Called | Your turn now | Token #{n} · Please go to {doctor}. |
| Skipped (D-34, outside the 4) | You missed your turn | Token #{n} · Go to reception to be called next. |
| Follow-up (day before) | Follow-up visit tomorrow | {patient} · {doctor}, {clinic}. Tap to book. |
| Follow-up (same day) | Follow-up visit today | {patient} · {doctor}. Tap to book your token. |

Android notification channels: `queue_alerts` (high importance, sound + vibration), `follow_ups` (default importance).

---

## 9. Motion

- Page change by the line (board P11, D-109; `LinePage`, `LineEnd`, `TapOrigin`): the pressed button shrinks to a line, the line runs to the
  next page's main shape (search line, doctor's ring, slip outline, first alert, or the page's own line) and the header changes its height
  on the way. 1050 ms, back 840 ms in reverse. Forest below the header, cream over it; `accent` on dark. Presses wait until it is done.
- Next page needs data (board P9, D-110; `ButtonLoader`, `LoaderSpot`): the loader runs inside the pressed button and the line leaves only when
  the data is here. Shown after 0.15 s. On an error the button returns with the reason above it (`ButtonProblem`).
- Panels (`showLineSheet`): the pressed row becomes a line, drops, lifts the panel and ends as its handle. 800 ms.
- Pages opened without a press (push alert, link) and plain pages (`AsaniPageTransitionsBuilder`, D-105) slide in as a rounded card, 380 ms.
- Tabs (`TabStage`): the new tab slides in a little from its side, 320 ms. Steps and inner tabs use `SlideSwitcher`.
- Cards of a page come in one after another (`Entrance`), only the first time. Cards sink a little when pressed (`PressScale`).
- Theme change (D-106, D-109): past halfway the logo slider snaps over, then a line leaves its knob and paints the page in the new theme, 3.6 s. The app starts in Light and does not follow the phone (D-107).
- Anything that loops forever sits in its own `RepaintBoundary`. No `BackdropFilter` over something that moves.
- With "Remove animations" on, pages just appear and nothing moves (`Motion.reduced`).
- Queue number changes: count-up/down animation 300 ms.
- "Your turn" pulse: 1.2 s loop, disabled when the OS "reduce motion" setting is on.

## 10. Out of scope (Phase 1)

Tablet layouts, Urdu, illustrations beyond simple empty-state icons. (Dark mode is approved, D-30, and built screen by screen.)
