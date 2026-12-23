# GranPal · Phase 3 Flutter demo

Android app for the NTUA HCI course (2026–27). GranPal helps an older adult ("Grandpa") stay safe and connected with family caregivers (Maria, Nikos): fall detection, SOS, medication reminders, location sharing, a voice assistant. Phase 3 is a working Flutter demo that follows our Phase 2 Figma prototype.

- Figma file: https://www.figma.com/design/rMTbU1M8Y4RTpKEpXJpm9P/Phase-2---Figma-Prototype (pages: Our Assets, Final UI, Prototype, About)
- Plan, step-by-step checklist and screen inventory: `plan.md`, `todo.md`, `prototype-inventory.md` in the team Google Drive folder. Each teammate links them from their own `CLAUDE.local.md`. `todo.md` is the source of truth for what to build next.
- Screen codes: S0 role selection, E1–E5a elder screens, C1–C10 caregiver screens (frame names in Figma and in `prototype-inventory.md`).

## Course rules for AI use (must follow)

- Work bottom-up and only on the bounded piece you are asked for (one token set, one widget, one screen, one test, one bug). Do not build several steps at once.
- Never generate whole screens or the whole app from the Figma file or from a description. The Figma MCP may be used only to read values (colours, sizes, states) of the component being built.
- Never commit, push, merge or open pull requests. The human does all git operations.
- `AI_USE.md` is filled in once, at the end of the project (step 12). Do not propose entries for each piece.
- Explain what you changed in plain words at the end, so the human can describe it in the oral exam.

## How to work

1. Read `todo.md` and work only on the item you are asked for.
2. Follow the folder structure in `README.md` (Atomic Design: `lib/theme` → `lib/widgets/atoms` → `molecules` → `organisms` → `templates` → `lib/screens`).
3. Match the style of existing code in `lib/`. Ask before adding a new package to `pubspec.yaml`.
4. Before saying a task is done: `flutter analyze` is clean and `flutter test` passes. Add or update tests for new logic. Whoever replaces the starter screen also updates `test/widget_test.dart`.
5. Say how to check the result on the emulator (Medium Phone, API 37, Google Play, ARM64).

## Decisions (do not change without asking)

- **Data:** screens read and write only through `GranPalRepository` (`lib/data/repositories/`, a `ChangeNotifier`). Storage sits behind the `GranPalDatabase` interface: in-memory for web preview and tests, SQLite (`sqflite`) on Android. Everything is stored there, including the chosen role and settings. Demo data lives in `lib/data/seed/` and loads only on first launch. No Firebase or online services.
- **State:** `StatefulWidget` + `setState` inside a screen; the repository for shared data. No Riverpod, Bloc or other state packages.
- **Navigation:** `Navigator.push/pop`; `NavigationBar` + `IndexedStack` for the caregiver tabs (Home, Location, Medications, More). No go_router.
- **Look:** Palette B, Inter bundled as a font asset (no `google_fonts`), Material 3 components themed with our tokens. UI in English. Elder screens use 72 dp buttons and large text.
- **People:** Grandpa is the only active person; Grandma and Aunt Eleni are shown as unavailable. No person switching.
- **One-phone demo:** both roles share one database. A hidden gesture opens Demo Controls (switch role, reset demo data, trigger fall / reminder / caregiver alert).
- **Android features:** thin wrappers in `lib/services/` with a safe stand-in on the web preview: accelerometer (fall detection), GPS, text-to-speech, vibration, microphone. Calls to Maria and Grandpa open the real dialer; directions open Google Maps. Only the 112 call and SOS delivery to another phone are simulated.
- **E3 voice assistant (F3):** speech-to-text → small on-device intent classifier (SOS, call family, I'm OK) → app action → spoken reply. Clear, genuinely final spoken SOS requests start a five-second countdown with voice cancellation. Ambiguous requests need a spoken confirmation. Typed requests, chips, and the Send SOS button require confirmation. Chips stay as buttons. No large language model, no online AI.
- **F14 adaptive reminder:** average confirmation delay of 15+ minutes over 3+ days → suggest the time rounded to 15 minutes; accepting applies from tomorrow.
