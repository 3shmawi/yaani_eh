# Security

Security is tested, not assumed. Three layers run on every pull request.

## 1. App tests (`flutter test`, folder `test/security/`)
| Test | Guards against |
|---|---|
| `secrets_test.dart` | private keys, service-account JSON keys, Supabase secret/service-role keys, AWS/Stripe/GitHub/Google keys or hard-coded keystore passwords in `lib/`, `android/`, `ios/`, `website/`, `supabase/`, `firebase/`, `env/`, `api/`; non-empty `env/example.json`; `.gitignore` missing env/signing entries |
| `platform_config_test.dart` | cleartext HTTP, debuggable releases, extra exported Android activities, disabled iOS App Transport Security |
| `workflow_secrets_test.dart` | secrets pasted into CI scripts, a key written to a file without `scripts/mask_secrets.sh`, `set -x`, actions not pinned to a commit |
| `deep_link_test.dart` | crafted/unknown deep links crashing the app or reaching unexpected screens; open redirects via query parameters |
| `media_paths_test.dart` | photo / thumbnail / pronunciation paths from the database reaching another Storage path (`..`, `/x`, `a//b`), another host, or adding a query or fragment |
| `agent_driver_test.dart` | the Flutter Driver extension (agents tapping the app, `test_driver/agent_app.dart`) reaching a store build: nothing under `lib/` may import `flutter_driver` |

## 2. CI `security` job
- **gitleaks** — scans the whole git history for committed secrets.
- **OSV-Scanner** — checks `pubspec.lock` against known vulnerabilities.
- **zizmor** — audits `.github/workflows/`: actions pinned to a commit,
  read-only tokens unless a job needs more, no credentials left after
  checkout, no untrusted text run as shell code, no risky triggers.
- **Backend access-rules tests** — Supabase: `supabase test db` runs
  `supabase/tests/*.sql` (pgTAP) against a local database built from the
  migrations (enable once: `supabase init`, commit `supabase/config.toml`).
  Firebase: `firebase/tests` runs the Firestore + Storage rules against the
  emulators (`cd firebase/tests && npm ci && npm test`). Both run when a PR
  touches the backend folder.

## 3. Rules for new code (also in CLAUDE.md)
- New route → add hostile paths to `deep_link_test.dart`.
- New table / collection → access rules + tests (Supabase: RLS +
  `supabase/tests/<table>_rls.test.sql`; Firebase: `firestore.rules` + a case in
  `firebase/tests/`).
- New input → tests for empty, huge, injection-like and malformed values.
- Auth → signed-out redirect tests + "user A can't touch user B's data" rules tests.
- Only publishable values in the app. Server secrets live on the backend
  (Supabase Edge Function secrets / Vault; Firebase: Cloud Functions
  secrets in Secret Manager).

## 4. CI and secrets
Treat every CI log and artifact as public: in a public repo they are.
GitHub hides a secret only where its **exact stored text** appears; a key
decoded from base64 or read out of a JSON secret is different text and
would be printed in full by any tool that echoes it in an error.

- Secrets reach scripts through `env:` only, never `${{ secrets.X }}` inside
  `run:`.
- A key written to a file (`.p8`, `.pem`, a service-account `.json`) is
  passed to `./scripts/mask_secrets.sh` right after it's written, before any
  tool reads it.
- Never `set -x`, `curl -v` or "print the config to debug" in CI.
- Env files are checked by `./scripts/check_env.sh`, which prints key
  **names** only (empty / wrong kind), never values.
- `POSTHOG_PERSONAL_API_KEY` (scope `project:read`) stays in
  `~/.app-secrets/shared.env` on your Mac; it is never uploaded to CI or put
  in `env/*.json`. Only the project key (`phc_…`, publishable) goes there.
- A secret's value must not be a common word: GitHub stars out that text
  everywhere in every log. That's why new Android keystores use the alias
  `<repo>-upload`, not `upload` (which turned "Keep the AAB for a manual
  upload" into "… manual ***").
- Pass passwords through environment variables the tool reads, not as
  command-line arguments.
- Media upload (`scripts/upload_media.sh` in `supabase.yml`): the Supabase
  CLI fetches the project's service key from `SUPABASE_ACCESS_TOKEN` in
  memory and never prints it; the script only prints file names. Never add
  `--debug` to it, and never fetch the key into a variable or file.
- Workflows start with `permissions: contents: read`; a job that must write
  asks for exactly that. (The Demo video's `compose` job has
  `contents: write` only to publish screenshots to the `demo-media` branch,
  through the API, for same-repo PRs; it never pushes code branches.) `actions/checkout` uses
  `persist-credentials: false`.
- Third-party actions are pinned to a full commit SHA with a `# vX.Y.Z`
  comment (Dependabot updates both). Tools installed in CI are pinned to a
  version: Codemagic CLI, fastlane, zizmor, gitleaks, OSV-Scanner (see
  `docs/release.md` → "Pinned tools").
- Caches: release and staging builds (signed, uploaded to the stores) don't
  restore a Gradle cache, so a cache written by a PR run can't change what
  ships. Only PR / check jobs use `gradle-cache: 'true'` in
  `.github/actions/setup-flutter`. The repo's composite actions follow the
  same rules as workflows (pinned SHAs, zizmor, `workflow_secrets_test`).
- No `pull_request_target`. Anything a PR can control (titles, branch or
  file names, step outputs) goes through `env:` and is quoted.

## Menu photos stay on the phone
Mapped 2026-12-05 for the menu scanner (`docs/features/menu_scan.md`).
- **The photo** (camera or library) is the picker's temporary copy in the
  app's temporary/cache folder; it is read on the phone (Apple Vision, ML
  Kit through Play services) and deleted when another photo replaces it or
  the page closes. `MenuPhotosImpl.isTemporaryCopy` refuses any other path,
  so the person's own photos are never deleted.
