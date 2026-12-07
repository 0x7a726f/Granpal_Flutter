# GranPal — Phase 3 Flutter Functional Demo

**Course:** Human–Computer Interaction (Αλληλεπίδραση Ανθρώπου – Υπολογιστή), NTUA 2026–2027  
**Phase 2 Figma Prototype:** [Phase 2 — Figma Prototype](https://www.figma.com/design/rMTbU1M8Y4RTpKEpXJpm9P/Phase-2---Figma-Prototype)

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
│   └── repositories/      # Local persistence (SQLite / SharedPreferences) + seeded demo data
├── services/              # Android subsystems (accelerometer, voice/TTS, location, alerts)
├── screens/
│   ├── shared/            # S0 Role selection
│   ├── elder/             # E1–E5a Elderly user screens
│   └── caregiver/         # C1–C10 Caregiver / Family screens
└── main.dart
```

---

## Team Development Workflow

### 1. Run Locally
```bash
flutter pub get

# Fast web preview (set Chrome DevTools responsive size to 412 x 917)
flutter run -d chrome

# Isolated component canvas (Figma Assets-style live preview)
flutter widget-preview start

# Android Emulator (or connected USB Android device)
flutter emulators --launch GranPal_Pixel_API36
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
- **Tested Emulator Image:** Google APIs Intel `x86_64` Atom System Image (API 36), Pixel 7 (`412×915` dp)
- **Release APK / Cloud Link:** *(add link here if uploaded externally)*

### Differences from Phase 2 Prototype *(Optional)*
- *(Document any intentional adjustments made during implementation.)*

### Demo Video *(Optional, ≤ 3 min)*
- *(Add screen recording link here.)*
