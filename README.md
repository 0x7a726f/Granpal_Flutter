# GranPal — Phase 3 Flutter Functional Demo

**Course:** Human–Computer Interaction (Αλληλεπίδραση Ανθρώπου – Υπολογιστή), 2026–2027  
**Phase 2 Figma Prototype:** [Phase 2 — Figma Prototype](https://www.figma.com/design/rMTbU1M8Y4RTpKEpXJpm9P/Phase-2---Figma-Prototype)

## One-phone medication demo

On the welcome screen (S0), tap **Read this screen aloud** to hear the role choices spoken through Android text-to-speech (tap again to stop; the web preview skips speech silently).

Long-press the app bar title to open **Demo Controls**. Choose **Switch role (keep data)** to switch between caregiver and elder on the same phone.

1. As caregiver, open **Medications**, choose **Add medication**, and save.
2. Switch to elder. In **Demo Controls**, choose **Trigger medication reminder** and select the medication you just added.
3. Tap **I've taken it**, switch back to caregiver, and open **Medications** to see **Confirmed**.

Grandpa may also confirm a dose a little early. On E1, **Open reminder** for a dose that is not due yet shows **Your next medication** and **Not due yet**. **I've taken it** confirms it; **Remind me at 14:00** closes the reminder and changes nothing, so Maria still sees **Upcoming**. Once the dose time passes, Maria sees **Pending · waiting for Grandpa** even if nothing else happened.

A **Weekly** medication repeats on the weekday it was added. Its card reads "1 tablet · Weekly on Thursday", and on other days it is left out of today's schedule, E1 and the reminders.

### Missed doses

A dose that Grandpa has not confirmed **60 minutes** after its time becomes **Missed**: Maria’s Medications tab shows **Missed** and the Care dashboard shows "Not confirmed by Grandpa". If **More → Notifications → Missed medication** is on, a **Missed medication** alert is also added to **View alerts** and Maria receives an Android notification. This happens while the app is open (checked every minute) and also when the app is opened later, even on another day. Grandpa can still confirm a missed dose late; it then shows **Confirmed** and the alert stays in the history. At midnight the schedule starts again, and a dose that was never confirmed is saved in the dose history as missed (the reminder-time suggestion leaves missed days out).

To see it without waiting an hour, open **Demo Controls** as Maria and choose **Miss the next dose**: the next unconfirmed dose of today becomes **Missed** at once (with its alert when the switch is on). When every dose of today is already confirmed or missed, the app says **No doses left to miss**.

## Elder safety demo

1. As Grandpa, hold **SOS** for two seconds. The circle darkens and says **Keep holding** (with a rising vibration pattern when **Grandpa's settings → Vibration** is on); a short tap or early release stops vibration and leaves you on the elder home. A screen reader or keyboard opens a confirmation instead ("Send SOS to Maria and Nikos?").
2. To test a fall, either long-press **GranPal** and choose **Trigger fall**, or trigger Android’s accelerometer fall detector from any elder screen—or even while another app is open, the screen is off, or GranPal was swiped away from Recents (on the emulator, open **Extended controls → Virtual sensors**, move or shake the phone sharply, then leave it still for ~1.5 seconds; the web preview skips the accelerometer silently). In Grandpa’s role, a foreground service (`flutter_foreground_task`) shows a permanent **"GranPal is watching for falls"** notification and keeps the processor partly awake while the screen is off (which uses extra battery; switching to Maria’s role stops it, and a manual **Force stop** in Android Settings stops detection until GranPal is opened again). When a fall happens outside the app, a full-screen notification opens **Are you okay?** over the lock screen or other app (on an unlocked phone Android may show a heads-up banner instead, with **I need help** and **I’m OK** buttons), while the 20-second countdown, vibration, and spoken prompt run in the service so an unanswered fall still sends the SOS, notifies Maria, and shows **SOS sent** the next time Grandpa opens GranPal. GranPal speaks the fall check aloud when **Grandpa’s settings → Voice prompts** is on and plays distinct vibration patterns (including a stronger pattern when the countdown turns red for the last 5 seconds) when **Vibration** is on; the same two settings control spoken reminders and vibration on E4 (the web preview skips speech and vibration silently). Tap **I’m OK** to return to the screen you were on, tap **I need help**, or let the 20-second countdown run out (it turns red for the last 5 seconds) to open **SOS sent**. You can also answer aloud through the **Listening…** bar (or tap the bar to choose a voice response by touch).
3. On **SOS sent**, Maria and Nikos go from **Sending** to **Delivered** after a second, and the last shared location is shown. Maria turns **Seen** only when she opens the alert: press Android Back, long-press **GranPal**, **Switch role (keep data)**, choose the caregiver, tap the red alert card, then switch back to Grandpa and tap **View active SOS**. Nikos is not in the demo, so he stays **Delivered**. **Call 112 (simulation)** opens the call simulation screen (**End call** returns). **Call Maria** opens the Android dialer.
4. Choose **Cancel – I'm fine**, then **No, keep the alert** to leave it active or **Yes, I'm fine** to save it as a false alarm and return home.
5. Tap **Voice assistant** on Grandpa’s home (E1) to open E3. GranPal asks *"How can I help?"* aloud (when **Voice prompts** is on) and listens through Android’s microphone (`speech_to_text`), running a small bundled on-device intent classifier (`lib/services/voice_intent_classifier.dart`, trained offline by `tool/train_voice_classifier.py`) with no LLM or online AI service. Say a natural phrase such as *"Call my daughter"*, *"Send a help alert"*, *"I’m fine"*, or *"I’m not fine"* (negation is handled on-device), tap any of the three **You can say** suggestion chips, or tap the top-bar keyboard icon to type any phrase directly into the classifier (useful on the web preview or without a microphone). Sending SOS from E3 always asks for confirmation first; cancelling sends nothing. Confirming opens **SOS sent** and shows *"Asked for help through the voice assistant."* on Maria’s C5 alert screen. On the Android emulator, enable the host microphone under **Extended controls → Microphone → Virtual microphone uses host audio input** before speaking.

Only one emergency is open at a time: a fall, a new SOS or the caregiver demo alert while an alert is open shows that same alert. On E2 (fall check) and E4 (medication reminder), the **Listening…** bar listens through Android speech-to-text, turns to **Sorry, I didn’t catch that** when a phrase is not understood, and still opens touch voice choices on tap alongside the big screen buttons.

## Caregiver demo

1. As Maria, the **Care dashboard** shows Grandpa's card. Tap it to open the list of people: only Grandpa can be chosen; Grandma and Aunt Eleni are faded. **Add a person** creates a pending invitation and copies its link.
2. Tap the map to open **Location**. There the map can be moved and zoomed with two fingers; the round button at the top right centres it on Grandpa again. **Get directions** opens Google Maps. **Call Grandpa** opens the Android dialer. The map needs an internet connection; without one, the beige map background and Grandpa's dot still show. To test live GPS on the emulator, **first** open **Extended controls → Location**, search for an Athens place (for example "Syntagma Square") and click **Set Location**: the emulator's default place is Mountain View, California, and Grandpa would move there as soon as GPS is allowed. Then choose Grandpa's role, allow location **While using the app**, and change the place in **Extended controls → Location** — Grandpa's saved place and the maps on C1, C2 and C5 update and recentre automatically. Because both roles share one phone, GPS is also read in Maria's role while Grandpa's location sharing is on; there the first reading is skipped, so Grandpa's saved place stays until the phone actually moves.
3. **View alerts** lists alerts by day. The red fall card opens **Emergency alert**; Back returns to the dashboard. While an alert is open, a red card at the top of every caregiver tab opens it too. If Grandpa cancels it, the screen changes to **False alarm** at once. Only Grandpa can close an alert (decision of 10 Dec).
4. On **Medications**, the suggestion card opens **Move Vitamin D to 14:30?**. **Use 14:30** changes the time from tomorrow; **Keep 14:00** keeps it. The card shows "From tomorrow: 14:30" or "Reminder stays at 14:00" for the rest of that day. A new suggestion can come later, from doses confirmed after the answer.
5. **More** opens **Connected people** (invite a caregiver), **Grandpa's settings** and **Notifications**. **Save changes** saves; Back without saving keeps the old settings. Fall and SOS alerts cannot be turned off.

---

## Live Preview (for Teammates)

- **Web Preview (GitHub Pages):** `https://0x7a726f.github.io/Granpal_Flutter/` *(auto-updated on every push to `main` when GitHub Pages is enabled)*
- **Android APK Builds:** Download the latest `granpal-android-apk` artifact from the **Actions** tab on GitHub.

---

## Project Structure (Atomic Design — Bottom-Up)

Mirrors the Phase 2 Figma `Assets` and `Final UI` pages 1-to-1:

```text
lib/
├── theme/                 # 01 · Tokens (colors, typography, spacing, radii, ThemeData)
├── widgets/
│   ├── atoms/             # 02 · Atoms (buttons, badges, switches, chips, icons)
│   ├── molecules/         # 03 · Molecules (cards, voice orb, toggle rows, map card)
│   ├── organisms/         # 04 · Organisms (bottom nav, top bar, time picker, menu list)
│   └── templates/         # 00 · Templates (Elder & Caregiver page shells)
├── data/
│   ├── models/            # Domain entities (Medication, Person, Alert, Settings)
│   └── repositories/      # Android SQLite and in-memory preview storage
├── services/              # Thin wrappers over Android features: speech, vibration, GPS, motion sensor, dialer, maps
├── screens/
│   ├── shared/            # S0 Role selection
│   ├── elder/             # E1–E5a Elderly user screens
│   ├── caregiver/         # C1–C10 Caregiver / Family screens
│   └── dev/               # Debug design gallery in Demo Controls
└── main.dart
assets/
├── fonts/inter/           # Inter 4.1 Regular / Semi Bold / Bold + OFL licence
└── images/                # granpal_logo.jpg, source of the app icons
tool/
├── make_app_icons.py          # Makes the Android and web icons from the logo (Pillow)
└── train_voice_classifier.py  # Trains the bundled on-device intent classifier (pure Python)
```

### Design system (Figma `01 · Tokens`)

Import everything with `import 'package:granpal/theme/theme.dart';`.

| File | What it holds |
|------|---------------|
| `granpal_palette.dart` | Raw Palette B colours (warm, green, peach, coral, amber, red ramps) |
| `granpal_colors.dart` | Semantic colour roles, named as in Figma (`bg/screen` → `GranPalColors.bgScreen`) |
| `granpal_text_styles.dart` | The 10 Figma text styles (Inter, sizes, line heights, letter spacing) |
| `granpal_dimensions.dart` | Spacing, corner radii, stroke widths, fixed sizes (56/72 dp buttons, 48 dp icon buttons…) |
| `granpal_shadows.dart` | `GranPal/Elevation/2` shadow |
| `granpal_button_styles.dart` | Action Button styles (Primary, Secondary, Tertiary, Emergency × Standard, Large) |
| `granpal_theme.dart` | `GranPalTheme.light()`: the Material 3 theme built from the tokens, used by the whole app |
| `font_licenses.dart` | Adds the Inter licence to the app's licence page |

Use the semantic roles and text styles in widgets, never raw hex values.

---

## Team Development Workflow

### 1. Run Locally
```bash
flutter pub get

# Fast web preview (set Chrome DevTools responsive size to 412 x 917)
flutter run -d chrome

# Isolated component canvas (Figma Assets-style live preview)
flutter widget-preview start

# Medium Phone emulator with the API 37 Google Play ARM64 image
flutter emulators --launch Medium_Phone_API_37.0
flutter run
```

### 2. Collaborate Live (Like Figma Online)
- Open this repo in **VS Code** with the **Flutter** (`Dart-Code.flutter`) and **Live Share** (`ms-vsliveshare.vsliveshare`) extensions.
- Start a Live Share session, run `flutter run -d web-server --web-port=8080` (or `flutter widget-preview start`), and share the port so teammates can inspect and interact with live hot-reloaded updates simultaneously.
- Work on separate feature branches (`feat/tokens`, `feat/atom-action-button`, `feat/elder-home`, etc.) and open Pull Requests into `main`.

### 3. Build Release APK
```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

---

## Final Submission Info *(update before final hand-in)*

### Installation & Usage (for Evaluators)
1. Install `app-release.apk` on an Android device or emulator (no external server or manual database setup required; demo data is pre-seeded on first launch).
2. Open **GranPal**, pick a role (**Elderly User** or **Caregiver / Family**), and explore the flows.

### Target Android SDK & Environment
- **Flutter SDK:** `3.50.2` (stable) / **Dart SDK:** `3.14.2`
- **Android SDK:** `minSdk 24` (Android 7.0), `compileSdk 37` / `targetSdk 36` (Android 16)
- **Tested Emulator Image:** Medium Phone, API 37, Google Play, ARM64
- **Internet:** needed for the caregiver map (OpenStreetMap), for street names of new GPS places (without it, coordinates are shown), and for Android’s speech recognizer if the device does not have an offline English speech pack installed. The bundled voice intent classifier, tappable suggestion chips, typed voice input, and all other features work completely offline.
- **Android features (packages from pub.dev):** `flutter_tts` (spoken prompts and voice assistant replies), `speech_to_text` (microphone speech recognition on E3, E2, and E4), `vibration` (vibration patterns), `geolocator` (GPS) with `geocoding` (street names), `sensors_plus` (accelerometer for fall detection), `flutter_local_notifications` with `timezone` (scheduled medication reminders, caregiver alerts, and full-screen fall safety checks), `flutter_foreground_task` (background fall detection with a permanent notification and partial wake lock while the screen is off). GPS uses Android’s own location service, so Google’s "Location Accuracy" pop-up never appears. The emulator cannot be felt vibrating; `adb shell dumpsys vibrator_manager` lists the patterns it played. Calls, Google Maps directions and links open through small Android intents in `MainActivity.kt`.
- **Permissions:** microphone (`RECORD_AUDIO`, asked by Android when using speech recognition on E3/E2/E4; if denied, the suggestion chips, typed input, and buttons still work), location ("While using the app" when Grandpa’s role is first used, plus an optional explained prompt for **"Allow all the time"** in Settings so background SOS alerts carry a fresh place; if refused, the last saved place is used), notifications (explained and asked once on Android 13+), full-screen alerts (explained on Android 14+ if turned off in Settings), battery optimisation exemption (explained so Android keeps fall detection running while the screen is off; note this uses extra battery while Grandpa’s role is active, and a manual force-stop ends detection until GranPal is opened again), exact alarms and boot reschedule for scheduled reminders (no prompt), and vibration (no prompt).
- **Release APK / Cloud Link:** *(add link here if uploaded externally)*

### Differences from Phase 2 Prototype *(Optional)*
- **App icon and start-up screen.** The phone shows the GranPal logo as the app icon and on the start-up screen, on the app background `#FFFAF4`. Figma has no logo; the team added it on 11 Dec. The icon uses only the picture (house and two people): Android writes "GranPal" under it.
- **Card headings in normal case.** The small top line of the information cards reads "08:00 · Scheduled dose" instead of Figma's capitals "08:00 · SCHEDULED DOSE". Normal case is easier to read.
- **Frequency field on C4 shows its arrow.** The C4 frame hides the down arrow, while the Frequency Selector component it uses shows it. The app follows the component, so the field looks like a list you can open.
- **Open Frequency field.** It uses the Select Field's Focused state (2 dp green outline) and its arrow points up. Figma's open Frequency Selector keeps the 1 dp outline and the down arrow, and leaves the Focused state unused.
- **Icons.** The app uses similar Material icons instead of Figma's own 27-icon set (`GranPal/Icon/…`), so no extra package is needed. Shapes differ slightly; meaning and position are the same.
- **SOS progress ring.** While SOS is held, a white ring fills over the two seconds as well as the darker circle and **Keep holding**. Figma has no ring; it shows how long is left.
- **SOS text at large font sizes.** "SOS / Hold 2 seconds" shrinks to stay inside the circle at the largest Android font sizes.
- **View active SOS on E1.** E1 shows this button while an alert is open, so Grandpa can return to **SOS sent**. Figma has no such state.
- **Back on SOS sent.** Like Figma, there is no Back arrow. Android's Back gesture still returns to E1 with the alert open, and the delivery statuses keep updating, also after the app is closed and opened again.
- **Seen on SOS sent.** Figma's prototype turns both caregivers to Seen after two seconds. In the app, delivery is still simulated (Sending → Delivered), but Maria's **Seen** is real: it appears when she opens the alert in her role. Nikos stays **Delivered**, so the demo shows both cases.
- **SOS with location sharing off.** An SOS or a fall answer carries Grandpa's location only while his location sharing is on, so E1's "Your location is private" also holds in an emergency. SOS sent then shows "Location not shared / Location sharing is off." Figma only shows the shared location. No screen turns sharing off yet; the rule is covered by tests.
- **Simulations are labelled.** The 112 button says **Call 112 (simulation)** and the delivery card says "Notified · simulated". Figma says **Call 112** and "Notified".
- **Who is alerted on E2.** Under the countdown, E2 adds "If you do not answer, we will alert Maria and Nikos." Figma shows only the countdown.
- **Accessible SOS.** A screen reader or keyboard can activate SOS through a confirmation dialog, because a two-second hold is hard with those tools. Figma has only the hold.
- **Open reminder on E1.** E1 keeps an **Open reminder** button under the next-medication card alongside the real scheduled Android reminder notifications, so Grandpa can also open his next dose early or anytime during a demo.
- **Early doses.** A dose that is not due yet opens E4 as **Your next medication** / **Not due yet** with **Remind me at 14:00**, so Grandpa can confirm it early without the dose showing Pending before its time. Figma has only the due state.
- **Dose cards on C1 and C3.** Every card shows the dose and frequency ("1 tablet · Daily") with today's status in a Status Badge below. Figma shows the status as text, and the dose and frequency only on a newly added card.
- **Weekly day.** A Weekly card names its day ("Weekly on Thursday"). Figma has no Weekly example.
- **Buttons at large font sizes.** At Android font sizes above 130 %, or on screens less than 600 dp tall, the bottom buttons of S0, E2, E4, E5 and the call screen scroll with the content instead of staying fixed. Fixed buttons would cover half the screen. E1 always scrolls as one page, so extra buttons (such as **View active SOS**) never hide the SOS circle. When everything fits, all screens look as in Figma.
- **Location permission prompt.** Android asks for location permission when using the elder role so the app can read GPS fixes and update Grandpa's location on C1, C2, C5 and E5 (named by Android's geocoder through the `geocoding` package, for example "Platia Sintagmatos, Athina", or coordinates when offline; skipped on the web preview). Figma's Phase 2 walkthrough does not show system permission prompts.
- **Spoken prompts and vibration.** Figma is silent. The app reads S0 aloud on request and speaks the prompts of E2 (fall check) and E4 (medication reminder); it also vibrates with a different pattern for the SOS hold (E1), the fall check (E2, stronger for the last 5 seconds) and the reminder (E4). **Grandpa's settings → Voice prompts** and **Vibration** turn them off.
- **Local notifications and background fall detection.** Figma has no notification or background service designs. On Android, GranPal uses a monochrome white outline of the logo (`ic_stat_granpal`) in the status bar and schedules medication reminders for Grandpa at each dose time and 15 minutes after **Remind me later** (tapping opens E4). While Grandpa’s role is active, a foreground service ("GranPal is watching for falls") keeps fall detection running outside the app and posts a full-screen safety check with **I need help** and **I’m OK** banner actions if a fall occurs when another app is open, the screen is off, or GranPal was swiped away. On the same phone (one-phone demo), Maria receives notifications for falls/SOS (tapping opens C5 and marks Maria **Seen** on Grandpa’s E5), cancelled alerts (tapping opens C10), missed doses when the C9 switch is on (tapping opens C10), and new F14 reminder suggestions when the C9 switch is on (tapping opens C3a). The web preview skips notifications and the foreground service silently.
- **Real map instead of Figma's drawing.** C1, C2 and C5 show a real OpenStreetMap map (package `flutter_map`, no account or API key), as Figma's Map Card note planned for this phase. The sizes, the green dot and the footer follow Figma. Only the C2 map moves, so the other pages still scroll normally, and C2 adds a **Centre on the location** button that Figma does not have. Street names come from OpenStreetMap, so in Athens they are in Greek. The map shows "© OpenStreetMap contributors", as OpenStreetMap's licence requires; this credit is 11 sp, smaller than our 14 sp caption, so it does not cover the map. It is underlined and opens OpenStreetMap's copyright and licence page in the browser, as their attribution guidelines ask. The Location tab's map loads only once the tab is opened, so no map tiles are downloaded for a map nobody sees. With no shared location, Figma's drawn map is shown.
- **C2 map height.** The C2 map is Figma's 464 dp when it fits. When the red alert card is above it, the map gets shorter so **Get directions** stays on screen; dragging on a map moves the map, so a page that scrolls past a big map is hard to use. Above 130 % text, C2 scrolls instead and uses Figma's Medium 216 dp map.
- **Tab labels at large font sizes.** The labels of the caregiver tabs grow with the Android font size only until "Medications" still fits on one line (about 127 % on our 411 dp test phone). Flutter allows 130 %, which broke the word in two. Figma shows only the default size.
- **Alert card on every caregiver tab.** While an alert is open, a red card above the tabs opens **Emergency alert**. Figma has no such card.
- **Emergency alert after a cancel.** If Grandpa cancels, C5 shows the **False alarm** card and **Call Grandpa** turns from red to green. Figma shows only the open alert.
- **Cancelled fall in Alerts.** A fall alert that Grandpa cancels reads "Possible fall cancelled" in C10. Figma only has "SOS cancelled", which would hide that it was a fall.
- **SOS explanation.** C5 says "Held the SOS button for 2 seconds." for E1’s SOS button (and screen-reader confirmation) as in Figma, and says "Asked for help through the voice assistant." when SOS is sent from E3.
- **Voice assistant suggestion chips and typed input (E3).** Figma’s `Our Assets` marks Suggestion Chips as static hints; in Phase 3 they work as tappable buttons going through the same classifier and SOS confirmation flow, and the top app bar includes a keyboard icon to type any phrase when the microphone is unavailable (such as on the web preview).
- **Reminder suggestion wording.** C3a says Grandpa confirmed the dose around 14:30 "all week" only with seven or more days of data; otherwise it names the number of days ("on 3 days").
- **Dashboard buttons.** **View alerts** and **Call Grandpa** sit side by side as in Figma. On a phone a little narrower than Figma's 412 dp frame (our 411 dp test phone), "Call Grandpa" would wrap, so both buttons use Material 3's 16 dp padding before the icon instead of 24 dp. With large text they stack.
- **Menu Row spacing.** Title and subtitle are 4 dp apart instead of Figma's 8 dp, which does not fit Figma's own 80 dp row.
- **Time picker.** It opens in 24-hour typing mode with neither box highlighted. Figma highlights Hour from the start; Flutter's picker highlights it only after a tap. Its small clock icon is Material's outline clock, while Figma shows a filled one. At the largest Android font sizes its text stops growing at 150 %: Flutter's dialog grows only up to 110 % text, and larger text pushed **OK** out of it.

### Demo Video *(Optional, ≤ 3 min)*
- *(Add screen recording link here.)*
