# CertiChain – Tâches d'équipe / Team tasks

*Français d'abord, English below.*

---

## 🇫🇷 Français

Amine a codé le cœur du projet. Ces quatre tâches sont des **ajouts indépendants** : chacune touche peu de fichiers, se teste seule et peut être présentée à l'oral par la personne qui l'a faite.

**État.** Les quatre tâches sont intégrées dans le code et passent tous les tests (voir le README, section *Team: who owns what*). Cette fiche sert à comprendre votre partie, la vérifier et la présenter à l'oral.

**Méthode de travail (pour les deux).**
1. Partir d'une copie à jour du projet (ou d'une branche git `maryem/m1`, `lina/l1`…).
2. Lire le fichier README à la racine et lancer le projet une fois (`start-demo.ps1`).
3. Ne modifier **que** les fichiers listés dans la tâche.
4. Rendre un zip du dossier (ou la branche) quand toutes les cases « Fini quand » sont cochées.

### Maryem — backend et blockchain

#### M1 · Statistiques de vérification pour l'université (API FastAPI)
**But :** le tableau de bord université veut savoir combien de fois ses diplômes sont vérifiés.

- Créer `backend/app/routers/insights.py` avec `GET /api/university/insights?days=14` (rôle université uniquement, réutiliser `uni_only` et `_uni` de `routers/university.py`).
- Réponse JSON :
  - `days` : une entrée par jour sur la période → `{date, total, authentic, tampered, revoked, not_found, issuer_suspended}` (les jours sans vérification valent 0) ;
  - `byMethod` : nombre par méthode (`qr`, `hash`, `document`) ;
  - `topDiplomas` : les 5 diplômes les plus vérifiés → `{publicId, student, count}` ;
  - `total`, `from`, `to`.
- Source des données : la table `VerificationLog` (`models.py`), filtrée sur les diplômes de l'université.
- Brancher le routeur dans `backend/app/main.py`.
- Écrire `backend/tests/test_insights.py`.

**Fini quand :**
- [ ] `days=7` renvoie exactement 7 jours, du plus ancien au plus récent.
- [ ] Après une vérification par empreinte (`GET /api/verify/hash/<hash>`), `total` augmente de 1 et `byMethod.hash` ≥ 1.
- [ ] `days=0` → erreur 422 ; un compte étudiant → 403.
- [ ] `pytest -q` passe entièrement (les 20 tests existants + les vôtres).
- [ ] La route apparaît dans la documentation automatique `http://localhost:8000/docs`.

#### M2 · Compteurs par université dans le smart contract (Solidity)
**But :** lire sur la blockchain, gratuitement, combien de diplômes chaque université a émis et révoqués.

- Dans `blockchain/contracts/CertiChain.sol` : ajouter `mapping(address => uint256) public issuedBy;` et `revokedBy`, les incrémenter dans `_issue` et `revokeDiploma`.
- Ajouter `universityStats(address)` (fonction `view`) qui renvoie `(name, active, issued, revoked)` et lève `UnknownUniversity` pour une adresse non accréditée.
- Écrire `blockchain/test/UniversityStats.test.js` (même style que `CertiChain.test.js`).

**Fini quand :**
- [ ] Une université neuve renvoie `("ENSI", true, 0, 0)`.
- [ ] `issueDiploma` + `issueBatch` de 2 diplômes → `issued = 3` pour cette université seulement.
- [ ] Une révocation n'augmente que le compteur de l'université émettrice.
- [ ] Adresse inconnue → `revertedWithCustomError(..., "UnknownUniversity")`.
- [ ] `npx hardhat test` passe (13 tests existants + les vôtres).
- [ ] Savoir expliquer à l'oral pourquoi une fonction `view` ne coûte pas de gas.

### Lina — application mobile et Android

#### L1 · Écran d'accueil au premier lancement (Flutter + SharedPreferences)
**But :** à la toute première ouverture, présenter l'application en 3 pages, puis ne plus jamais les montrer.

- Créer `mobile/lib/features/onboarding/onboarding_screen.dart` : `PageView` de 3 pages (diplômes infalsifiables · partage par QR code · compétences vérifiées par IA), points indicateurs, boutons « Passer », « Suivant », « Commencer ».
- Dans `mobile/lib/data/services/prefs_service.dart` : `bool get onboardingDone` et `Future<void> setOnboardingDone()` (clé `onboarding_done`).
- Dans `mobile/lib/app.dart` : route `/onboarding`, et redirection vers elle tant que `onboardingDone` est faux. Les liens de vérification (`/v/...`, `/verify/...`) doivent rester accessibles directement.
- Textes FR et EN dans `mobile/lib/core/l10n/strings.dart` (préfixe `onb.`).
- Reprendre les couleurs et polices de `core/theme/app_theme.dart`.

