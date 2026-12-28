# CertiChain: code guide for the oral defense

This guide explains the whole code base, file by file, so that each of us can answer questions about any part of it. Every statement below comes from the code in this repository. Paths are relative to the repository root.

Ownership markers:

- **[M1 Maryem]** verification statistics API (`backend/app/routers/insights.py`, `backend/tests/test_insights.py`)
- **[M2 Maryem]** per-university counters in the contract (`issuedBy`, `revokedBy`, `universityStats`, `blockchain/test/UniversityStats.test.js`)
- **[L1 Lina]** first-launch onboarding (`mobile/lib/features/onboarding/`, `prefs_service.dart`, redirect in `app.dart`)
- **[L2 Lina]** native About screen (`AboutActivity.kt`, `activity_about.xml`, manifest entry, `openAbout` in `native_bridge.dart` and `MainActivity.kt`, About row in `settings_screen.dart`)
- Everything else: Amine (core).

Contents:

1. The big picture
2. Blockchain (`blockchain/`)
3. Backend (`backend/`)
4. Mobile (`mobile/`)
5. Course concepts: where they are in the code
6. Questions the professor may ask

---

## 1. The big picture

### 1.1 Three roles

| Role | Demo account (password `demo1234`) | What they do in the app |
|---|---|---|
| University | `registrar@ensi.certichain.tn` | Issues diplomas (the fingerprint is anchored on the blockchain), revokes them, sees a dashboard with statistics |
| Student | `amine.essid@ensi.certichain.tn` | Sees the diplomas in a wallet, shares one with a QR code / link, exports the JSON credential, plays with the forgery lab |
| Company | `talent@novatech.certichain.tn` | Scans a QR code or pastes a link / hash, gets a verdict, reads an AI summary, searches verified candidates in plain language |

The role is a column of the `User` table (`backend/app/models.py`, `role: str  # university | student | company`). The backend enforces it with `require_role(...)` (`backend/app/security.py`); the app uses it to pick the home screen (`SessionController.homeFor` in `mobile/lib/features/auth/session_controller.dart`).

There is a fourth, implicit role on the chain: the **admin** (the "Ministry"), the account that deployed the contract. Only it can accredit or suspend universities.

### 1.2 End-to-end flow

1. **Issue.** The university fills the form (`IssueDiplomaScreen`). The backend creates a `Diploma` row with a random salt (`routers/university.py: issue`).
2. **Hash.** The backend builds the official JSON document of the diploma (`services/hashing.py: build_document`), serialises it canonically (sorted keys, no spaces, UTF-8) and computes `SHA-256` → `0x` + 64 hex characters (`fingerprint`).
3. **Anchor.** The backend calls `issueDiploma(bytes32)` on the `CertiChain` contract with the university's wallet (`services/blockchain.py: NodeLedger.issue`). Only the 32-byte hash and the issuer address go on chain. The transaction hash and block number are saved in the DB row.
4. **Share by QR.** The student creates a share link (`POST /api/student/diplomas/{id}/share`): a random token, an expiry date, a URL `http://<server>/v/<token>`, and a QR code of that URL.
5. **Verify.** The company scans the QR. The backend finds the diploma behind the token, **recomputes** the hash from the database data, compares it with the anchored hash, and asks the contract (free `view` call) whether the hash exists, who issued it, whether it is revoked and whether the issuer is still accredited (`services/verification.py: verify_document_hash`). Result: a verdict among `authentic`, `tampered`, `revoked`, `issuer_suspended`, `not_found`.
6. **AI summary and search.** For an authentic diploma, the app shows a skill analysis written by a free LLM (Ollama Llama 3.2 or an OpenAI-compatible API such as Groq), with a rule-based fallback (`services/llm.py`). Companies can search candidates in natural language; only diplomas re-verified against the chain are searchable (`routers/ai.py: candidate_search`, `services/search.py: rank`).

### 1.3 Walk-through: "a company scans a QR code"

This is the most likely question. Follow the request from the camera to the blockchain and back.

**On the phone (Flutter)**

1. `CompanyHomeScreen` (`mobile/lib/features/company/company_home_screen.dart`): tapping the scan card runs `context.push('/scan')`.
2. `ScanScreen` (`features/company/scan_screen.dart`): a `MobileScanner` widget (camera, needs the `CAMERA` permission) calls `_onDetect`. It reads `rawValue`, then `VerifyRepository.parse(raw)` extracts the token with the regex `/v/([A-Za-z0-9_\-]{6,})` (or a 64-hex hash). Then `context.pushReplacement('/v/<token>')`.
3. `app.dart`: the go_router `redirect` lets `/v/...` through even when not logged in (it is in the `public` list). The route `/v/:token` builds `VerificationScreen(token: ...)`.
4. `VerificationScreen._load` (`features/company/verification_screen.dart`) calls `VerifyRepository.byShare(token, lang)` together with a 900 ms `Future.delayed` (so the "querying the blockchain" animation is visible), using `Future.wait`.
5. `VerifyRepository.byShare` (`data/repositories/repositories.dart`) calls `ApiClient.get('/api/verify/share/<token>', query: {lang, verifier: 'app'})`.
6. `ApiClient._send` (`data/services/api_client.dart`) does the HTTP GET with `package:http`, adds `Authorization: Bearer <jwt>` if a token is stored, waits up to 45 s, decodes the UTF-8 body as JSON, and throws `ApiException` for status ≥ 400 or network errors.

**On the server (FastAPI)**

7. `routers/verify.py: verify_share(token, lang, verifier)` runs. FastAPI injects a DB `Session` through `Depends(get_session)` (`app/db.py`).
8. `resolve_share` looks up the `ShareLink` by token: 404 if unknown, 410 if revoked by the student or expired. It loads the `Diploma`.
9. `link.views += 1`, then `services/verification.py: verify_document_hash(session, d.document_hash, lang, "qr", diploma=d, verifier=...)`:
   - `get_ledger()` returns the real `NodeLedger` (Hardhat node reachable) or the `SimulatedLedger`.
   - Integrity: `build_document(diploma, university)` then `fingerprint(...)`; compares the recomputed hash with `diploma.document_hash` (the one anchored at issue time).
   - Chain lookup: `ledger.verify(hash)` → `NodeLedger.verify` → `self.contract.functions.verify(bytes32).call()` (web3.py sends an `eth_call` JSON-RPC to the node; no transaction, no gas) → the contract's `verify` view function returns `(exists, revoked, issuer, universityName, issuerActive, issuedAt, revokeReason)` → wrapped in a `ChainRecord`.
   - The verdict is decided (see 3.6), the result dict is built (checks, diploma public data, chain info), and a `VerificationLog` row is inserted and committed.
10. FastAPI serialises the dict to JSON.

**Back on the phone**

11. The JSON becomes a `VerificationResult` (`data/models/models.dart`). `VerifyRepository._log` sends a row to Kotlin through `NativeBridge.logVerification` → MethodChannel `tn.ensi.certichain/native` → `MainActivity.handle` case `"logVerification"` → `HistoryDbHelper.insert` (native SQLite).
12. `FutureBuilder` shows `_ResultView`: coloured seal (`AppColors.verdict`), the list of checks, the revoke reason, the changed fields if any, and for an authentic shared diploma an `AiSummaryCard(shareToken: ...)`, which calls `GET /api/ai/share/<token>/summary` (`routers/ai.py: shared_summary`).

**Without the app:** any phone camera opens the URL `/v/<token>` in a browser. `routers/system.py: public_page` runs the same `verify_document_hash` and returns a small HTML page, with a button `certichain://app/v/<token>` that opens the app through the deep-link intent filter of the manifest.

---

## 2. Blockchain (`blockchain/`)

Files: `contracts/CertiChain.sol`, `scripts/deploy.js`, `scripts/universities.json`, `hardhat.config.js`, `test/CertiChain.test.js`, `test/UniversityStats.test.js`.

### 2.1 Contract state

```solidity
struct University { string name; bool active; uint64 addedAt; }
struct Diploma { address issuer; uint64 issuedAt; bool revoked; uint64 revokedAt; string revokeReason; }

address public immutable admin;                       // the deployer = the "Ministry"
mapping(address => University) public universities;   // accredited universities, keyed by wallet
mapping(bytes32 => Diploma) private diplomas;         // keyed by the SHA-256 fingerprint
uint256 public totalIssued;
uint256 public totalRevoked;
mapping(address => uint256) public issuedBy;          // [M2 Maryem]
mapping(address => uint256) public revokedBy;         // [M2 Maryem]
```

- `admin` is `immutable`: set once in the constructor (`admin = msg.sender`), stored in the bytecode, cannot change.
- A diploma "exists" when `diplomas[hash].issuer != address(0)`. A university is "registered" when `addedAt != 0`.
- `public` state variables get an automatic getter (`universities(addr)`, `totalIssued()`, `issuedBy(addr)`...). `diplomas` is `private`: it is read only through `verify`.

### 2.2 Events

| Event | Emitted by | Indexed fields |
|---|---|---|
| `UniversityAdded(address university, string name)` | `addUniversity` | `university` |
| `UniversityStatusChanged(address university, bool active)` | `setUniversityActive` | `university` |
| `DiplomaIssued(bytes32 diplomaHash, address issuer, uint64 issuedAt)` | `_issue` | `diplomaHash`, `issuer` |
| `DiplomaRevoked(bytes32 diplomaHash, address issuer, string reason)` | `revokeDiploma` | `diplomaHash`, `issuer` |

Events are the public audit log: they are stored in the transaction receipts, are cheap compared to storage, and `indexed` fields can be filtered (for example "all diplomas issued by ENSI's address").

### 2.3 Custom errors

`NotAdmin`, `NotAccreditedUniversity`, `UniversityAlreadyRegistered`, `UnknownUniversity`, `EmptyName`, `EmptyHash`, `DiplomaAlreadyIssued`, `DiplomaNotFound`, `NotIssuer`, `AlreadyRevoked`.

