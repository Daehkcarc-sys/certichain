# CertiChain

**Vérification intelligente des diplômes et certificats** · ENSI, Développement Mobile (Dr Amina Jarraya)
Équipe : Amine Essid, Maryem Jawedi, Lina Mansour

A university issues a diploma, its SHA-256 fingerprint is written on a blockchain, the student shares it with a QR code, and a company checks it in one second. A free language model reads the transcript, sums up the skills, and lets recruiters search verified profiles in plain words.

**▶ Vidéo de démonstration (3 min) / demo video:** [`docs/demo/certichain-demo.mp4`](docs/demo/certichain-demo.mp4)

| Student wallet | Share by QR | Company check | Forged copy caught | Smart search |
|---|---|---|---|---|
| ![](docs/screenshots/02_student_wallet_en.png) | ![](docs/screenshots/04_share_qr_en.png) | ![](docs/screenshots/05_verify_authentic_en.png) | ![](docs/screenshots/13_forge_result_en.png) | ![](docs/screenshots/09_search_en.png) |

*Real screenshots of the app running against the backend and a local blockchain (French versions in `docs/screenshots/*_fr.png`).*

---

## Architecture

```mermaid
flowchart LR
  subgraph Phone["Flutter app (Android)"]
    UI["Views<br/>university · student · company"] --> VM["ViewModels<br/>(ChangeNotifier)"]
    VM --> Repo["Repositories"]
    Repo --> Api["ApiClient (http)"]
    Repo --> Local["sqflite cache +<br/>SharedPreferences"]
    Repo --> Bridge["MethodChannel"]
    Bridge --> Native["Kotlin: MainActivity<br/>intents · lifecycle<br/>VerificationHistoryActivity<br/>SQLiteOpenHelper"]
  end
  Api -->|REST + JWT| API["FastAPI backend"]
  API --> DB[("SQLite<br/>diplomas, shares, logs")]
  API -->|web3.py| Chain["CertiChain.sol<br/>Hardhat node / Polygon Amoy"]
  API --> LLM["Free LLM<br/>Ollama Llama 3.2 · Groq<br/>rule-based fallback"]
  Company["Recruiter scans QR"] -->|"/v/token"| API
```

**What goes on the chain:** only a 32-byte fingerprint per diploma, plus the issuing university's address. No name, no grade. The fingerprint is `SHA-256(canonical JSON of the diploma + random salt)`, so nobody can guess it from public facts, and changing a single character produces a completely different value.

**Verdicts:** `authentic`, `tampered` (the document no longer matches its fingerprint, with the changed fields listed), `revoked` (the university withdrew it, with the reason), `issuer_suspended` (the ministry suspended the university), `not_found`.

| Folder | What's inside | Tests |
|---|---|---|
| `blockchain/` | Solidity 0.8.28 contract: ministry accredits universities, universities issue / batch-issue / revoke, anyone verifies for free, per-university counters. Hardhat 2, deploy script. | 18 Mocha tests |
| `backend/` | FastAPI + SQLModel: auth by role, issuing and anchoring, share links and QR codes, verification, verification statistics, AI summary, natural-language candidate search, demo seed. | 28 pytest tests (one runs against a real node) |
| `mobile/` | Flutter 3.50 app (MVVM, provider, go_router), first-launch onboarding, QR scanner, forgery lab, offline wallet, FR/EN. Android-native Kotlin screens (history, About) and intents for the course chapters. | 15 Flutter tests, `flutter analyze` clean |
| `team/` | Task sheets for Maryem and Lina (`TEAM_TASKS.md`): goal, files, "done when" checklist, what to explain at the oral. | |

---

## Team: who owns what

The work is split in three. Each person owns their part: they know its code, run its tests, and present it at the defense.

| Member | Part | What it does | Where it lives | Course chapters |
|---|---|---|---|---|
| **Amine Essid** | Core of the app | Smart contract, FastAPI backend (issuing, sharing, verification, AI summary and search), Flutter app (three roles, scanner, forgery lab), native verification history, demo scripts | everything not listed below | all |
| **Maryem Jawedi** | Backend and blockchain | **M1 · Verification statistics**: `GET /api/university/insights?days=14` tells a university how often its diplomas are checked, per day, per verdict and per method, with its 5 most verified diplomas, plus the issued / revoked counters read from the contract (`onChain`). Shown in the app as the "Verifications (14 days)" card of the university dashboard.<br>**M2 · Per-university counters on the chain**: `issuedBy`, `revokedBy` and the free `universityStats(address)` view function. | `backend/app/routers/insights.py`, `backend/tests/test_insights.py`<br>`blockchain/contracts/CertiChain.sol` (counters), `blockchain/test/UniversityStats.test.js` | REST API, smart contracts |
| **Lina Mansour** | Mobile and Android | **L1 · First-launch onboarding**: three pages shown once, the flag kept in SharedPreferences; verification links still open directly.<br>**L2 · Native About screen**: a Kotlin `Activity` opened by an explicit intent with the server address as an extra, two implicit intents (e-mail, browser), lifecycle logged, FR/EN resources. | `mobile/lib/features/onboarding/`, `prefs_service.dart`, `app.dart` (route)<br>`AboutActivity.kt`, `res/layout/activity_about.xml`, `AndroidManifest.xml`, `native_bridge.dart`, `settings_screen.dart` | preferences, Activity lifecycle, intents, resources |