**Fini quand :**
- [ ] Premier lancement → les 3 pages ; « Commencer » ou « Passer » → écran de connexion.
- [ ] Relancer l'application → l'accueil ne revient pas.
- [ ] Ouvrir directement un lien `certichain://app/v/<jeton>` → la vérification s'affiche, sans passer par l'accueil.
- [ ] Changer la langue dans Réglages → l'accueil est traduit.
- [ ] `flutter analyze` : « No issues found » ; `flutter test` passe.
- [ ] Savoir montrer à l'oral où Android range ce drapeau (`shared_prefs/FlutterSharedPreferences.xml`).

#### L2 · Écran natif « À propos » (Kotlin, intents)
**But :** un deuxième écran 100 % Android natif, ouvert depuis les Réglages.

- Créer `AboutActivity.kt` (classe `android.app.Activity`) et `res/layout/activity_about.xml` : nom de l'app, version lue avec `packageManager.getPackageInfo`, version d'Android, noms de l'équipe, adresse du serveur reçue en **extra**.
- Deux boutons : « Écrire à l'équipe » (intent implicite `ACTION_SENDTO` + `mailto:`) et « Cycle de vie d'une Activity » (intent implicite `ACTION_VIEW` vers la documentation Android). Si aucune application ne répond : un `Toast`.
- Journaliser `onCreate … onDestroy` avec `Log.d`.
- Déclarer l'activité dans `AndroidManifest.xml` (`exported="false"`).
- Textes dans `res/values/strings.xml` **et** `res/values-en/strings.xml`.
- Côté Flutter : méthode `openAbout(server)` dans `native_bridge.dart`, cas `"openAbout"` dans `MainActivity.kt` (intent explicite + `putExtra`), et une ligne « À propos » dans `settings_screen.dart`.

**Fini quand :**
- [ ] Réglages → « À propos » ouvre l'écran natif avec la bonne adresse de serveur.
- [ ] Les deux boutons ouvrent l'application de mail et le navigateur.
- [ ] Téléphone en anglais → textes en anglais.
- [ ] Logcat (filtre `CertiChain/About`) montre le cycle de vie complet quand on entre et on sort.
- [ ] L'application compile dans Android Studio (`flutter run` sur l'émulateur).
- [ ] Savoir expliquer à l'oral la différence entre l'intent explicite (vers `AboutActivity`) et les intents implicites (mail, navigateur).

---

## 🇬🇧 English

Amine built the core of the project. These four tasks are **independent add-ons**: each touches few files, can be tested on its own, and can be presented at the oral exam by whoever built it.

**Status.** All four tasks are in the code and pass every test (see the README, *Team: who owns what*). Use this sheet to understand your part, check it and present it at the oral.

**How to work (both).**
1. Start from an up-to-date copy of the project (or a git branch `maryem/m1`, `lina/l1`…).
2. Read the root README and run the project once (`start-demo.ps1`).
3. Change **only** the files listed in the task.
4. Hand in a zip (or the branch) once every "Done when" box is ticked.

### Maryem — backend and blockchain

#### M1 · Verification statistics for the university (FastAPI)
**Goal:** the university dashboard wants to know how often its diplomas are verified.

- Create `backend/app/routers/insights.py` with `GET /api/university/insights?days=14` (university role only; reuse `uni_only` and `_uni` from `routers/university.py`).
- JSON response:
  - `days`: one entry per day → `{date, total, authentic, tampered, revoked, not_found, issuer_suspended}` (days without verifications are 0);
  - `byMethod`: count per method (`qr`, `hash`, `document`);
  - `topDiplomas`: the 5 most verified diplomas → `{publicId, student, count}`;
  - `total`, `from`, `to`.
- Data source: the `VerificationLog` table (`models.py`), filtered on the university's diplomas.
- Register the router in `backend/app/main.py`.
- Write `backend/tests/test_insights.py`.

**Done when:**
- [ ] `days=7` returns exactly 7 days, oldest first.
- [ ] After a fingerprint verification (`GET /api/verify/hash/<hash>`), `total` grows by 1 and `byMethod.hash` ≥ 1.
- [ ] `days=0` → 422; a student account → 403.
- [ ] `pytest -q` fully passes (20 existing tests + yours).
- [ ] The route shows up in the automatic docs at `http://localhost:8000/docs`.