- **Its text** lives only in memory during the match: it never reaches
  state, logs, analytics (counts only) or Sentry (native errors carry only
  the exception's class name, never the text or the path).
- **Permissions**: iOS camera and photo library, asked on first use with
  `InfoPlist.strings` in English and Arabic; Android none (system camera,
  Photo Picker). `platform_config_test.dart` still allows one exported
  activity.
- Hostile text read off a photo (script tags, SQL, 10,000-character lines,
  bidi controls) is only matched, never run: `scan_menu_test.dart`,
  `menu_scan_controller_test.dart`. `/scan` takes no parameters:
  `deep_link_test.dart`.

## Monitoring: only real bugs
Checked 2026-11-24 against Sentry (project `yaani_eh`, last 30 days).

**What Sentry showed.** The top issue, `YAANI_EH-1` (`SIGSEGV`, 180 events,
"47 users"), and many of the `PostgrestException 504` issues came only from
Google's test devices: Android build `QKR1.191246.002`, an x86_64 emulator
with 2 cores and a 288×448 screen, reporting a real phone's name
(`OnePlus8Pro`). That is Firebase Test Lab, which runs Google Play's
pre-launch report on every release. Real phones sent outages only: a
Supabase 504 or "Failed host lookup" with no connection. Each 504 became its
own issue, because release builds are obfuscated and the title starts with a
minified class name (`DTa:`, `ETa:`, `mVa:`).

**What the app does.**
- **Google's test devices** (`lib/core/device/test_device.dart`): the
  system setting `firebase.test.lab` is `"true"` there (Firebase Test Lab
  docs, read 2026-11-24). `TestDevice.detect()` reads it at start through the
  `yaanieh/device` channel in `MainActivity`. There, Sentry is not started
  (so no native crash reports either) and analytics stays off.
- **Outages are not bugs** (`isOutage` in `core/network/app_failure.dart`):
  no network, a timeout, or a gateway or server that answered 502/503/504
  (Supabase database, functions and storage in `backendOutage`,
  `core/backend/backend_errors.dart`; file downloads in `isOutage` itself).
  `Monitoring.captureException`
  skips them, and Sentry's `beforeSend` drops them too, also the ones Sentry
  catches by itself. The app already shows offline or retries. A 500, a
  permission error or anything unexpected is still reported.
- A new error source (another SDK, a download library) whose "server down"
  errors aren't a `SocketException`/`TimeoutException`: add its 502/503/504
  to `backendOutage` (or `isOutage`) with a test.
- Tests: `test/core/network/outage_test.dart`,
  `test/core/device/test_device_test.dart`,
  `test/core/monitoring/before_send_test.dart`.

## If a key leaks (log, chat, commit)
1. **Revoke or rotate it first**, then clean up. Logs can be copied in the
   minutes they are public.
2. Delete the logs: Actions → the run → ⋯ → **Delete all logs**.
3. Replace it everywhere it's used (`~/.app-secrets/shared.env` is shared by
   all your apps) and re-run `tool/setup_secrets.sh` in each app.

| Leaked | Do this |
|---|---|
| Apple Distribution certificate / .p12 | Create a new certificate first, export a new `.p12`, update secrets in every app, then revoke the old one (apps already on the store keep working) |
| App Store Connect API key (.p8) | App Store Connect → Users and Access → Integrations → revoke, create a new key |
| Play service-account JSON | Google Cloud → IAM → Service accounts → Keys → delete the key, create a new one |
| Android upload keystore | Play Console → App integrity → request an upload key reset |
| Supabase secret key / DB password / access token | Supabase dashboard → rotate it |
| Firebase CI service-account key (`FIREBASE_SERVICE_ACCOUNT_JSON`) | Google Cloud → IAM → Service accounts → `github-deploy` → Keys → delete it, then delete `apps/<repo>/firebase-deploy.json` and re-run `tool/setup_secrets.sh` (makes a new key) |
| Sentry auth token, GitHub token | Revoke in Sentry / GitHub settings, create a new one |

## If a scan fails
- Secret found → **rotate the key first**, then remove it from history.
- Vulnerable package → `flutter pub upgrade <package>`; if no fix exists,
  document the risk in `docs/decisions/`.
