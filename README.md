# GranPal — Phase 3 Flutter Functional Demo

**Course:** Human–Computer Interaction (Αλληλεπίδραση Ανθρώπου – Υπολογιστή), 2026–2027  
**Phase 2 Figma Prototype:** [Phase 2 — Figma Prototype](https://www.figma.com/design/rMTbU1M8Y4RTpKEpXJpm9P/Phase-2---Figma-Prototype)

## One-phone medication demo

Long-press the app bar title to open **Demo Controls**. Choose **Switch role (keep data)** to switch between caregiver and elder on the same phone.

1. As caregiver, open **Medications**, choose **Add medication**, and save.
2. Switch to elder. In **Demo Controls**, choose **Trigger medication reminder** and select the medication you just added.
3. Tap **I've taken it**, switch back to caregiver, and open **Medications** to see **Confirmed**.

## Elder safety demo

1. As Grandpa, hold **SOS** for two seconds. The circle darkens and says **Keep holding**; a short tap or early release leaves you on the elder home. A screen reader or keyboard opens a confirmation instead ("Send SOS to Maria and Nikos?").
2. To test a fall, long-press **GranPal**, then choose **Trigger fall**. Tap **I'm OK** to return home, tap **I need help**, or let the 20-second countdown run out (it turns red for the last 5 seconds) to open **SOS sent**. Tap the **Listening…** bar to answer by simulated voice.
3. On **SOS sent**, Maria and Nikos go from **Sending** to **Delivered** to **Seen**, and the last shared location is shown. **Call 112 (simulation)** opens the call simulation screen (**End call** returns). **Call Maria** opens the Android dialer.
4. Choose **Cancel – I'm fine**, then **No, keep the alert** to leave it active or **Yes, I'm fine** to save it as a false alarm and return home.

Only one emergency is open at a time: a fall, a new SOS or the caregiver demo alert while an alert is open shows that same alert. On the medication reminder, the **Listening…** bar offers **I've taken it** and **Later** by simulated voice.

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
├── services/              # Android subsystems (accelerometer, voice/TTS, location, alerts)
├── screens/
│   ├── shared/            # S0 Role selection
│   ├── elder/             # E1–E5a Elderly user screens
│   ├── caregiver/         # C1–C10 Caregiver / Family screens
│   └── dev/               # Debug design gallery in Demo Controls
└── main.dart
assets/
└── fonts/inter/           # Inter 4.1 Regular / Semi Bold / Bold + OFL licence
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
- **Android SDK:** `minSdk 24` (Android 7.0), `compileSdk 36` / `targetSdk 36` (Android 16)
- **Tested Emulator Image:** Medium Phone, API 37, Google Play, ARM64
- **Release APK / Cloud Link:** *(add link here if uploaded externally)*

### Differences from Phase 2 Prototype *(Optional)*
- **Card headings in normal case.** The small top line of the information cards reads "08:00 · Scheduled dose" instead of Figma's capitals "08:00 · SCHEDULED DOSE". Normal case is easier to read.
- **Frequency field on C4 shows its arrow.** The C4 frame hides the down arrow, while the Frequency Selector component it uses shows it. The app follows the component, so the field looks like a list you can open.
- **Open Frequency field.** It uses the Select Field's Focused state (2 dp green outline) and its arrow points up. Figma's open Frequency Selector keeps the 1 dp outline and the down arrow, and leaves the Focused state unused.
- **Icons.** The app uses similar Material icons instead of Figma's own 27-icon set (`GranPal/Icon/…`), so no extra package is needed. Shapes differ slightly; meaning and position are the same.
- **SOS progress ring.** While SOS is held, a white ring fills over the two seconds as well as the darker circle and **Keep holding**. Figma has no ring; it shows how long is left.
- **SOS text at large font sizes.** "SOS / Hold 2 seconds" shrinks to stay inside the circle at the largest Android font sizes.
- **View active SOS on E1.** E1 shows this button while an alert is open, so Grandpa can return to **SOS sent**. Figma has no such state.
- **Back on SOS sent.** Like Figma, there is no Back arrow. Android's Back gesture still returns to E1 with the alert open, and the delivery statuses keep updating.
- **Simulations are labelled.** The 112 button says **Call 112 (simulation)** and the delivery card says "Notified · simulated". Figma says **Call 112** and "Notified".
- **Who is alerted on E2.** Under the countdown, E2 adds "If you do not answer, we will alert Maria and Nikos." Figma shows only the countdown.
- **Accessible SOS.** A screen reader or keyboard can activate SOS through a confirmation dialog, because a two-second hold is hard with those tools. Figma has only the hold.
- **Time picker.** It opens in 24-hour typing mode with neither box highlighted. Figma highlights Hour from the start; Flutter's picker highlights it only after a tap. Its small clock icon is Material's outline clock, while Figma shows a filled one.

### Demo Video *(Optional, ≤ 3 min)*
- *(Add screen recording link here.)*