#### M2 · Per-university counters in the smart contract (Solidity)
**Goal:** read on chain, for free, how many diplomas each university issued and revoked.

- In `blockchain/contracts/CertiChain.sol`: add `mapping(address => uint256) public issuedBy;` and `revokedBy`, incremented in `_issue` and `revokeDiploma`.
- Add a `view` function `universityStats(address)` returning `(name, active, issued, revoked)` and reverting with `UnknownUniversity` for a non-accredited address.
- Write `blockchain/test/UniversityStats.test.js` (same style as `CertiChain.test.js`).

**Done when:**
- [ ] A new university returns `("ENSI", true, 0, 0)`.
- [ ] `issueDiploma` + `issueBatch` of 2 → `issued = 3` for that university only.
- [ ] A revocation only increases the issuing university's counter.
- [ ] Unknown address → `revertedWithCustomError(..., "UnknownUniversity")`.
- [ ] `npx hardhat test` passes (13 existing tests + yours).
- [ ] Able to explain at the oral why a `view` function costs no gas.

### Lina — mobile app and Android

#### L1 · First-launch onboarding (Flutter + SharedPreferences)
**Goal:** on the very first launch, introduce the app in 3 pages, then never show them again.

- Create `mobile/lib/features/onboarding/onboarding_screen.dart`: a 3-page `PageView` (unforgeable diplomas · QR sharing · AI-verified skills), page dots, "Skip", "Next", "Get started" buttons.
- In `mobile/lib/data/services/prefs_service.dart`: `bool get onboardingDone` and `Future<void> setOnboardingDone()` (key `onboarding_done`).
- In `mobile/lib/app.dart`: an `/onboarding` route, and a redirect to it while `onboardingDone` is false. Verification links (`/v/...`, `/verify/...`) must still open directly.
- FR and EN texts in `mobile/lib/core/l10n/strings.dart` (prefix `onb.`).
- Reuse the colours and fonts from `core/theme/app_theme.dart`.

**Done when:**
- [ ] First launch → the 3 pages; "Get started" or "Skip" → login screen.
- [ ] Relaunching the app → onboarding does not come back.
- [ ] Opening a `certichain://app/v/<token>` link directly → the verification shows, no onboarding.
- [ ] Switching language in Settings → onboarding is translated.
- [ ] `flutter analyze`: "No issues found"; `flutter test` passes.
- [ ] Able to show at the oral where Android stores the flag (`shared_prefs/FlutterSharedPreferences.xml`).

#### L2 · Native "About" screen (Kotlin, intents)
**Goal:** a second, 100% native Android screen, opened from Settings.

- Create `AboutActivity.kt` (an `android.app.Activity`) and `res/layout/activity_about.xml`: app name, version read with `packageManager.getPackageInfo`, Android version, team names, and the server address received as an **extra**.
- Two buttons: "Write to the team" (implicit intent `ACTION_SENDTO` + `mailto:`) and "Activity lifecycle" (implicit intent `ACTION_VIEW` to the Android docs). If no app can handle it: a `Toast`.
- Log `onCreate … onDestroy` with `Log.d`.
- Declare the activity in `AndroidManifest.xml` (`exported="false"`).
- Texts in `res/values/strings.xml` **and** `res/values-en/strings.xml`.
- Flutter side: an `openAbout(server)` method in `native_bridge.dart`, an `"openAbout"` case in `MainActivity.kt` (explicit intent + `putExtra`), and an "About" row in `settings_screen.dart`.

**Done when:**
- [ ] Settings → "About" opens the native screen with the right server address.
- [ ] Both buttons open the mail app and the browser.
- [ ] Phone in English → English texts.
- [ ] Logcat (filter `CertiChain/About`) shows the full lifecycle when entering and leaving.
- [ ] The app builds in Android Studio (`flutter run` on the emulator).
- [ ] Able to explain at the oral the difference between the explicit intent (to `AboutActivity`) and the implicit ones (mail, browser).

---

### Status / État

| Task | Checked |
|---|---|
| M1 | `pytest -q`: 22 passed |
| M2 | `npx hardhat test`: 17 passing |
| L1 | `flutter analyze` clean, `flutter test` passes, shown on first launch of the Android release build |
| L2 | Android release build: Settings → About opens the native screen, lifecycle in Logcat |
