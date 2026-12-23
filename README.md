# GranPal · Phase 3 Flutter demo

GranPal helps an older adult (“Grandpa”) stay safe and connected with his family caregivers, Maria and Nikos: fall detection, SOS, medication reminders, location sharing and a voice assistant.

**Course:** Human–Computer Interaction (Αλληλεπίδραση Ανθρώπου – Υπολογιστή), NTUA, 2026–2027
**Phase 2 prototype:** [Figma](https://www.figma.com/design/rMTbU1M8Y4RTpKEpXJpm9P/Phase-2---Figma-Prototype)

> **Read this first: one phone plays both roles.**
> **Press and hold the title at the top of the screen (“GranPal”) for about a second** to open **Demo Controls**. From there you can switch between Grandpa and Maria without losing data, trigger a fall or a reminder (as Grandpa), or start again with **Reset demo data**. If a notification banner covers the title, wait a few seconds for it to go away.

> **This is a course demo, not a product for real emergencies.** Everything is saved on this one phone. If you install GranPal on two phones, they do not share data or alerts; a real product would need a server for that.

## 1. Install

You need only the file `app-release.apk`. No account, server or database setup: demo data is already inside.

**On an Android phone (Android 7.0 or newer)**

1. Copy `app-release.apk` to the phone and tap it.
2. If Android asks, allow installing apps from this source. Then tap **Install** and **Open**.

**On the Android emulator**

1. Start an emulator from Android Studio (**Device Manager**). We tested on **Medium Phone, API 37, Google Play, ARM64**.
2. Drag `app-release.apk` onto the emulator window, then open **GranPal** from the app list.

### Permissions GranPal asks for

The first time you choose Grandpa, GranPal asks for these one after the other. The first is Android’s own question; before the others GranPal says why. You can refuse any of them: everything still opens, and only the feature named here is affected. GranPal does not repeat a question you refused, unless you choose **Reset demo data**.

| Permission | Used for | If refused |
|---|---|---|
| Location, “While using the app” | Grandpa’s place on Maria’s map | The demo place in Athens stays |
| Notifications (also asked in Maria’s role) | Reminders and alerts | They are visible only inside the app |
| Full-screen alerts (Android 14 or newer, only if they are not allowed already) | The fall check over the lock screen | It comes as a normal notification |
| Location, “Allow all the time” | A fresh place in an SOS sent while GranPal is closed | The last saved place is sent |
| Microphone | Voice answers | Buttons and typing work. The voice assistant may ask again |

## 2. Ten-minute tour

**Start.** On the first screen choose **I want help and reminders** (Grandpa) or **I look after a loved one** (Maria). **Read this screen aloud** speaks the choices.

### A. A medication, from Maria to Grandpa and back

1. As Maria, open **Medications → Add medication**, fill in the form and save. Choose a time a few minutes from now: a time more than an hour ago shows as missed at once, without an alert.
2. Demo Controls → **Switch role (keep data)**. As Grandpa, open Demo Controls → **Trigger medication reminder** and pick the new medication.
3. Tap **I’ve taken it**. Switch back to Maria: the dose shows **Confirmed**, also after closing and reopening the app.

Real reminders come as Android notifications at the dose time, and again 15 minutes after **Remind me later**. A dose not confirmed within **60 minutes** counts as missed: its card says **Not confirmed by Grandpa** and Maria is told. To see this at once, choose Demo Controls → **Miss the next dose** as Maria.

### B. SOS

1. As Grandpa, **hold SOS for two seconds** (a short tap does nothing, on purpose). **SOS sent** opens.
2. Press Android’s Back, switch to Maria and tap the red alert card: she sees what happened and where.
3. Switch back to Grandpa and tap **View active SOS**: Maria now shows **Seen**. **Cancel – I’m fine** closes the alert as a false alarm.

### C. A fall

1. As Grandpa, choose Demo Controls → **Trigger fall**. **Are you okay?** counts down from 20 seconds.
2. Tap **I’m OK** or **I need help**, say it aloud, or do nothing: with no answer the SOS is sent by itself. An unclear spoken answer is never taken as “I’m OK”; GranPal asks again.

GranPal also detects real falls (a moment of falling, a hard hit, then stillness), even with another app open, the screen off or GranPal swiped away. In Grandpa’s role a permanent notification, **GranPal is watching for falls**, shows that this is on. Putting the phone on a desk or knocking it is not a fall. To try it on a real phone, drop it on a bed from about 40 cm and leave it still for two seconds. A slow slide to the floor, with no moment of falling, can be missed; the SOS button is there for that.

### D. Voice assistant

1. As Grandpa, tap **Voice assistant** and say, for example, “Call my daughter”, “Send a help alert” or “I’m fine”. You can also tap one of the suggestions, or the keyboard icon to type.
2. A spoken SOS request starts a five-second countdown. Say “Cancel” (or tap **Cancel**) to stop it; otherwise **SOS sent** opens automatically. Typing a request, tapping the suggestion chip or tapping **Send SOS** still asks for confirmation first. Grandpa can cancel an active SOS from **SOS sent**.

Speech becomes text through Android. What it means is decided by a small classifier that we trained and that runs on the phone: no online AI service and no large language model.

### E. The rest of Maria’s app

- **Home:** **Call Grandpa** (dialer) and **View alerts**, the history by day.
- **Location:** move and zoom the map, **Get directions** (Google Maps).
- **Medications:** the card **Move Vitamin D to 14:30?** appears because Grandpa keeps confirming late. **Use 14:30** changes the time from tomorrow.
- **More:** **Connected people** (invite a caregiver), **Grandpa’s settings** (voice prompts, vibration) and **Notifications**.

## 3. Trying the sensors on the emulator

Open the emulator’s **Extended controls** (the **⋮** button).

- **Fall:** **Virtual sensors → Device pose → Move**: as Grandpa, drag the **Y** slider quickly up and down from end to end for about two seconds. Then let go and leave it still for two seconds. The **X** slider does not work, because moving sideways is not falling. The slider does not always work the first time; **Demo Controls → Trigger fall** always shows the same check.
- **Location:** set a place in Athens first (**Location** → search “Syntagma Square” → **Set Location**); the emulator starts in California. Grandpa’s place then follows it on Maria’s map.
- **Microphone:** turn on **Microphone → Virtual microphone uses host audio input** before speaking.
- **Vibration** cannot be felt on an emulator.

## 4. Good to know

- **Internet** is needed only for the map pictures (OpenStreetMap), for street names of new places, and for speech recognition when the phone has no offline English speech pack. Everything else works offline.
- **Simulated on purpose:** the 112 call, and delivering the SOS to another phone (that would need a server). Both are labelled in the app. **Call Maria**, **Call Grandpa** and **Get directions** open the real dialer and Google Maps; nothing is dialled until you press call.
- **Both people’s notifications arrive on the same phone.** Tapping one opens the right screen in the right role.
- **Lock screen:** in Grandpa’s role GranPal stays visible over the phone’s lock screen, so that he can answer the fall check without unlocking. Maria’s screens stay behind the lock.
- **Battery:** watching for falls with the screen off uses extra battery. It runs only in Grandpa’s role. **Force stop** in Android’s settings ends it until GranPal is opened again.
- Grandpa is the only active person. Grandma and Aunt Eleni are shown as unavailable.
- **Simplified for this demo:**
  - Android holds the next reminder of each medication. Opening GranPal schedules the one after it.
  - GranPal looks for missed doses while it is open, and when it is opened later the same day. Doses missed on earlier days, with GranPal closed all day, are saved in the history without an alert.
  - If you swipe GranPal away while **Are you okay?** is open on the screen, that check ends. A fall detected while GranPal is already closed is not affected.

## 5. Technical information

- **Android:** `minSdk 24` (Android 7.0), `targetSdk 36`, `compileSdk 37`. **Tested image:** Medium Phone, API 37, Google Play, ARM64.
- **Built with:** Flutter `3.50.2` (stable), Dart `3.14.2`.
- **Storage:** a local SQLite database (`sqflite`). Every screen reads and writes through one shared store, so a change in one role shows in the other.
- **Packages from pub.dev:** `material_ui` (Material 3 components), `sqflite` (storage), `flutter_map` and `latlong2` (map), `flutter_tts` (speech), `speech_to_text` (microphone), `vibration`, `geolocator` and `geocoding` (GPS and street names), `sensors_plus` (accelerometer), `flutter_local_notifications` and `timezone` (reminders and alerts), `flutter_foreground_task` (fall detection outside the app).
- **AI use** is declared in `AI_USE.md`.

```text
lib/
├── theme/        Design tokens from Figma: colours, text styles, spacing
├── widgets/      Atomic Design: atoms → molecules → organisms → templates
├── screens/      shared (S0), elder (E1–E5a), caregiver (C1–C10), dev (design gallery)
├── data/         Models, demo data, repository, SQLite and in-memory storage
├── services/     Thin wrappers over Android features and the voice classifier
└── main.dart     Role routing, safety flow, Demo Controls
test/             Unit, storage and widget tests
tool/             Scripts that made the app icons and trained the voice classifier
```

To build it from the source files:

```bash
flutter pub get
flutter test
flutter run                   # on a running emulator or phone
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

## 6. Links

- **APK / ZIP in the cloud:** *(add only if the Helios upload fails)*
- **Video (up to 3 minutes):** *(optional)*

## 7. Differences from the Phase 2 prototype

Codes such as S0, E1–E5 (Grandpa) and C1–C10 (Maria) are the names of the screens in our Figma file.

- **App icon and start-up screen.** The phone shows the GranPal logo as the app icon and on the start-up screen, on the app background `#FFFAF4`. Figma has no logo. The icon uses only the picture (house and two people): Android writes “GranPal” under it.
- **Card headings in normal case.** The small top line of the information cards reads “08:00 · Scheduled dose” instead of Figma’s capitals “08:00 · SCHEDULED DOSE”. Normal case is easier to read.
- **Frequency field on C4 shows its arrow.** The C4 frame hides the down arrow, while the Frequency Selector component it uses shows it. The app follows the component, so the field looks like a list you can open.
- **Open Frequency field.** It uses the Select Field’s Focused state (2 dp green outline) and its arrow points up. Figma’s open Frequency Selector keeps the 1 dp outline and the down arrow, and leaves the Focused state unused.
- **Icons.** The app uses similar Material icons instead of Figma’s own 27-icon set (`GranPal/Icon/…`), so no extra package is needed. Shapes differ slightly; meaning and position are the same.
- **SOS progress ring.** While SOS is held, a white ring fills over the two seconds as well as the darker circle and **Keep holding**. Figma has no ring; it shows how long is left.
- **SOS text at large font sizes.** “SOS / Hold 2 seconds” shrinks to stay inside the circle at the largest Android font sizes.
- **View active SOS on E1.** E1 shows this button while an alert is open, so Grandpa can return to **SOS sent**. Figma has no such state.
- **Back on SOS sent.** Like Figma, there is no Back arrow. Android’s Back gesture still returns to E1 with the alert open, and the delivery statuses keep updating, also after the app is closed and opened again.
- **Seen on SOS sent.** Figma’s prototype turns both caregivers to Seen after two seconds. In the app, delivery is still simulated (Sending → Delivered), but Maria’s **Seen** is real: it appears when she opens the alert in her role. Nikos stays **Delivered**, so the demo shows both cases.
- **SOS with location sharing off.** An SOS or a fall answer carries Grandpa’s location only while his location sharing is on, so E1’s “Your location is private” also holds in an emergency. SOS sent then shows “Location not shared / Location sharing is off.” Figma only shows the shared location. No screen turns sharing off yet; the rule is covered by tests.
- **Simulations are labelled.** The 112 button says **Call 112 (simulation)** and the delivery card says “Notified · simulated”. Figma says **Call 112** and “Notified”.
- **Who is alerted on E2.** Under the countdown, E2 adds “If you do not answer, we will alert Maria and Nikos.” Figma shows only the countdown.
- **Accessible SOS.** A screen reader or keyboard can activate SOS through a confirmation dialog, because a two-second hold is hard with those tools. Figma has only the hold.
- **Open reminder on E1.** E1 keeps an **Open reminder** button under the next-medication card alongside the real scheduled Android reminder notifications, so Grandpa can also open his next dose early or anytime during a demo.
- **Early doses.** A dose that is not due yet opens E4 as **Your next medication** / **Not due yet** with **Remind me at 14:00**, so Grandpa can confirm it early without the dose showing Pending before its time. Figma has only the due state.
- **Dose cards on C1 and C3.** Every card shows the dose and frequency (“1 tablet · Daily”) with today’s status in a Status Badge below. Figma shows the status as text, and the dose and frequency only on a newly added card.
- **Weekly day.** A Weekly card names its day (“Weekly on Thursday”). Figma has no Weekly example.
- **Buttons at large font sizes.** At Android font sizes above 130 %, or on screens less than 600 dp tall, the bottom buttons of S0, E2, E4, E5 and the call screen scroll with the content instead of staying fixed. Fixed buttons would cover half the screen. E1 always scrolls as one page, so extra buttons (such as **View active SOS**) never hide the SOS circle. When everything fits, all screens look as in Figma.
- **Permission questions.** Figma shows none. The app asks for Android’s permissions one at a time (see section 1). Grandpa’s real place then appears on C1, C2, C5 and E5, with the street name Android gives (for example “Platia Sintagmatos, Athina”) or coordinates when offline.
- **Spoken prompts and vibration.** Figma is silent. The app reads S0 aloud on request and speaks the prompts of E2 (fall check) and E4 (medication reminder), then listens for the answer; it also vibrates with a different pattern for the SOS hold (E1), the fall check (E2, stronger for the last 5 seconds) and the reminder (E4). **Grandpa’s settings → Voice prompts** and **Vibration** turn them off. GranPal speaks with Google’s “Voice IV” (US English) when the phone has it, and otherwise with the phone’s default English voice.
- **Local notifications and background fall detection.** Figma has no notification or background service designs. On Android, GranPal uses a monochrome white outline of the logo (`ic_stat_granpal`) in the status bar and schedules medication reminders for Grandpa at each dose time and 15 minutes after **Remind me later** (tapping opens E4). While Grandpa’s role is active, a foreground service (“GranPal is watching for falls”) keeps fall detection running outside the app and posts a full-screen safety check with **I need help** and **I’m OK** banner actions if a fall occurs when another app is open, the screen is off, or GranPal was swiped away. On the same phone (one-phone demo), Maria receives notifications for falls/SOS (tapping opens C5 and marks Maria **Seen** on Grandpa’s E5), cancelled alerts (tapping opens C10), missed doses when the C9 switch is on (tapping opens C10), and new F14 reminder suggestions when the C9 switch is on (tapping opens C3a).
- **Real map instead of Figma’s drawing.** C1, C2 and C5 show a real OpenStreetMap map (package `flutter_map`, no account or API key), as Figma’s Map Card note planned for this phase. The sizes, the green dot and the footer follow Figma. Only the C2 map moves, so the other pages still scroll normally, and C2 adds a **Centre on the location** button that Figma does not have. Street names come from OpenStreetMap, so in Athens they are in Greek. The map shows “© OpenStreetMap contributors”, as OpenStreetMap’s licence requires; this credit is 11 sp, smaller than our 14 sp caption, so it does not cover the map. It is underlined and opens OpenStreetMap’s copyright and licence page in the browser, as their attribution guidelines ask. The Location tab’s map loads only once the tab is opened, so no map tiles are downloaded for a map nobody sees. With no shared location, Figma’s drawn map is shown.
- **C2 map height.** The C2 map is Figma’s 464 dp when it fits. When the red alert card is above it, the map gets shorter so **Get directions** stays on screen; dragging on a map moves the map, so a page that scrolls past a big map is hard to use. Above 130 % text, C2 scrolls instead and uses Figma’s Medium 216 dp map.
- **Phones with less room.** Figma’s frame is 412 × 917 dp. A smaller phone, or a big one with a larger screen zoom, has less room. Held upright, GranPal then shows every screen a little smaller, down to 80 %, so the buttons at the bottom stay in view. Every button keeps a touch area of at least 48 dp on the real screen, as Android advises (Grandpa’s large buttons about 58 dp); a test checks this on the main screens. Android’s font size still works; above 130 % the screens are not made smaller and scroll instead.
- **Add medication stays in view.** On C3 the button is fixed at the bottom, so a long list of medications cannot push it off the screen. In Figma it follows the last card.
- **Tab labels at large font sizes.** The labels of the caregiver tabs grow with the Android font size only until “Medications” still fits on one line (about 127 % on our 411 dp test phone). Flutter allows 130 %, which broke the word in two. Figma shows only the default size.
- **Alert card on every caregiver tab.** While an alert is open, a red card above the tabs opens **Emergency alert**. Figma has no such card.
- **Emergency alert after a cancel.** If Grandpa cancels, C5 shows the **False alarm** card and **Call Grandpa** turns from red to green. Figma shows only the open alert.
- **Cancelled fall in Alerts.** A fall alert that Grandpa cancels reads “Possible fall cancelled” in C10. Figma only has “SOS cancelled”, which would hide that it was a fall.
- **Dates in Alerts.** C10 groups older alerts under the weekday, or the weekday with its date when they are more than six days old. Figma shows only TODAY, YESTERDAY and one weekday.
- **SOS explanation.** C5 says “Held the SOS button for 2 seconds.” for E1’s SOS button (and screen-reader confirmation) as in Figma, and says “Asked for help through the voice assistant.” when SOS is sent from E3.
- **Voice assistant suggestion chips and typed input (E3).** Figma’s `Our Assets` marks Suggestion Chips as static hints; in Phase 3 they work as tappable buttons going through the same classifier and SOS confirmation flow, and the top app bar includes a keyboard icon to type any phrase when speaking is not possible.
- **Without the microphone.** If GranPal cannot listen, the voice bar on E2 and E4 says “Tap to choose a reply” and the circle on E3 says “Tap or type a phrase”. Figma has only the listening and not-understood states. When E3 has stopped listening, a **Listen again** button starts it again.
- **Reminder suggestion wording.** C3a says Grandpa confirmed the dose around 14:30 “all week” only with seven or more days of data; otherwise it names the number of days (“on 3 days”).
- **Dashboard buttons.** **View alerts** and **Call Grandpa** sit side by side as in Figma. On a phone a little narrower than Figma’s 412 dp frame (our 411 dp test phone), “Call Grandpa” would wrap, so both buttons use Material 3’s 16 dp padding before the icon instead of 24 dp. With large text they stack.
- **Menu Row spacing.** Title and subtitle are 4 dp apart instead of Figma’s 8 dp, which does not fit Figma’s own 80 dp row.
- **Settings toggle rows (C8 and C9).** Only tapping the switch changes its value, so pressing the icon, text or surrounding row cannot accidentally change a setting. Fall and SOS switches remain locked on.
- **Time picker.** It opens in 24-hour typing mode with neither box highlighted. Figma highlights Hour from the start; Flutter’s picker highlights it only after a tap. Its small clock icon is Material’s outline clock, while Figma shows a filled one. At the largest Android font sizes its text stops growing at 150 %: Flutter’s dialog grows only up to 110 % text, and larger text pushed **OK** out of it.
