# AI Usage Declaration (`AI_USE.md`)

**Project:** GranPal — Human–Computer Interaction (2026–2027), Phase 3 (Flutter Functional Demo)  
**Workflow Policy:** Controlled **AI-Assisted Coding (Bottom-Up)** only — no top-to-bottom autonomous app generation, no web-chatbot copy-pasting, and no app builders.

---

## Tools Used
- **Google Antigravity** (coding assistant)
- **Dart & Flutter MCP Server** (`dart mcp-server`) + official **Flutter Agent Skills**

---

## Task Log

| Date | Area / Component | AI Tool(s) Used | How AI Assisted |
|---|---|---|---|
| 2026-12-07 | Environment & Project Setup | Antigravity, Dart & Flutter MCP Server | Installed and verified Flutter `3.50.2`, Android SDK 36, JDK 21, and VS Code extensions; scaffolded empty Flutter project with Atomic Design folders, `README.md`, `AI_USE.md`, and GitHub Actions CI/preview workflow (`flutter pub get` run via Dart MCP). |
| 2026-12-09 | Data Models, Seed Dummy Data & Repository (`lib/data/`) | Antigravity, Figma MCP (read-only reference), Google Drive CLI | Extracted all Phase 2 prototype dummy entities (people, caregivers, medications, F14 late-confirmation history, alerts, location, settings, voice/form demo constants), implemented `sqflite`-ready models, `GranPalDatabase` interface + `InMemoryGranPalDatabase`, `GranPalRepository` (`ChangeNotifier`), and unit tests on branch `feat/dummy-data`. |

*(The remaining rows are filled in at the end of the project (step 12): one row for each token, atom, molecule, organism, persistence layer, test or debugging task where AI tools helped.)*