Why custom errors instead of `require(cond, "message")`: a custom error is encoded as a 4-byte selector instead of a string, so it is cheaper in deployment and revert gas, and the tests can check the exact error with `revertedWithCustomError(contract, "NotIssuer")`. The backend turns them back into names in `services/blockchain.py: _readable_error` (it searches the error text for the known names).

### 2.4 Access control

- `modifier onlyAdmin`: `if (msg.sender != admin) revert NotAdmin();`
- `modifier onlyActiveUniversity`: `if (!universities[msg.sender].active) revert NotAccreditedUniversity();`. An unknown address has `active == false` (default value), so it is rejected the same way as a suspended one. This is the anti-forgery rule: a random wallet cannot anchor a fake diploma.
- `revokeDiploma` has no modifier but checks `d.issuer != msg.sender → NotIssuer`: only the university that issued a diploma can revoke it. Note that it does **not** check that the university is still active, so a suspended university can still revoke its own diplomas.
- Suspension: `setUniversityActive(addr, false)` (admin only). New issues are refused, and `verify` reports `issuerActive = false` for all its existing diplomas, which the backend turns into the verdict `issuer_suspended`.

### 2.5 Functions

| Function | Who | What |
|---|---|---|
| `constructor()` | deployer | `admin = msg.sender` |
| `addUniversity(address, string name)` | admin | rejects empty name (`EmptyName`) and duplicates (`UniversityAlreadyRegistered`), stores `{name, active: true, addedAt: block.timestamp}`, emits `UniversityAdded` |
| `setUniversityActive(address, bool)` | admin | `UnknownUniversity` if never added; sets `active`; emits `UniversityStatusChanged` |
| `issueDiploma(bytes32)` | active university | calls `_issue` |
| `issueBatch(bytes32[])` | active university | loops over `_issue`; a whole class in one transaction. If one hash fails, the whole transaction reverts (all or nothing) |
| `revokeDiploma(bytes32, string reason)` | the issuer | `DiplomaNotFound`, `NotIssuer`, `AlreadyRevoked`; sets `revoked`, `revokedAt`, `revokeReason`; `totalRevoked++`, `revokedBy[msg.sender]++`; emits `DiplomaRevoked` |
| `verify(bytes32)` view | anyone | returns `(exists, revoked, issuer, universityName, issuerActive, issuedAt, revokeReason)`; all zeros/empty if unknown (it does not revert) |
| `universityStats(address)` view **[M2 Maryem]** | anyone | returns `(name, active, issued, revoked)`; reverts `UnknownUniversity` if the name is empty (never accredited) |
| `_issue(bytes32)` private | internal | `EmptyHash` if `bytes32(0)`, `DiplomaAlreadyIssued` if it exists; stores `{issuer: msg.sender, issuedAt: block.timestamp}`; `totalIssued++`, `issuedBy[msg.sender]++`; emits `DiplomaIssued` |

### 2.6 Why only a hash is stored

- **Privacy / GDPR:** a public blockchain is readable by everyone forever. Names, grades and e-mails stay in the backend database; the chain only proves "this exact document was issued by this university at this time and is (not) revoked".
- **Cost:** storage on chain is expensive; a `bytes32` is one storage slot.
- **Integrity:** SHA-256 has the avalanche effect: changing one character of the document gives a completely different hash, so any change is detected.
- **The salt** (random 16 bytes in the document, `hashing.py: new_salt`) prevents a dictionary attack: without it, anyone knowing "Amine Essid, ENSI, 2027, Très Bien" could rebuild the document, compute the hash and find it on chain.

### 2.7 Why view calls cost no gas **[M2 Maryem]**

A `view` function promises not to modify state. When it is called from outside (not from a transaction), the client sends an `eth_call` JSON-RPC request: the node executes the function locally on its copy of the state and returns the result. Nothing is broadcast, nothing is mined, no block changes, so no gas is paid and no wallet is needed. Gas is only paid by transactions, because every node of the network must re-execute them and store the result. (If a view function were called inside a transaction, its execution would cost gas as part of that transaction.) The test `verification is a free read call: a company needs no wallet` uses `verify.staticCall` from the `company` signer.

Why the M2 counters are useful: `universityStats` gives in one free call what would otherwise require replaying all `DiplomaIssued`/`DiplomaRevoked` events. The counters cost a little extra gas on each issue/revoke (one storage write), which is the trade-off.

### 2.8 Deploy script (`scripts/deploy.js`)

1. `ethers.getSigners()`; `signers[0]` is the admin (Ministry).
2. Deploys `CertiChain`, waits for deployment, prints the address.
3. Reads `scripts/universities.json` (ENSI, UNC, ISTS, ESSTHS with `accountIndex` 1 to 4) and calls `addUniversity(signer.address, name)` for each, using Hardhat test account N as the university's wallet. On a public testnet there is usually only one key, so `signers[u.accountIndex] || admin` falls back to the admin wallet, and the loop stops after the first one (the same address cannot be registered twice).
4. Writes `backend/app/chain/deployment.json` (or `deployment.amoy.json` on Amoy) with `network`, `chainId`, `address`, `admin`, `deployedAt`, the `universities` list (`code`, `name`, `address`) and the full `abi`. This file is the bridge between the contract and the backend.

`hardhat.config.js`: Solidity `0.8.28` with the optimizer (200 runs); networks `localhost` (`http://127.0.0.1:8545`, the `npx hardhat node`) and `amoy` (Polygon testnet, `chainId 80002`, key from `DEPLOYER_PRIVATE_KEY` in `blockchain/.env`). `USE_LOCAL_SOLC=1` compiles with the npm `solc` package when the compiler download is blocked.

### 2.9 Tests (18 Mocha tests, `npx hardhat test`)

They use `loadFixture` (the deployment is snapshotted and restored for each test, so tests are fast and independent).

`test/CertiChain.test.js` (13): admin is the deployer; only the admin accredits (`NotAdmin`); duplicate or empty name rejected; `UniversityAdded` emitted; an accredited university issues and `verify` returns the right fields; a non-accredited address cannot issue; double issue and zero hash refused; batch of 3; a suspended university cannot issue and `issuerActive` becomes false; a modified document gives `exists == false`; only the issuer revokes, once, with the reason in the event; revoking an unknown hash fails; verification is a free static call.

`test/UniversityStats.test.js` (5) **[M2 Maryem]**: starts at `["ENSI", true, 0, 0]`; `issueDiploma` + `issueBatch` of 2 gives `issued = 3` for ENSI and 1 for UNC; a revocation counts only for the issuer; a suspended university keeps its counters; unknown address → `UnknownUniversity`.

Note: the tests' `fingerprint` helper uses `JSON.stringify` (not the canonical form): in these tests any 32-byte value is enough, the canonical form matters only between backend and phone.

---

## 3. Backend (`backend/`)

FastAPI (web framework), SQLModel (SQLAlchemy + Pydantic models), SQLite, web3.py, PyJWT, httpx, qrcode. Dependencies in `backend/requirements.txt`.

### 3.1 Startup (`app/main.py`)