**Maryem and Lina, to get started:** clone the repo, run `setup.ps1` then `start-demo.ps1` (see below), and read your section of [`team/TEAM_TASKS.md`](team/TEAM_TASKS.md). It lists every file of your part, its "done when" checklist and the questions to prepare for the oral (why a `view` function costs no gas; explicit vs implicit intents; where Android stores the onboarding flag). Check your part with:

```powershell
cd backend;    .\.venv\Scripts\pytest -q tests\test_insights.py         # Maryem, M1
cd blockchain; npx hardhat test test\UniversityStats.test.js            # Maryem, M2
cd mobile;     flutter run   # Lina: first launch shows onboarding; Settings → About opens the native screen
                             # Logcat filter "CertiChain/About" shows the lifecycle
```

Work on your own branch (`maryem/...`, `lina/...`) and open a pull request when you change something.

---

## Run it on Windows

**Install once:** [Node.js 20+](https://nodejs.org), [Python 3.11+](https://www.python.org/downloads/) (tick "Add to PATH"), [Flutter 3.50 stable](https://docs.flutter.dev/get-started/install/windows/mobile) with Android Studio and an emulator. Optional, for the real AI: [Ollama](https://ollama.com), then `ollama pull llama3.2:3b` and `ollama pull nomic-embed-text`.

> The app imports Material from `package:material_ui`, which is how Flutter 3.50 ships it. An older Flutter will not compile it; run `flutter upgrade` first.

```powershell
cd certichain
powershell -ExecutionPolicy Bypass -File .\setup.ps1        # once: npm, Python venv, flutter pub get
powershell -ExecutionPolicy Bypass -File .\start-demo.ps1   # every time: node + deploy + seed + API
cd mobile
flutter run                                                 # on the Android emulator
```

`start-demo.ps1` opens two windows (blockchain node and API). Keep them open during the demo. It always starts a **fresh** chain, so the on-chain counters match the database.

- **Emulator:** the app's default server address `http://10.0.2.2:8000` already points to your PC.
- **Real phone (defense setup):** turn on Windows *Mobile hotspot* on the PC and join it from the phone. The PC is then always `192.168.137.1`, so build the APK with that address baked in and install it once:
  ```powershell
  cd mobile
  flutter build apk --release --dart-define=SERVER_URL=http://192.168.137.1:8000
  adb install -r build\app\outputs\flutter-apk\app-release.apk   # phone plugged in by USB, USB debugging on
  ```
  Start the hotspot **before** `start-demo.ps1`, so the QR codes carry `192.168.137.1` too. Windows Firewall needs an inbound rule for TCP 8000 (one admin command: `New-NetFirewallRule -DisplayName 'CertiChain API 8000' -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Any`).
- **Real phone over USB (works even when the PC's VPN or firewall drops traffic from the hotspot, e.g. Cloudflare WARP):** the phone reaches the PC through the cable, with no network at all.
  ```powershell
  $env:DEMO_IP = "127.0.0.1"; .\start-demo.ps1        # QR codes then carry 127.0.0.1, which the phone forwards to the PC
  cd mobile
  flutter build apk --release --dart-define=SERVER_URL=http://127.0.0.1:8000
  adb install -r build\app\outputs\flutter-apk\app-release.apk
  adb reverse tcp:8000 tcp:8000                          # redo it after every replug
  ```
  On Xiaomi / HyperOS, also turn on *Developer options → Install via USB* and accept the prompt on the phone within a few seconds. Check with `http://127.0.0.1:8000/api/health` in the phone's browser.
- **Real phone on the same Wi-Fi instead:** Settings → server address → `http://<PC IP>:8000` (the script prints it). School Wi-Fi often blocks devices from reaching each other; the hotspot avoids that.
- **Keep the project in a path without accents** (e.g. `C:\dev\certichain`): the Android build refuses non-ASCII paths such as `3eme année`.
- **With Ollama** (`ollama pull llama3.2:3b`): the first call after Ollama starts loads the model (about 45 s), then a summary takes about 5 s and is cached. Open one summary before the demo to warm it up.
- **Without Ollama:** everything works; the AI falls back to a rule-based analyser and the app says so in Settings → System status.
- **API documentation:** http://localhost:8000/docs

<details>
<summary>Manual steps (what the scripts do)</summary>

```powershell
# terminal 1
cd blockchain; npm install; npx hardhat node
# terminal 2
cd blockchain; npx hardhat run scripts/deploy.js --network localhost
cd ..\backend; python -m venv .venv; .\.venv\Scripts\pip install -r requirements.txt
.\.venv\Scripts\python -m app.seed
.\.venv\Scripts\uvicorn app.main:app --host 0.0.0.0 --port 8000
# terminal 3
cd mobile; flutter pub get; flutter run
```

Tests: `cd blockchain; npx hardhat test` · `cd backend; .\.venv\Scripts\pytest -q` · `cd mobile; flutter test`

**How the code works, file by file, with likely defense questions:** [`docs/CODE_GUIDE.md`](docs/CODE_GUIDE.md).
</details>

<details>
<summary>Optional: Polygon Amoy testnet</summary>

1. Create a **test-only** wallet in MetaMask, get free Amoy POL from a faucet.
2. `blockchain/.env`: `AMOY_RPC_URL=https://rpc-amoy.polygon.technology` and `DEPLOYER_PRIVATE_KEY=0x...`
3. `npx hardhat run scripts/deploy.js --network amoy` → writes `backend/app/chain/deployment.amoy.json`.
4. `backend/.env`: `CHAIN_RPC_URL=https://rpc-amoy.polygon.technology`, `DEPLOYMENT_FILE=app/chain/deployment.amoy.json`, `UNIVERSITY_PRIVATE_KEY=0x...`, `EXPLORER_TX_URL=https://amoy.polygonscan.com/tx/`.

Never put a wallet that holds real money in these files.
</details>

---

## Demo accounts (password `demo1234`)

| Role | E-mail | What to show |
|---|---|---|
| University | `registrar@ensi.certichain.tn` | Dashboard, issue a diploma, revoke one |
| Student | `amine.essid@ensi.certichain.tn` | Wallet, share by QR, forgery lab |
| Company | `talent@novatech.certichain.tn` | Scan, verification result, smart search |

Seeded on purpose: **Mehdi Jlassi**'s diploma is revoked on chain (fraud), and **Omar Gharbi**'s record was edited in the database after anchoring (mention and GPA inflated), so it shows as tampered.

## Five-minute demo script

1. **University** (ENSI): show the dashboard and the chain strip (network, block number). Tap *Issue a diploma*, fill a short form, *Sign and anchor* → the dialog shows the fingerprint, transaction and block.
2. **Student** (Amine): open the wallet, tap the ENSI diploma, read the AI skills analysis. *Share by QR code* → type "NovaTech", create the link.
3. **Company** (NovaTech): *Scan a QR code* on a second device or emulator, or paste the link → **Authentic**, four green checks, AI summary.
4. **Forgery lab** (student): change the GPA from 16.40 to 19.50. The phone recomputes the hash live and it no longer matches. *Ask the blockchain* → **Forged**, with `degree.gpa: official 16.40 / submitted 19.50`.
5. **Fraud cases** (company): paste Omar's or Mehdi's fingerprint → **Forged** / **Revoked by the university** with the reason.
6. **Smart search** (company): "ingénieur IA et cybersécurité diplômé ENSI" → ranked verified candidates with the evidence for each skill.
7. **Android native** (Settings): *Native verification history* opens a Kotlin screen backed by SQLite; tap a row to return to Flutter with the result.

---

## Credits and references

Patterns we followed, so the app doesn't look like a template dump:

- **Architecture:** Flutter team's [App architecture guide](https://docs.flutter.dev/app-architecture/guide), [case study](https://docs.flutter.dev/app-architecture/case-study) and [recommendations](https://docs.flutter.dev/app-architecture/recommendations) (views → view models → repositories → services, dependency injection with `provider`).
- **Folder structure:** Andrea Bizzotto, [Flutter Project Structure: Feature-first or Layer-first?](https://codewithandrea.com/articles/flutter-project-structure) (feature-first).
- **Design:** [Material 3](https://m3.material.io) components; diploma cards laid out like wallet passes; the wavy background is a guilloche pattern, the security engraving used on banknotes and paper diplomas, drawn with a `CustomPainter`.
- **Fonts:** Fraunces, Inter and JetBrains Mono from [Google Fonts](https://fonts.google.com) (SIL Open Font License).
- **Blockchain:** [Hardhat](https://hardhat.org) docs and toolbox, [ethers v6](https://docs.ethers.org), [web3.py](https://web3py.readthedocs.io).
- **AI:** [Ollama](https://ollama.com) with Meta's Llama 3.2 and `nomic-embed-text`; any OpenAI-compatible free tier (e.g. Groq) as an alternative.
- **Packages:** `mobile_scanner`, `qr_flutter`, `share_plus`, `sqflite`, `shared_preferences`, `go_router`, `flutter_animate`, `google_fonts`.

## What was and wasn't run before hand-in

- Ran: contract tests (18), backend tests (28, including one against a live Hardhat node), Flutter analyzer and tests (15), a release APK build installed and driven on a real Android phone over USB (the wallet, search and university screenshots come from it; the others from a web build against the same backend and chain), and a Kotlin compile of the native Android files.
- Not run: the live Ollama model (the rule-based fallback and the LLM parsing code are tested), and a Polygon Amoy deployment. Run `flutter run` on the emulator once before the defense.