- `lifespan` (FastAPI's startup/shutdown hook) calls `init_db()`, which runs `SQLModel.metadata.create_all(engine)` (creates missing tables).
- `CORSMiddleware` with `allow_origins=["*"]` (needed for the Flutter web build; acceptable for a demo, too open for production).
- Seven routers are included: `auth`, `insights`, `university`, `student`, `verify`, `ai`, `system`.
- Run with `uvicorn app.main:app --host 0.0.0.0 --port 8000` (`0.0.0.0` so phones on the hotspot can reach it). Interactive docs at `/docs` (generated from the routes and Pydantic models).

### 3.2 Configuration (`app/config.py`)

`Settings(BaseSettings)` reads environment variables or `backend/.env` (case-insensitive: `JWT_SECRET` fills `jwt_secret`). `backend/.env` is git-ignored; `backend/.env.example` documents the variables.

| Variable | Default | Role |
|---|---|---|
| `DATABASE_URL` | `sqlite:///<absolute path>/backend/certichain.db` (built from `BASE_DIR`) | DB file |
| `JWT_SECRET` | `change-me-in-production-certichain-2026` | HMAC key that signs the JWTs |
| `JWT_EXPIRE_HOURS` | 72 | token lifetime |
| `CHAIN_MODE` | `auto` | `auto` (node if reachable, else simulated), `node` (fail if down), `mock` (always simulated) |
| `CHAIN_RPC_URL` | `http://127.0.0.1:8545` | Hardhat node or Amoy RPC |
| `DEPLOYMENT_FILE` | `<absolute path>/backend/app/chain/deployment.json` | address + ABI written by `deploy.js` |
| `UNIVERSITY_PRIVATE_KEY` | empty | only for a public testnet (sign locally) |
| `EXPLORER_TX_URL` | empty | e.g. `https://amoy.polygonscan.com/tx/` |
| `LLM_PROVIDER` | `ollama` | `ollama`, `openai`/`groq`/`openai-compatible`, or `rules` |
| `OLLAMA_URL`, `OLLAMA_MODEL`, `OLLAMA_EMBED_MODEL` | `localhost:11434`, `llama3.2:3b`, `nomic-embed-text` | local LLM |
| `OPENAI_BASE_URL`, `OPENAI_API_KEY`, `OPENAI_MODEL` | Groq URL, empty, `llama-3.1-8b-instant` | OpenAI-compatible API |
| `LLM_TIMEOUT_SECONDS` | 60 | |
| `PUBLIC_BASE_URL` | empty | base URL written in QR codes; empty = URL the app called. `start-demo.ps1` sets it to `http://<PC IP>:8000` |
| `SHARE_LINK_DAYS` | 30 | declared but not used: the validity comes from the request body (`ShareIn.days`) |

### 3.3 Database (`app/db.py`, `app/models.py`)

`db.py` creates one `engine`. For SQLite it passes `check_same_thread=False`, because FastAPI runs synchronous endpoints in a thread pool, so a connection can be used from another thread than the one that created it. `get_session()` is a generator dependency: one `Session` per request, closed automatically after the response.

Tables (SQLModel classes with `table=True`):

| Table | Key fields | Relations |
|---|---|---|
| `University` | `code` (unique), `name`, `city`, `wallet_address`, `logo_color` | |
| `User` | `email` (unique), `full_name`, `role`, `password_hash`, `university_id`, `company_name`, `headline`, `city`, `open_to_work` | `university_id → university.id` for university staff |
| `Diploma` | `public_id` (e.g. `CC-2027-ENSI-0001`, year = graduation year), `student_name`, `student_email`, `title`, `level`, `field`, `specialization`, `mention`, `gpa`, `graduation_date`, `courses` (JSON), `projects` (JSON), `salt`, `issued_at`, `document_hash`, `tx_hash`, `block_number`, `chain_network`, `revoked`, `revoke_reason`, `ai_analysis` (JSON cache) | `university_id → university.id`; `student_id → user.id` (nullable) |
| `ShareLink` | `token` (unique), `label`, `expires_at`, `views`, `revoked` | `diploma_id → diploma.id` |
| `VerificationLog` | `document_hash`, `verdict`, `method` (`qr`/`hash`/`document`), `verifier`, `created_at` | `diploma_id → diploma.id` (nullable: a `not_found` check has no diploma) |
| `SimulatedChainRecord` | `document_hash`, `issuer`, `issued_at`, `revoked`, `revoke_reason`, `tx_hash`, `block_number` | stand-alone, used only by the simulated ledger |

Relations are plain foreign keys (no SQLModel `Relationship` attributes); the code queries them explicitly (`session.get(University, d.university_id)`). A student's diplomas are found by `student_id` **or** `student_email`, so a diploma issued before the student has an account still shows up in the wallet. Dates are stored as naive UTC (`models.utcnow`).

### 3.4 Authentication (`app/security.py`, `routers/auth.py`)

- **Password hashing:** `hash_password` uses PBKDF2-HMAC-SHA256 from the standard library, 200,000 iterations, a random 16-byte salt, stored as `pbkdf2_sha256$200000$<salt>$<hex digest>`. `verify_password` recomputes and compares with `hmac.compare_digest` (constant time, no timing leak). Slow on purpose to make brute force expensive.
- **JWT:** `create_token` signs `{"sub": user.id, "role": user.role, "exp": now + 72 h}` with HS256 and `JWT_SECRET`. The app stores it and sends `Authorization: Bearer <token>`.
- **`current_user`** (dependency): reads the bearer header via `HTTPBearer(auto_error=False)`, 401 if missing, decodes and checks signature + expiry (401 "Invalid or expired token"), then loads the user from the DB (401 if deleted). The role used for authorization is the one **in the DB**, not the one in the token.
- **`require_role(*roles)`** returns a dependency that calls `current_user` and raises 403 if the role is not allowed. Routers define `uni_only = require_role("university")` and `student_only = require_role("student")`.
- `POST /api/auth/login` lower-cases the e-mail, verifies the password, returns `{token, user}`; same error message for unknown e-mail and wrong password (does not reveal which accounts exist).

### 3.5 Endpoints

| Method and path | Access | What it does |
|---|---|---|
| `POST /api/auth/login` | public | returns JWT + user (`user_out`) |
| `GET /api/auth/me` | logged in | current user |
| `GET /api/auth/demo-accounts` | public | the three demo accounts shown on the login screen |
| `GET /api/university/stats` | university | issued / revoked / verifications counts, chain status, 8 most recent verifications |
| `GET /api/university/diplomas?q=` | university | the university's diplomas, filtered in Python on name, public id or field |
| `POST /api/university/diplomas` | university | issues a diploma (`issue`): 201, or 502 if the chain refuses |
| `POST /api/university/diplomas/{id}/revoke` | university | 404 if not its diploma, 409 if already revoked; revokes on chain first, then in the DB |
| `GET /api/university/insights?days=14` **[M1 Maryem]** | university | verification statistics (3.11) |
| `GET /api/student/diplomas` | student | wallet, newest graduation first, with `verificationCount` per diploma |
| `GET /api/student/diplomas/{id}/document` | student (owner) | the official JSON credential (`build_document`) |
| `POST /api/student/diplomas/{id}/share` | student (owner) | creates a `ShareLink` (`secrets.token_urlsafe(9)`, 1 to 365 days), returns `url` and `qrPngBase64` |
| `GET /api/student/shares` | student | the student's links with views and `active` |
| `DELETE /api/student/shares/{token}` | student (owner) | disables the link (`revoked = True`) |
| `PATCH /api/student/profile` | student | `open_to_work`, `headline` (120 chars), `city` (60 chars) |
| `GET /api/verify/share/{token}` | public | verification through a share link, method `qr` |
| `GET /api/verify/hash/{hash}` | public | verification by fingerprint, method `hash`; 422 if not 64 hex; hides the transcript (keeps only a few fields) |
| `POST /api/verify/document` | public | verification of a full JSON credential, method `document`, with field diff |
| `GET /api/verify/qr.png?data=` | public | renders any text (max 500 chars) as a QR PNG |
| `GET /api/ai/diplomas/{id}/summary?lang=&refresh=` | logged in | AI analysis; student owner, issuing university, or company if the student is `open_to_work` |
| `GET /api/ai/share/{token}/summary` | public (valid token) | AI analysis for whoever holds the share link |
| `POST /api/ai/search` | company or university | natural-language candidate search |
| `GET /api/ai/examples?lang=` | public | four example queries |
| `GET /api/health` | public | `{"status": "ok"}` |
| `GET /api/system/status` | public | chain status, LLM status, counts (shown in Settings → test) |
| `GET /v/{token}` | public | HTML verification page for phones without the app |

Errors use `HTTPException(status, detail)`; FastAPI returns `{"detail": ...}`, and `ApiClient` shows that `detail` to the user. Body validation is done by Pydantic models (`DiplomaIn`: `gpa` 0 to 20, `student_name` ≥ 3 chars; `RevokeIn.reason` ≥ 3 chars; `ShareIn.days` 1 to 365; `SearchIn.query` 3 to 300 chars), which give 422 automatically.

**Issuing in detail** (`routers/university.py: issue`): normalise the e-mail; link to an existing student account if any; `public_id = next_public_id` (`CC-<year>-<code>-<count+1 as 4 digits>`); `salt = new_salt()`; `issued_at = today`; `gpa` rounded to 2 decimals; compute `document_hash`; `get_ledger().issue(hash, uni.code)`; store `tx_hash`, `block_number`, `chain_network`; commit. The chain transaction happens **before** the DB commit.

### 3.6 Service: hashing (`app/services/hashing.py`)

`build_document(diploma, university)` returns exactly this structure:

```python
{"schema": "certichain/diploma/v1", "id": public_id,
 "university": {"code", "name"}, "student": {"fullName", "email"},
 "degree": {"title", "level", "field", "specialization", "mention",
            "gpa": "16.40", "graduationDate"},
 "courses": [{"name", "grade": "18.00", "credits": "4"}, ...],
 "projects": [...], "issuedAt": "2026-...", "salt": "<32 hex>"}
```

How the fingerprint is computed:

1. Numbers are written as **fixed strings** by `fmt_number` (`gpa` and grades with 2 decimals, credits with 0). Reason: Python, Dart VM and JavaScript do not print floats the same way (`16.4` vs `16.40`), strings are identical everywhere.
2. `canonical_json`: `json.dumps(document, sort_keys=True, separators=(",", ":"), ensure_ascii=False)`: keys sorted at every level, no spaces, accents kept as real characters (not `\u00e9`).
3. Encode as UTF-8, `hashlib.sha256(...).hexdigest()`, prefix `0x` → 66 characters, which is the `bytes32` sent to the contract (`blockchain.py: _to_bytes32` drops `0x` and converts the hex to 32 bytes).

`normalize_hash` accepts input with or without `0x`, any case, and rejects anything that is not 64 hex characters.

### 3.7 Service: blockchain (`app/services/blockchain.py`)

Two classes with the same interface (`issue`, `revoke`, `verify`, `status`, `wallet_for`, attributes `simulated` and `network`):

- **`NodeLedger`** (real chain). The constructor reads `deployment.json`, connects with `Web3.HTTPProvider` (10 s timeout), checks `is_connected()`, checks that contract code exists at the address (`get_code`; empty means the Hardhat node was restarted and the contract is gone), builds the contract object from the ABI, and maps university codes to wallet addresses.
  - Writes (`_send`): on the local Hardhat node, accounts are unlocked, so `fn.transact({"from": sender})` with the university's address from `deployment.json`. With `UNIVERSITY_PRIVATE_KEY` (testnet), it builds the transaction with the nonce and chain id, signs it locally (`sign_transaction`) and sends the raw transaction. Then it waits for the receipt (120 s); `status != 1` means reverted. Errors become `ChainError` with a readable name.
  - Reads: `verify` is `contract.functions.verify(...).call()` (free). `status` returns network, chain id, contract address, latest block, `totalIssued`, `totalRevoked`.
- **`SimulatedLedger`** reproduces the contract rules in the `SimulatedChainRecord` table (one issue per hash, only the issuer revokes, no double revoke), with fake transaction hashes. It always reports `issuer_active = True`. Every API answer carries `chain.simulated = true` and the app shows a banner (`SimulatedBanner`).
- **`get_ledger()`**: `mock` → always simulated. Otherwise it reuses the cached `NodeLedger` if `block_number` still answers; if the node is down it tries again at most every 15 s; in `auto` mode a failure falls back to the simulated ledger (logged as a warning), in `node` mode it raises. `reset_ledger_cache()` is used by the seed.

### 3.8 Service: verification (`app/services/verification.py: verify_document_hash`)

Inputs: the hash to check, the language, the method, optionally the `Diploma` row and a `submitted_document`.

1. If no diploma was passed, it looks for one whose `document_hash` equals the hash.
2. **Integrity check** (only if the diploma is known):
   - With a submitted document (`POST /api/verify/document`): `integrity_ok = (hash of the submitted document == anchored hash)`. If not, `changes = _diff(official_doc, submitted_document)`: a recursive comparison of the two dicts that returns `[{field: "degree.gpa", official: "16.90", submitted: "19.50"}]`. This is possible because we have both documents.
   - Without a submitted document (QR or hash): the official document is **rebuilt from the database** and hashed; `integrity_ok = (recomputed == anchored)`. This detects a database row edited after anchoring.
3. **Chain lookup** of the anchored hash (or the given hash if the diploma is unknown). Two cases stop here with **HTTP 503** "Blockchain injoignable / unreachable" (`_chain_unreachable`) instead of a verdict: the node raises `ChainError`, or the active ledger is the simulated fallback while the diploma was anchored on a real network (`ledger.network == "simulated"` and `diploma.chain_network` is e.g. `localhost`: the node died and `auto` mode fell back to the empty simulated ledger). A dead node must never make a real diploma look fake.
4. **Verdict**, in this order:

| Condition | Verdict |
|---|---|
| integrity failed | `tampered` |
| hash not on chain | `not_found` |
| `record.revoked` | `revoked` (reason from the chain) |
| `not record.issuer_active` | `issuer_suspended` |
| otherwise | `authentic` |

Checks returned to the app (labels FR/EN): `document_integrity`, `on_chain`, `issuer_accredited`, `not_revoked`. The result also contains the public diploma data (`public_diploma`, omitted for `not_found`), chain details (`txHash`, `blockNumber`, `explorerUrl` if `EXPLORER_TX_URL` is set), `verifiedAt`. Every call inserts a `VerificationLog` row (this is the data used by M1).

The seeded scenarios:

- **Revoked Mehdi** (`seed.py`, scenario 1): Mehdi Jlassi's ISTS diploma is revoked on chain with the reason "Fraude constatée lors des examens...". Integrity is fine, the chain says `revoked` → verdict `revoked` with the reason.
- **Tampered Omar** (scenario 2): after anchoring, the seed edits Omar Gharbi's DB row (`mention = "Très Bien"`, `gpa = 16.8`). On verification, the rebuilt document no longer hashes to the anchored value → `tampered`. Because only the edited row exists (the original values are gone from the DB and the chain holds only a hash), the backend cannot say **which** field changed: `changes` is empty for this path. The field diff exists only when the original document can be compared with a submitted one (forgery lab).

### 3.9 Service: QR (`app/services/qr.py`)

`qr_png(data)` uses the `qrcode` library, error correction level M (about 15% of the code can be damaged), dark blue on white, returns PNG bytes. The share endpoint returns it in base64; the app draws its own QR with `qr_flutter` and uses the PNG only as fallback (`errorStateBuilder` in `share_sheet.dart`).

### 3.10 Service: LLM (`app/services/llm.py`) and taxonomy (`skills_taxonomy.py`)

**Taxonomy** (`skills_taxonomy.py`): 13 categories (`ai`, `data`, `cybersecurity`, `blockchain`, `mobile`, `web`, `cloud_devops`, `networks`, `software_engineering`, `databases`, `embedded_iot`, `management`, `math_optimization`), each with a French label, an English label and keywords in both languages. `strip_accents` lower-cases and removes accents (Unicode NFD). `detect(text)` returns `{category: [matched keywords]}` using word-boundary regexes (plural `s` allowed). `to_category(name)` maps a free skill name (e.g. from the LLM) to a category: exact label/key match first, otherwise the category with the longest matching keyword.

**Providers:**

- `OllamaProvider.chat_json`: `POST {OLLAMA_URL}/api/chat` with `format: "json"`, `stream: false`, `temperature: 0.2`. `embed`: `POST /api/embed` with `nomic-embed-text`.
- `OpenAICompatibleProvider.chat_json`: `POST {base}/chat/completions` with `response_format: {"type": "json_object"}`; no embeddings (returns `None`).
- `get_provider()` returns `None` for `rules`.
- `_parse_json` extracts the text from the first `{` to the last `}` (greedy regex `\{.*\}` with `re.S`) and checks it is a JSON object. Any HTTP, parsing or key error becomes `LLMUnavailable`. `null` lists in the answer are treated as empty (`data.get("skills") or []`): the LLM summary is kept and the skills come from the rule profile. An answer that is not a JSON object (e.g. a list) raises `AttributeError`, which the callers catch with `TypeError`/`ValueError`, and falls back to the rules. Neither case gives a 500.

**Rule-based profile** (`rule_based_profile`, always computed): for each course, each detected category gets the score `grade / 20` (0.6 if no grade), with evidence like `Machine Learning (18.5/20)`; each project adds 0.75; field + specialization add 0.72. Per category: average of the best three scores, plus a breadth bonus of 0.04 per extra item, capped at 1.0. Skill level from the grade: ≥ 15.5 advanced, ≥ 12 intermediate, else foundation.

**`analyze_diploma(diploma, university, lang)`**:

1. `categories` always come from the rule-based profile (grounded in grades, so the score bars cannot be invented by the model).
2. If a provider is configured, it sends the system prompt `SYSTEM_ANALYSIS` ("Use only facts present in the diploma JSON. Never invent courses, grades or experience", required JSON shape, list of allowed categories) and a user message with the diploma data (the student's name, university, title, field, specialization, mention, gpa, courses, projects; no e-mail, no salt).
3. The answer is normalised: at most 15 skills, unknown category replaced through `to_category`, unknown level replaced by `intermediate`, at most 3 job titles and 3 highlights. An empty summary counts as a failure.
4. On `LLMUnavailable`: fallback to `_rule_summary` (template sentences in FR or EN), job titles from `JOB_TITLES` for the top categories, highlights from the evidence, `provider = "rules"` and `fallbackReason`.

`routers/ai.py: _summary` caches the result per language in `Diploma.ai_analysis` (a new dict is assigned so SQLAlchemy notices the change of the JSON column); `refresh=true` recomputes. A fallback answer (`fallbackReason` set, e.g. Ollama timed out) is returned but **not** cached, so the next call tries the LLM again. The first call after Ollama starts loads `llama3.2:3b` into memory (about 45 s on a laptop); after that a summary takes about 5 s, and a cached one is instant. So open one summary before the demo to warm the model up.

`provider_status()` (for `/api/system/status`): for Ollama it calls `/api/tags` (3 s timeout) to list the installed models.

### 3.11 Service: search (`app/services/search.py`, called from `routers/ai.py: candidate_search`)

**Building the pool** (`candidate_search`): students with `open_to_work = True`; for each, the non-revoked diplomas; each diploma is re-checked: on chain (`exists`, not revoked, issuer active) **and** intact (recomputed hash == anchored hash). Only those are kept. So Omar (tampered) and Mehdi (revoked) can never appear.

**`rank(query, candidates, lang, limit)`**:

1. **Understand the query** (`llm.parse_query`): rule-based first: taxonomy categories and keywords, university codes (`ENSI|UNC|ISTS|ESSTHS` as whole words), a year `20[0-4]\d`, a minimum grade from mention words (`très bien`/`very good`/`excellent` → 16, `with honors` → 15, `bien`/`good grades` → 14, `assez bien` → 12; the longest phrase is tried first so "assez bien" is not read as "bien"). Then, if an LLM is available, `SYSTEM_QUERY` asks for the same criteria in JSON and its categories, skills (mapped with `to_category`), universities, grade and year are **merged** into the rule-based ones (rules win for grade and year). A university from the LLM is kept only if the query mentions its code, name or city (`UNIVERSITY_WORDS`), because small models tend to invent this filter.
2. **Filter** each candidate's diplomas by university, graduation year and `gpa ≥ minGrade`; drop candidates with nothing left.
3. **Text similarity** between the expanded query (query + keywords + category labels) and each candidate's text (titles, fields, specializations, projects, course names): cosine of Ollama embeddings if available, otherwise a TF-IDF cosine implemented by hand (`_tfidf_cosine`: tokens without accents and stop words, `tf = 1 + log(count)`, `idf = log((n+1)/(df+1)) + 1`). Similarities are divided by the best one (`norm_sim`).
4. **Score**: if categories were requested, the candidate's best category scores (from `rule_based_profile` over all their kept diplomas) are looked up; a candidate with none of the requested categories is dropped; `coverage = sum(matched scores) / number requested`; `score = 0.75 × coverage + 0.25 × norm_sim`. Without categories, `score = norm_sim` (and zero similarity is dropped).
5. Each result has a 0 to 100 score, the matched categories with their evidence (the courses that prove them), an explanation ("Matches 2/2 requested skills: ..."), the best diploma (highest GPA) and `verified: true`. Sorted by score then name, cut to `limit`.

### 3.12 Insights **[M1 Maryem]** (`app/routers/insights.py`)

`GET /api/university/insights?days=14`, `days` validated by `Query(14, ge=1, le=90)` (so `days=0` → 422), protected by `uni_only` (student → 403). Steps:

1. `_uni(user, session)` gets the user's university; all its diplomas are loaded into a dict `{id: Diploma}`.
2. `today` (UTC date) and `start = today - (days - 1)`; `per_day` is a dict with one empty `Counter` per day, so days without verifications still appear with zeros, oldest first.
3. The `VerificationLog` rows for those diploma ids with `created_at >= start 00:00` are fetched (filter done in SQL); rows dated after today are ignored.
4. Each log adds 1 to `per_day[date][verdict]`.
5. Response: `from`, `to`, `total`, `days` (`{date, total, authentic, tampered, revoked, not_found, issuer_suspended}`), `byMethod` (`Counter` of `qr`/`hash`/`document`), `topDiplomas` (the 5 most verified, `Counter.most_common(5)`, with `publicId`, `student`, `count`), `onChain` (`{active, issued, revoked}`).
6. `onChain` comes from `get_ledger().university_stats(code)` (`services/blockchain.py`), which calls the contract's free `universityStats` view (M2). If that read fails it is `null` and the SQL statistics are still returned.

Note that `not_found` verifications have no `diploma_id`, so they are never counted for a university.

### 3.13 Seed (`app/seed.py`)

`python -m app.seed` drops and recreates all tables (`--keep` only adds what is missing), resets the ledger cache, and reads the wallet addresses from `deployment.json`. It creates 4 universities (each with a registrar account), the company NovaTech RH, and 9 students with their diplomas. Every diploma goes through the same `issue()` function as the API, so it is really anchored on chain. Then:

- Amine gets a second diploma: the preparatory cycle (MP) from ESSTHS, 2024, to show a wallet with several diplomas.
- Scenario 1: Mehdi's diploma is revoked on chain (`ledger.revoke`) and in the DB.
- Scenario 2: Omar's DB row is edited after anchoring (mention "Très Bien", GPA 16.8) to show `tampered`.

`start-demo.ps1` always starts a fresh Hardhat node, deploys, seeds, then starts the API with `PUBLIC_BASE_URL` set to the PC's hotspot or Wi-Fi IP, so that the DB and the chain always match.

### 3.14 Backend tests (29 pytest tests, `pytest -q`)

`tests/conftest.py` sets `DATABASE_URL` to a temporary file, `CHAIN_MODE=mock`, `LLM_PROVIDER=rules` **before** importing the app, seeds once per session and provides a `TestClient`.

- `test_hashing.py` (5): fingerprint is deterministic and independent of key order; one changed character changes more than 40 of the 64 hex digits; the salt changes the hash; canonical JSON is compact and keeps accents; `normalize_hash`.
- `test_api.py` (12): login and roles (401/403); full issue → share → verify `authentic` → revoke → `revoked`, and the public HTML page; Omar is `tampered`; Mehdi is `revoked`; unknown hash is `not_found` and a bad hash is 422; forged document gives `changes == [{"field": "degree.gpa", "official": "16.90", "submitted": "19.50"}]`; expired link is 410; AI summary uses `rules`; natural-language search ranks Maryem and Lina in the top 2 and never returns Omar or Mehdi, students get 403; university filter "de l'ENSI"; chain down → 503 (not `not_found`); a diploma anchored on the real node is not judged by the fallback simulated ledger (503).
- `test_llm.py` (7): with a fake provider: LLM answer used and normalised; fallback when the LLM is down; `null` lists treated as empty (LLM summary kept) and a non-object answer falls back to `rules` (no 500); query parsing without LLM (`data`, `ENSI`, 2026, 16); query parsing with LLM adds categories; a university the query does not mention is ignored; a fallback summary is not cached but an LLM one is.
- `test_insights.py` (4) **[M1 Maryem]**: 7 days returned, `total` + 1 after a hash verification, `byMethod.hash ≥ 1`; `days=0` → 422, student → 403; `onChain` follows an issue and a revocation; the route still answers (`onChain: null`) when the chain is down.
- `test_chain_integration.py` (1): runs against a real Hardhat node if one is running (skipped otherwise): issue, verify, `DiplomaAlreadyIssued`, `NotIssuer`, revoke.

---

## 4. Mobile (`mobile/`)

Flutter (Dart), Android target. Packages (`pubspec.yaml`): `provider`, `go_router`, `http`, `shared_preferences`, `sqflite`, `path_provider`, `mobile_scanner`, `qr_flutter`, `share_plus`, `crypto`, `google_fonts`, `flutter_animate`, `intl`, `path`, and `material_ui` (where Flutter 3.50 ships Material).

### 4.1 Architecture

We follow the Flutter team's App architecture guide (linked in the README): **Views → ViewModels → Repositories → Services**, with dependency injection through `provider`, and a feature-first folder layout.

```
lib/
  main.dart, app.dart
  core/       l10n/strings.dart, theme/app_theme.dart, utils/ (canonical_hash, format), widgets/ (common, diploma_card)
  data/       models/models.dart, repositories/repositories.dart,
              services/ (api_client, local_db, prefs_service, native_bridge)
  features/   auth/, onboarding/, student/, university/, company/, common/
```

- **Services** wrap one external thing: `ApiClient` (HTTP), `LocalDb` (sqflite), `PrefsService` (SharedPreferences), `NativeBridge` (MethodChannel).
- **Repositories** (`repositories.dart`) are the single source of truth per kind of data and combine services: `AuthRepository`, `StudentRepository`, `UniversityRepository`, `VerifyRepository`, `AiRepository`, `SystemRepository`.
- **ViewModels** are `ChangeNotifier`s holding screen state: `WalletViewModel` (student home), `UniversityViewModel`, `SearchViewModel`, plus the global `SessionController` and `LocaleController`. They call `notifyListeners()`; views rebuild through `context.watch<...>()`.
- **Views** are widgets. Some simple screens use a `FutureBuilder` directly instead of a ViewModel (`VerificationScreen`, `SharesScreen`, `AiSummaryCard`), a pragmatic shortcut.
- **Models** (`models.dart`): each class keeps the raw JSON map and exposes typed getters (`Diploma.gpa`, `VerificationResult.verdict`...), tolerant to missing or new fields.

### 4.2 `main.dart`: dependency injection

`main()` is `async`: `WidgetsFlutterBinding.ensureInitialized()` (needed before using plugins), `initializeDateFormatting()`, `await PrefsService.create()` (loads SharedPreferences once), then creates `ApiClient(prefs)`, `LocalDb()`, `NativeBridge()`, `AuthRepository(api, prefs, db)`, and runs the app inside a `MultiProvider`: `Provider.value` for the existing services, `Provider(create: ...)` for the repositories, `ChangeNotifierProvider` for `LocaleController` and `SessionController`. Any widget gets them with `context.read<T>()` (no rebuild) or `context.watch<T>()` (rebuild on change).

### 4.3 `app.dart`: routing and redirects

`CertiChainApp` creates one `GoRouter` in `initState`:

- `initialLocation`: the role's home if a session is stored, else `/login`.
- `refreshListenable: session`: when `SessionController` notifies (login/logout), the redirect is re-evaluated.
- `redirect` (runs before every navigation):
  1. **[L1 Lina]** if `!prefs.onboardingDone` and the location is not `/onboarding`, `/v/...` or `/verify...` → `/onboarding`. Verification deep links skip the onboarding.
  2. Public pages: `/onboarding`, `/login`, `/settings`, `/v/...`, `/verify...`, `/scan`. Not logged in and not public → `/login`.
  3. Logged in and on `/login` → home of the role.
- Routes: `/login`, `/onboarding`, `/settings`, `/scan`, `/v/:token`, `/verify/hash/:hash`, `/student` (+ `diploma`, `forge`, `shares`), `/company` (+ `search`), `/university` (+ `issue`, `diploma`). Objects are passed with `extra` (`context.push('/student/diploma', extra: d)`).
- **Deep links:** the manifest declares `certichain://app/...` and `flutter_deeplinking_enabled`, so `certichain://app/v/<token>` reaches go_router as `/v/<token>` and opens `VerificationScreen` directly, even on a cold start.

### 4.4 Features, screen by screen

**auth/**

- `login_screen.dart` (`LoginScreen`): e-mail/password fields, calls `SessionController.login`; loads `demoAccounts()` in `initState` and shows one tile per demo account (tap = auto login); "verify only" button opens `/scan` without logging in. The header uses `GuillochePainter` (a `CustomPainter`).
- `session_controller.dart` (`SessionController`): `user`, `loggedIn`, `login`, `logout`, `refreshFromPrefs`, `homeFor(user)`.
- `settings_screen.dart` (`SettingsScreen`): language (FR/EN `SegmentedButton` → `LocaleController.setLang`); server address (saved with `PrefsService.setServerUrl`) and a "test" button that calls `/api/system/status` and shows chain and LLM status; **native verification history** (`NativeBridge.openHistory`, then opens the token or hash the user picked); **[L2 Lina]** About row → `native.openAbout(prefs.serverUrl)`; logout. The native rows are shown only when `native.available` (Android, not web).

**onboarding/ [L1 Lina]**

- `onboarding_screen.dart` (`OnboardingScreen`): a `PageView.builder` of 3 slides (icon, title, body from `onb.*` strings), animated page dots (`AnimatedContainer`), "Skip" and "Next"/"Get started". `_finish()` awaits `PrefsService.setOnboardingDone()` then `context.go('/login')`. The `PageController` is disposed in `dispose()`.

**student/**

- `student_home_screen.dart`: `WalletViewModel.load()` calls `StudentRepository.wallet()`, which returns `(diplomas, fromCache)` (a Dart record). Shows an "offline" pill when the data comes from the sqflite cache, the diploma cards (`DiplomaCard`), a pull-to-refresh, and `_VisibilityTile` (switch "visible to recruiters" → `PATCH /api/student/profile`, then updates the stored user).
- `diploma_detail_screen.dart`: share button (hidden if revoked), JSON export (`_export`: gets the official document, writes `<publicId>.json` in the app documents directory with `path_provider`, opens the share sheet with `share_plus`), forgery lab button, `AiSummaryCard`, `DiplomaSections`.
- `share_sheet.dart` (`showShareSheet`): label + validity slider (1 to 90 days) → `StudentRepository.share`; then the QR (`QrImageView`) and "send": first the native `ACTION_SEND` through `NativeBridge.shareText`, falling back to `share_plus` if it returns false.
- `shares_screen.dart`: list of links with views, active/expired, and a button to disable an active link.
- `forge_lab_screen.dart` (`ForgeLabScreen`): loads the official document, lets the student edit the name, mention and GPA, recomputes the fingerprint **on the phone** at every keystroke (`fingerprint(_edited)` from `canonical_hash.dart`) and highlights the hex characters that differ from the anchored hash (`_HashPanel`, `hexDistance`). The GPA is re-formatted with 2 decimals like the backend. "Ask the blockchain" sends the edited document to `POST /api/verify/document` and shows the verdict, with the changed fields.

**university/**

- `university_home_screen.dart`: `UniversityViewModel.load()` gets `stats()` and `diplomas()` in parallel (`Future.wait`), then `insights()` separately, in its own `try/catch`, so the dashboard still works if insights fail. It shows three counters, `_ChainStrip` (network, chain id, latest block, contract address, or "simulated"), **the M1 verification statistics card** (`_InsightsCard`: total over 14 days, one bar per day split green/red for authentic vs problem, pills per method, from `GET /api/university/insights` **[M1 Maryem]**), recent verifications, and the searchable registry.
- `issue_diploma_screen.dart`: a `Form` with validators (required fields, e-mail contains `@`, date `YYYY-MM-DD`, grades 0 to 20), dynamic course rows, the GPA computed live as the average of the grades, then `UniversityRepository.issue`; the success dialog shows the public id, SHA-256 and transaction hash; `context.pop(true)` tells the dashboard to reload.
- `university_diploma_screen.dart`: diploma card, AI summary, details, and "revoke" (dialog with a reason of at least 3 characters → `UniversityRepository.revoke`). `PopScope` returns `_changed` to the previous screen so the list reloads.

**company/**

- `company_home_screen.dart`: scan card, manual field (link or hash, parsed by `VerifyRepository.parse`), link to smart search.
- `scan_screen.dart`: `MobileScannerController(detectionSpeed: noDuplicates, formats: [qrCode])`, torch button, `_handled` flag so one scan navigates once; controller disposed in `dispose()`.
- `verification_screen.dart`: described in 1.3. Works with a token, a hash, or a `preloaded` result (forgery lab).
- `search_screen.dart`: `SearchViewModel` (examples, recent searches from SharedPreferences, `search`), shows the understood criteria as pills, the number of results, the similarity method, and one `_CandidateCard` per result with the score ring, matched skills with evidence, and "contact" (`NativeBridge.sendEmail`, implicit intent).

**common/**

- `ai_summary_card.dart` (`AiSummaryCard`): loads the analysis by diploma id or share token; reloads when the language changes (`didChangeDependencies` watches `LocaleController`); refresh button; shows summary, category score bars with evidence, job titles, and which provider wrote it (LLM name or "rules").
- `diploma_sections.dart`: details, transcript with grade chips, `ChainProof` (network, block, hash, transaction).

### 4.5 Data layer

- **`api_client.dart` (`ApiClient`)**: `get`/`post`/`patch`/`delete` all go through `_send`: 45 s timeout, any exception (network or timeout) becomes `ApiException('Serveur injoignable (<url>). Vérifiez l'adresse dans les réglages. / Server unreachable.')`, the body is decoded as UTF-8 then JSON, status ≥ 400 becomes `ApiException(detail, status)`. The base URL comes from `PrefsService.serverUrl` at every call, so changing it in Settings takes effect immediately.
- **`local_db.dart` (`LocalDb`, sqflite)**: database `certichain_wallet.db`, `version: 1`, `onCreate` creates table `wallet(id, public_id, owner, json, cached_at)`, `onUpgrade` drops and recreates it. `cacheWallet` replaces the owner's rows in one `batch`; `cachedWallet` reads them back. `StudentRepository.wallet()` uses the cache only when the error has no HTTP status (network failure), not for 401/500. Disabled on web (`kIsWeb`). Cleared on logout.
- **`prefs_service.dart` (`PrefsService`, SharedPreferences)**: keys `server_url`, `onboarding_done` **[L1 Lina]**, `language`, `token`, `user` (JSON string), `recent_searches` (list of 5). On Android the plugin stores them in `/data/data/tn.ensi.certichain/shared_prefs/FlutterSharedPreferences.xml` (keys are prefixed `flutter.`).
  - **`SERVER_URL` build define:** `static const _buildServer = String.fromEnvironment('SERVER_URL');` is a compile-time constant. `flutter build apk --dart-define=SERVER_URL=http://192.168.137.1:8000` bakes the PC hotspot address into the APK. Default otherwise: `http://10.0.2.2:8000` (the emulator's alias for the host PC) or `http://localhost:8000` on web. A value saved in Settings overrides both.
- **`native_bridge.dart` (`NativeBridge`)**: `MethodChannel('tn.ensi.certichain/native')`. Methods: `shareText`, `sendEmail`, `openUrl`, `logVerification`, `openHistory` (returns a `Map` or `null`), `openAbout` **[L2 Lina]**. `available` is true only on Android; `_call` returns `false` on `PlatformException` or `MissingPluginException`, so the app never crashes when native code is missing.

### 4.6 `core/utils/canonical_hash.dart`: the same hash on the phone

```dart
String canonicalJson(Object? value) => jsonEncode(_sort(value));   // keys sorted recursively
String fingerprint(Map<String, dynamic> document) =>
    '0x${sha256.convert(utf8.encode(canonicalJson(document)))}';
```

`_sort` rebuilds every map with sorted keys and recurses into lists. Dart's `jsonEncode` writes no spaces and keeps non-ASCII characters as they are, which matches Python's `separators=(",", ":")` and `ensure_ascii=False`. Because numbers are already strings in the document, there is no float formatting difference. Result: the phone computes the same hash byte for byte, so the forgery lab shows live whether a document still matches the chain without trusting the server. `test/canonical_hash_test.dart` contains a document and a hash produced by the Python backend and checks that Dart gives the same value; it also tests key order, the avalanche effect, and `VerifyRepository.parse` (share link, deep link, raw hash with/without `0x`, garbage). 7 Flutter tests in total.

### 4.7 Localisation and theme

- `core/l10n/strings.dart`: `LocaleController` (a `ChangeNotifier` holding `fr` or `en`, saved in SharedPreferences) and a map `key → [French, English]`. The `BuildContext` extension gives `context.t(key)` (watches, so the widget rebuilds when the language changes), `context.tr(key)` (reads once, for callbacks), `context.lang`. Missing keys fall back to the key itself. The backend also answers in the requested `lang` (verdict texts, check labels, AI summary).
- `core/theme/app_theme.dart`: `AppColors` ("ink and parchment" with gold; `verdict(v)` maps each verdict to a colour) and `AppTheme.light()` (Material 3 `ColorScheme.fromSeed`, Inter for text, Fraunces for titles via `display()`, JetBrains Mono for hashes via `mono()`).
- `core/widgets/`: `DiplomaCard` (wallet-pass style card with the guilloche background), `GuillochePainter`, and small shared widgets (`SectionTitle`, `LoadingView`, `ErrorView`, `Pill`, `KeyValue` with copy, `Avatar`, `PaperCard`, `SimulatedBanner`).

### 4.8 Android native code (`mobile/android/app/src/main/`)

**`MainActivity.kt`** (extends `FlutterActivity`):

- Lifecycle: `onCreate` (creates `HistoryDbHelper`, logs whether the state was restored), `onStart`, `onResume`, `onPause`, `onStop`, `onRestart`, `onDestroy` (closes the DB), all logged with tag `CertiChain/Main`.
- `configureFlutterEngine` registers the `MethodChannel` handler; `handle(call, result)` dispatches on `call.method`:
  - `shareText` → `Intent(ACTION_SEND)`, `type = "text/plain"`, `EXTRA_SUBJECT`, `EXTRA_TEXT`, wrapped in `Intent.createChooser` (implicit).
  - `sendEmail` → `Intent(ACTION_SENDTO)` with `data = mailto:` and `EXTRA_EMAIL`, `EXTRA_SUBJECT`, `EXTRA_TEXT` (implicit; only mail apps match `mailto:`).
  - `openUrl` → `Intent(ACTION_VIEW, Uri.parse(url))` for `http...` URLs (implicit).
  - `logVerification` → `historyDb.insert(...)`, returns `id != -1`.
  - `openHistory` → explicit intent to `VerificationHistoryActivity` with the extra `title`, launched with `startActivityForResult(intent, REQUEST_HISTORY = 42)`. The Flutter `result` is kept in `pendingHistoryResult` and answered in `onActivityResult` with `{token, hash}` on `RESULT_OK`, or `null` on cancel.
  - `openAbout` **[L2 Lina]** → `startActivity(Intent(this, AboutActivity::class.java).putExtra(AboutActivity.EXTRA_SERVER, server))` (explicit intent with an extra).
  - anything else → `result.notImplemented()`.
  - `start(intent)` catches `ActivityNotFoundException` and returns `false`.

**`HistoryDbHelper.kt`** (`SQLiteOpenHelper`): database `certichain_history.db`, `DB_VERSION = 2`, table `verifications(_id AUTOINCREMENT, student, title, verdict, token, hash, checked_at)`. `onCreate` runs once when the file does not exist; `onUpgrade` from version 1 adds the `title` column (`ALTER TABLE`). CRUD: `insert` with `ContentValues`, `all()` (query ordered by date, read with a `Cursor` inside `use {}` so it is closed), `rename` (update: implemented but not used by the UI), `delete(id)` (long press) or delete all ("clear" button).

**`VerificationHistoryActivity.kt`** (plain `android.app.Activity`, XML views, no Flutter): reads the `title` extra; `ListView` + custom `ArrayAdapter` (`HistoryAdapter`, inflates `item_history.xml`, coloured verdict badge); counts how many times it was opened in its own SharedPreferences file `certichain_native` (`getSharedPreferences(..., MODE_PRIVATE)`); reloads from SQLite in `onResume`; saves the scroll position in `onSaveInstanceState` and restores it (rotation); tap on a row → `setResult(RESULT_OK, data)` with `token` and `hash` extras then `finish()`; long press → delete with an `AlertDialog`; "export" writes a text file in internal storage with `openFileOutput(..., MODE_PRIVATE)` and reads it back; "up" arrow → `RESULT_CANCELED`.

**`AboutActivity.kt`** **[L2 Lina]** (plain `Activity`, layout `res/layout/activity_about.xml`):

- `onCreate`: `setContentView`, reads the app version with `packageManager.getPackageInfo(packageName, 0).versionName` and the Android version `Build.VERSION.RELEASE`, shows the server address from `intent.getStringExtra(EXTRA_SERVER)` (or "—").
- Button "Write to the team": `Intent(ACTION_SENDTO, Uri.parse("mailto:"))` with a subject extra (implicit).
- Button "Activity lifecycle": `Intent(ACTION_VIEW, Uri.parse(getString(R.string.about_course_url)))`, the Android documentation page (implicit).
- `start()` shows a `Toast` (`about_no_app`) on `ActivityNotFoundException`.
- Every lifecycle callback logs with tag `CertiChain/About` (`onCreate`, `onStart`, `onResume`, `onPause`, `onStop`, `onDestroy`). Opening then leaving the screen shows the full sequence in Logcat.
- `onNavigateUp` → `finish()`.

**`AndroidManifest.xml`:**

- Permissions: `INTERNET` (API calls) and `CAMERA` (QR scanner), with `uses-feature camera required="false"` (the app still installs on devices without a camera). `CAMERA` is a dangerous permission: the runtime prompt is shown by the `mobile_scanner` plugin when the scanner opens; our code does not request it itself.
- `android:usesCleartextTraffic="true"`: allows plain `http://` to the PC (`192.168.137.1:8000`, `10.0.2.2:8000`). Android 9+ blocks cleartext by default.
- `MainActivity`: `exported="true"` (it has the launcher intent filter, so other apps/the system must start it), `launchMode="singleTop"`, the `MAIN/LAUNCHER` filter, and the deep-link filter `VIEW` + `DEFAULT` + `BROWSABLE` with `scheme="certichain" host="app"`, plus `flutter_deeplinking_enabled`.
- `VerificationHistoryActivity` and `AboutActivity`: `exported="false"` (only our app can start them), `parentActivityName=".MainActivity"`, theme `Theme.Material.Light.DarkActionBar`.
- `<queries>`: package visibility (Android 11+) for `SENDTO mailto`, `SEND text/plain`, `VIEW https`, `PROCESS_TEXT`; without it, resolving which apps handle an implicit intent can fail.

**Resources (`res/`):** `layout/activity_about.xml`, `activity_history.xml`, `item_history.xml`; `values/strings.xml` (French, default) and `values-en/strings.xml` (English; Android picks it automatically when the phone is in English; `about_course_url` is `translatable="false"` so it exists only once); `values/colors.xml`; `values/styles.xml` and `values-night/styles.xml` (launch/normal themes); `drawable/launch_background.xml`.

---

## 5. Course concepts: where they are in the code

| Concept | Where (file → function / element) |
|---|---|
| **Activity lifecycle** | `MainActivity.kt`: `onCreate`, `onStart`, `onResume`, `onPause`, `onStop`, `onRestart`, `onDestroy` (logged, DB closed in `onDestroy`). `VerificationHistoryActivity.kt`: the same callbacks except `onRestart`, reload in `onResume`, `onSaveInstanceState` / `onRestoreInstanceState`. `AboutActivity.kt` **[L2]**: all callbacks logged (`CertiChain/About`). Flutter side: `State.initState` / `dispose` (e.g. `ScanScreen.dispose` releases the camera controller, `OnboardingScreen.dispose` the `PageController`). |
| **Explicit intent** | `MainActivity.openHistory`: `Intent(this, VerificationHistoryActivity::class.java)` + `startActivityForResult`. `MainActivity.handle` case `"openAbout"` **[L2]**: `Intent(this, AboutActivity::class.java)`. |
| **Implicit intent** | `MainActivity.shareText` (`ACTION_SEND` + chooser), `sendEmail` (`ACTION_SENDTO mailto:`), `openUrl` (`ACTION_VIEW`). `AboutActivity` **[L2]**: `ACTION_SENDTO mailto:` and `ACTION_VIEW` to the docs. Incoming implicit intent: the deep-link `<intent-filter>` (`certichain://app`). |
| **Intent extras / results** | `putExtra(EXTRA_TITLE)` → `getStringExtra` in `VerificationHistoryActivity.onCreate`; result `setResult(RESULT_OK, Intent().putExtra(RESULT_TOKEN/RESULT_HASH))` → `MainActivity.onActivityResult`. `putExtra(AboutActivity.EXTRA_SERVER, ...)` → `intent.getStringExtra(EXTRA_SERVER)` **[L2]**. `EXTRA_SUBJECT`, `EXTRA_TEXT`, `EXTRA_EMAIL` in the share/e-mail intents. |
| **SharedPreferences** | Flutter: `PrefsService` (`server_url`, `onboarding_done` **[L1]**, `language`, `token`, `user`, `recent_searches`). Native: `VerificationHistoryActivity.onCreate` → `getSharedPreferences("certichain_native", MODE_PRIVATE)`, key `history_opened_count`, `edit().putInt(...).apply()`. |
| **SQLite with sqflite** | `LocalDb` (`openDatabase` with `version`, `onCreate`, `onUpgrade`, `batch`, `query`, `delete`), used by `StudentRepository.wallet()` for the offline wallet. |
| **SQLite with SQLiteOpenHelper** | `HistoryDbHelper` (`onCreate`, `onUpgrade` v1→v2, `ContentValues` insert, `Cursor` query, update implemented, delete), used by `MainActivity` (`logVerification`) and `VerificationHistoryActivity`. |
| **Internal storage (files)** | `VerificationHistoryActivity.exportToInternalFile` (`openFileOutput` / `openFileInput`, `MODE_PRIVATE`); `DiplomaDetailScreen._export` (`getApplicationDocumentsDirectory`). |
| **Permissions** | `AndroidManifest.xml`: `INTERNET`, `CAMERA` (+ `uses-feature required=false`); runtime camera prompt by `mobile_scanner` in `ScanScreen`; `usesCleartextTraffic`; `<queries>` for package visibility. |
| **MethodChannel** | Dart: `NativeBridge` (`MethodChannel('tn.ensi.certichain/native')`, `invokeMethod`, `invokeMapMethod`). Kotlin: `MainActivity.configureFlutterEngine` → `setMethodCallHandler` → `handle` (`result.success`, `result.notImplemented`). |
| **Resources and localisation** | `res/values` vs `res/values-en` (native); `core/l10n/strings.dart` + `LocaleController` (Flutter); layouts in `res/layout`. |
| **REST / JSON** | `ApiClient` (`http`, `jsonEncode`/`jsonDecode`, Bearer header, status codes) ↔ FastAPI routers; models parse JSON in `models.dart`. |
| **async / await, Futures** | `main()`; every repository method; `Future.wait` in `VerificationScreen._load` and `UniversityViewModel.load`; `FutureBuilder` in `VerificationScreen`, `SharesScreen`, `AiSummaryCard`, `SettingsScreen`; `.then().catchError()` in `ForgeLabScreen.initState`; `if (!mounted) return` after awaits. |
| **State management** | `provider`: `MultiProvider` in `main.dart`; `ChangeNotifier` ViewModels (`WalletViewModel`, `UniversityViewModel`, `SearchViewModel`, `SessionController`, `LocaleController`) with `notifyListeners()`; `context.watch` / `context.read`; local `setState` for forms (`IssueDiplomaScreen`, `ForgeLabScreen`); `refreshListenable` for go_router. |
| **Lists / adapters** | Native `ListView` + `ArrayAdapter` (`HistoryAdapter`); Flutter `ListView`, `ListView.separated`. |
| **Forms and validation** | `IssueDiplomaScreen` (`Form`, `GlobalKey<FormState>`, `validator`s). |
| **Camera / QR** | `ScanScreen` (`mobile_scanner`), `share_sheet.dart` (`qr_flutter`), backend `qr.py`. |

---

## 6. Questions the professor may ask

### Big picture

1. **Why a blockchain and not just the university's database?** A database can be edited by whoever controls the server (that is exactly the Omar scenario). The chain is append-only and replicated: once the hash is anchored by the university's wallet, nobody, including us, can change it or back-date it. A company can check it without trusting our server (the contract's `verify` can be called on any node).

2. **What exactly is stored on chain?** Per diploma: the 32-byte SHA-256 fingerprint as the key, the issuer's address, `issuedAt`, `revoked`, `revokedAt`, `revokeReason` (`struct Diploma`). Per university: name, active flag, `addedAt`, and the M2 counters. No name, no grade.

3. **Walk through what happens when a company scans a QR code.** See 1.3: `ScanScreen._onDetect` → `VerifyRepository.parse` → `/v/:token` → `VerificationScreen._load` → `VerifyRepository.byShare` → `ApiClient.get` → `verify.verify_share` → `resolve_share` → `verify_document_hash` (rebuild + hash, `ledger.verify` → contract `verify` view) → `VerificationLog` → JSON → `VerificationResult` → native history log → result screen and AI card.

4. **What if the person scanning has no app?** The QR holds an `http://.../v/<token>` URL; the phone's browser opens `system.public_page`, which runs the same verification and renders HTML, with a button to open the app through `certichain://app/v/<token>`.

### Blockchain

5. **Who can issue a diploma?** Only an address for which the admin called `addUniversity` and which is still active (`onlyActiveUniversity`). Any other address gets `NotAccreditedUniversity`.

6. **Why does a `view` function cost no gas? [M2]** It does not change state; called from outside, it is an `eth_call` executed locally by one node, nothing is mined, so there is no fee and no wallet is needed. Gas pays for state changes that every node must replay and store.

7. **Why add `issuedBy`/`revokedBy` instead of counting events? [M2]** One free call to `universityStats` returns the numbers; counting events means fetching and filtering all logs. The cost is one extra storage write per issue/revoke.

8. **Why custom errors?** Cheaper than revert strings (4-byte selector), and testable precisely with `revertedWithCustomError`. The backend's `_readable_error` recognises the 6 errors a university can hit (NotAccreditedUniversity, DiplomaAlreadyIssued, DiplomaNotFound, NotIssuer, AlreadyRevoked, EmptyHash); anything else is shown raw, cut to 300 characters.

9. **What happens if the same diploma is issued twice?** `_issue` reverts with `DiplomaAlreadyIssued`; the backend returns 502 "Blockchain: DiplomaAlreadyIssued". With `issueBatch`, one duplicate reverts the whole batch.

10. **Local Hardhat vs Polygon Amoy?** The demo runs on a local Hardhat node (20 funded, unlocked accounts, instant blocks, free). It is a real EVM and the same contract and code work on Amoy (`hardhat.config.js` network `amoy`, `UNIVERSITY_PRIVATE_KEY` in the backend, signing in `NodeLedger._send`). Limitation: local chain data disappears when the node stops; Amoy deployment was not run (README). On Amoy with one key, all universities share one wallet (`deploy.js` stops after the first university, `wallet_for` returns the same account).

11. **How is a university suspended, and what does the company see?** The admin calls `setUniversityActive(addr, false)`. Its new issues revert, and `verify` returns `issuerActive = false`, giving the verdict `issuer_suspended`. Limitation: there is no API endpoint or screen for the ministry; it must be done with Hardhat directly, and the simulated ledger always reports the issuer as active.

### Backend

12. **How is the fingerprint computed exactly?** `build_document` (fixed structure, numbers as fixed-decimal strings, includes a random 16-byte salt) → `canonical_json` (`sort_keys=True`, `separators=(",", ":")`, `ensure_ascii=False`) → UTF-8 → SHA-256 → `"0x" + hex`.

13. **Why the salt?** Without it, anyone who knows a person's public facts could rebuild the document, hash it and confirm it on the public chain (and test guesses such as the GPA). The 128-bit random salt makes the hash unguessable; only someone holding the document can compute it.

14. **Why are numbers strings in the document?** Python, Dart and JavaScript format floats differently (`16.4` vs `16.40`); one different byte breaks the hash. Fixed strings (`fmt_number`) are identical in all languages, which is what lets the phone recompute the hash.

15. **How is each verdict decided?** In `verify_document_hash`, in order: chain unreachable (or simulated fallback judging a real-chain diploma) → HTTP 503, no verdict; integrity failure → `tampered`; hash not on chain → `not_found`; revoked on chain → `revoked`; issuer inactive → `issuer_suspended`; else `authentic`. Integrity = the recomputed (or submitted) document hash equals the anchored hash.

16. **Why can the forgery lab list the changed field but not the Omar case?** The forgery lab submits a full document, and the backend still has the official one, so `_diff` compares them field by field. For Omar, only the edited DB row exists and the chain stores just a hash, which cannot be reversed; we know the document changed but not which field. (Keeping a signed copy of the original document, or a hash per field, would allow it.)

17. **How do you store passwords?** PBKDF2-HMAC-SHA256, 200,000 iterations, random salt per user, compared in constant time (`hmac.compare_digest`). Never in clear.

18. **How does authorization work?** The login returns a JWT (HS256, `sub`, `role`, `exp` = 72 h). Each protected route has `Depends(current_user)` or `Depends(require_role(...))`: signature and expiry are checked, the user is reloaded from the DB, wrong role → 403. Ownership is checked in the handlers (`_own` for students, `d.university_id != uni.id` for universities).

19. **Where is the JWT secret, and is that a problem?** In `backend/.env` (`JWT_SECRET`, git-ignored), with a hard-coded default in `config.py` if the variable is missing. Anyone who knows the secret can forge tokens for any role, so in production it must be a long random value from a secret store, never the default. Also no refresh token and no revocation list: a token stays valid 72 h.

20. **What if the blockchain node is down?** In `auto` mode `get_ledger` falls back to the `SimulatedLedger` (SQLite table with the same rules), flagged `simulated: true` in every answer and shown as a banner in the app; it retries the node every 15 s. A diploma remembers the network it was anchored on (`chain_network`): if it was a real network and the active ledger is the simulated fallback, verification answers 503 "blockchain unreachable" instead of a false `not_found`. Same if the node throws `ChainError`. `start-demo.ps1` always restarts chain + deploy + seed together so DB and chain match.

21. **How does the AI summary avoid hallucinations?** The prompt says to use only facts from the diploma JSON; the answer is forced to JSON and normalised (categories mapped to our taxonomy, levels validated, lists capped); the category scores shown as bars always come from the rule-based profile computed from real grades. If the LLM is unreachable or returns garbage, the rule-based analyser answers (`provider: "rules"`), so the feature always works. It is cached per language.

22. **How does natural-language search work?** `parse_query` extracts categories, universities, year and minimum mention with rules (and merges the LLM's interpretation if available); diplomas are filtered; similarity is embeddings (Ollama) or TF-IDF cosine; score = 75% skill coverage (grounded in grades) + 25% text similarity; each result shows the courses that prove each skill. Only students who opted in (`open_to_work`) and diplomas re-verified on chain and intact are searchable.

23. **[M1] What does `/api/university/insights` return and how?** One entry per day for the last `days` days (oldest first, empty days at 0) with counts per verdict, counts per method, the 5 most verified diplomas, total, from, to, and `onChain` (issued / revoked read from the contract). It reads `VerificationLog` rows for the university's diplomas since the start date (filter in SQL), groups them with `Counter`s. `days` is validated 1 to 90 by `Query(ge=1, le=90)` (0 → 422), and `uni_only` rejects other roles (403). `not_found` checks are not counted, since they have no diploma.

24. **Why is `insights.py` a separate router with the same prefix? [M1]** To keep Maryem's task in its own file without touching `university.py`; it reuses `uni_only` and `_uni` from there and is registered in `main.py`. FastAPI merges routes with the same prefix.

### Mobile

25. **Explain your architecture.** MVVM as in the Flutter architecture guide: Views (widgets) → ViewModels (`ChangeNotifier`) → Repositories (one per data domain) → Services (HTTP, sqflite, SharedPreferences, MethodChannel). Dependencies are created once in `main.dart` and injected with `MultiProvider`. Views only render state and forward events.

26. **How does the phone recompute the same hash as the server?** `canonical_hash.dart` sorts keys recursively, `jsonEncode` has no spaces and keeps accents, then SHA-256 from `package:crypto`. The unit test uses a document and hash produced by the Python backend and checks equality.

27. **How does the app behave offline?** The student's wallet is cached in sqflite (`LocalDb.cacheWallet`) after each successful load; on a network error (no HTTP status) `StudentRepository.wallet` returns the cache and the screen shows an "offline" pill. Verification itself needs the server (and the chain). The native history (`HistoryDbHelper`) is also local.

28. **[L1] Where is the onboarding flag stored, and how does the redirect work?** `PrefsService.setOnboardingDone()` writes `onboarding_done = true` with SharedPreferences, i.e. `shared_prefs/FlutterSharedPreferences.xml` in the app's private folder (key `flutter.onboarding_done`). The go_router `redirect` sends every location to `/onboarding` while the flag is false, except `/onboarding` itself and verification links (`/v/...`, `/verify...`), so a scanned deep link always opens directly. Uninstalling the app or clearing its data resets it.

29. **[L2] Explicit vs implicit intent in your About screen?** Explicit: `MainActivity` names the target class, `Intent(this, AboutActivity::class.java)`, and passes the server address with `putExtra(EXTRA_SERVER, ...)`; `AboutActivity` reads it with `getStringExtra`. Implicit: the buttons only describe an action and data (`ACTION_SENDTO` + `mailto:`, `ACTION_VIEW` + an https URL) and Android finds an app that can handle them (mail app, browser); if none exists we catch `ActivityNotFoundException` and show a `Toast`. `AboutActivity` is `exported="false"` because only our app should start it.

30. **[L2] What lifecycle do you see in Logcat when opening and closing About?** Filter `CertiChain` to see both activities. Opening: `Main onPause` → `About onCreate` → `About onStart` → `About onResume` → `Main onStop` (Main is stopped only once About fully covers it). Pressing back: `About onPause` → `Main onRestart` → `Main onStart` → `Main onResume` → `About onStop` → `About onDestroy` (back finishes the activity, so it is destroyed; Main was only stopped, so it restarts instead of being recreated).

31. **How do Flutter and Kotlin talk to each other?** A `MethodChannel` named `tn.ensi.certichain/native`: Dart calls `invokeMethod('openAbout', {'server': ...})`; Kotlin's `setMethodCallHandler` receives a `MethodCall` with the method name and arguments and answers with `result.success(...)` or `notImplemented()`. For `openHistory` the answer is deferred: the `Result` is kept until `onActivityResult`.

32. **Why `usesCleartextTraffic`, and is it safe?** The demo server is plain HTTP on the local network (`192.168.137.1:8000`); Android blocks cleartext by default since API 28. It is acceptable on a private hotspot for a demo; in production the API would be HTTPS and the flag removed (or limited with a network security config).

33. **How does the phone find the server?** `PrefsService.serverUrl`: value saved in Settings, otherwise the `SERVER_URL` compile-time define (`--dart-define`, used for the real phones: the PC's hotspot IP `192.168.137.1`), otherwise `10.0.2.2:8000` (emulator alias for the host PC).

34. **Known limitations you would fix next?** Hash-only verification cannot name the changed field; issuing writes the chain before the DB commit (a DB failure would leave an orphan hash on chain) and `public_id` comes from a count (not safe under concurrency); no ministry screen to suspend universities; demo accounts and password are public by design; CORS `*`, HTTP, no rate limiting; JWT without refresh; `startActivityForResult` is deprecated (kept because it is the course API; `registerForActivityResult` is the modern one); the LLM may be unavailable, in which case the rule-based fallback answers.
