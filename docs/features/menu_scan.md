# Feature: menu scan («صوّر المنيو»)

> Keep this page current — it is how a new developer or AI agent learns the feature.

## What it does
Point the phone at a café menu, take one photo, and get a card for every
name on it that Yaani Eh can explain, in the menu's order: no typing names
you can't spell. The photo is read on the phone (Apple Vision on iOS, ML Kit
on Android), so it works offline and the photo never leaves the device.
Behind `Flags.menuScanner`, on for everyone since 2026-12-05.

## User flows
1. Home: the camera button next to the search field (`scan_button`), or the
   camera after the field on the search screen (`search_scan`) → `/scan`.
   Both only with `Flags.menuScanner` on.
2. Intro: «صوّر المنيو وإحنا نشرحهولك», «افتح الكاميرا» (`scan_camera`) and
   «اختار صورة» (`scan_gallery`).
3. The system camera (or photo picker). Backing out returns to what was on
   screen.
4. «بنقرا المنيو…» with the photo's thumbnail, then «لقينا ٦ حاجات في
   المنيو» and the items as cards (play, heart, long-press preview), in the
   order the menu names them. Tap one → `/item/:slug`; back returns to the
   results. «صوّر تاني» / «اختار صورة» under them.
5. Nothing known → «مالقيناش حاجة نعرفها» + tips (closer, light, straight)
   + «صوّر تاني».
6. Camera refused (iOS) → «مش قادرين نفتح الكاميرا» + «افتح الإعدادات»
   (`app-settings:`) + «اختار صورة». Android asks for no camera permission
   (the system camera app takes the photo), so it has no Settings button.
7. Reading failed → `ErrorView` + retry (reads the same photo again).
8. Android closed the app while the camera was open → the photo is read
   when the scanner opens again (`retrieveLostData`).

## Architecture
- Layers / main files: `lib/features/menu_scan/` (layered)
  - `domain/usecases/scan_menu.dart` — `ScanMenu`: lines → items. Each line
    normalized like search (`SearchText.normalize`), read word by word; the
    longest run of ≤ 4 words that is a name wins and its words are used up
    (`Iced Spanish Latte` isn't also a Latte); names of 5+ letters may be one
    letter off (symmetric-delete index, a few map reads per lookup); names
    only (menu name, Arabic spelling, `item_terms` of kind `name`), never
    descriptions. Each item once, first appearance first. ≤ 200 lines of
    ≤ 60 characters.
  - `domain/repositories/` — `TextRecognizer` (photo → lines) and
    `MenuPhotos` (pick, recover lost, discard), `PhotoSource`.
  - `data/datasources/text_recognition_channel.dart` — the method channel
    `yaanieh/text_recognition`, `recognize {path}` → lines. Native:
    `ios/Runner/AppDelegate.swift` (`TextRecognitionPlugin`, Vision,
    `.accurate`, language correction off, lines top to bottom) and
    `android/app/src/main/kotlin/.../TextRecognitionChannel.kt` (ML Kit
    `play-services-mlkit-text-recognition` 19.0.2, block by block).
  - `data/repositories/` — `TextRecognizerImpl` (`guard`, 20 s, one retry
    after 2 s), `MenuPhotosImpl` (image_picker 1.2.4: ≤ 2048 px, quality 85,
    no metadata; deletes only its own temporary copies).
  - `presentation/` — `menu_scan_controller.dart` (`menuScanProvider`,
    auto-disposed: the photo is deleted when the page closes; states
    `ScanIdle`, `ScanReading`, `ScanDone`, `ScanDenied`, `ScanFailed`),
    `menu_scan_page.dart` → `menu_scan_view.dart`.
- Errors: `PermissionFailure` (new, `app_failure.dart`) for a refused camera
  or library; platform codes map in `AppFailure.from`: `*_access_denied` →
  permission, `unavailable` (the Android model still downloading) → timeout
  (retried), `unreadable` → validation, anything else → unknown (reported to
  Sentry, no photo or text attached).
- State: Riverpod (`Notifier`).
- Data sources: the device copy of the catalog (`catalog_sync`); the camera
  and photo library through the system UI. No network.
- Routes / deep links: `/scan` (`AppRoutes.scan`, name `menu_scan`).
- Store setup: iOS `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`
  in `Info.plist` (English) and `InfoPlist.strings` (`en.lproj`, `ar.lproj`);
  Android `com.google.mlkit.vision.DEPENDENCIES = ocr` in the manifest (the
  model comes with the install), no new permission.

## Analytics events
| Event | When | Properties |
|---|---|---|
| `menu_scan_started` | the camera or photo picker is opened | `source` (`camera`/`gallery`) |
| `menu_scan_finished` | a photo was read and matched | `matched_count`, `line_count`, `ms` |
| `menu_scan_failed` | no photo, or it couldn't be read | `reason` (`denied`/`photo`/`read`) |
| `menu_scan_item_opened` | a card from the results is opened | `position` (from 1, menu order) |

Never the photo, its text or the names it matched.

## Feature flags
- `Flags.menuScanner` (`menu_scanner` in PostHog): shows the camera buttons
  on Home and search. On for everyone (100%) since 2026-12-05, the owner's
  choice; turn it off in PostHog to hide the buttons without a release.
  `/scan` links work either way. Tests and demos turn it on with
  `FeatureFlags.forcedOn` or by overriding `menuScannerEnabledProvider`.

## Tests
- Unit: `test/features/menu_scan/domain/scan_menu_test.dart` (a real menu
  with prices and dots, longest name wins, two columns, accents, one typo,
  Arabic + Latin, duplicates, no matches, 1,000 lines, 10,000-character
  lines, injection-like and control text);
  `test/features/menu_scan/data/` (the channel: lines, empty, unreadable,
  model downloading → retry → timeout, unknown, no channel; the picker:
  sources and options, backing out, refused, only temporary copies deleted);
  `test/features/menu_scan/presentation/menu_scan_controller_test.dart`
  (every state, retry, a second tap while reading, photos deleted, lost
  photo, hostile text); `test/core/network/result_test.dart` (platform
  error mapping).
- Widget: `test/features/menu_scan/presentation/menu_scan_page_test.dart`
  (intro, results in order, gallery, reading, nothing, refused on Android
  and iOS, error + retry, backing out, offline, Arabic + dark, large text,
  `expectAccessible` on each state).
- Security: `test/security/deep_link_test.dart` (`/scan` with crafted
  parameters starts nothing; `/scan/...` is not-found; buttons hidden with
  the flag off, open the scanner with it on).
- Integration (demo): `integration_test/menu_scan_test.dart`, with
  `FakeMenuPhotos` and `FakeTextRecognizer` (a simulator has no camera).
- Screens: `test/screens/screens_test.dart` → `16_scan`, `16b_scan_found`.

## Decisions & edge cases
- Approved spec: [docs/designs/menu_scanner.md](../designs/menu_scanner.md)
  (Vision on iOS, one photo, Latin only in v1; what changed while
  building).
- The view follows the Design System (no artboard for this screen yet):
  the search page's band, `StateMessage` for intro / nothing / refused, and
  Home's `ItemGrid` for results (`hero: false`: only Home's grid flies
  photos into the drink page).
- Only the picker's own temporary copy is ever deleted (paths under the
  app's temporary or cache folder); a photo from the library stays in it.
- A photo with no text, or only names the app doesn't know, is "nothing
  known", not an error.
- What a menu calls a drink that the catalog lists only as a description
  isn't found: add the menu's name as an `item_terms` row of kind `name`
  (docs/content.md).

## Demo & post
**Hook (first 2 seconds):** «صوّر المنيو… وخلاص» / "Snap the menu. That's it."

**Scenario (what the integration test shows, with beat() pauses):**
1. Home, offline on purpose; tap the camera next to search.
2. The intro; «افتح الكاميرا».
3. «بنقرا المنيو…», then «لقينا ٦ حاجات في المنيو»: Espresso, Cortado,
   Flat White, Spanish Latte, Iced Spanish Latte, Cold Brew (the croissant on
   the board isn't a drink we explain).
4. Scroll the cards; open Flat White: what it is in plain words.
5. Back: the rest of the menu is still there.

**Caption (English):** Can't tell a cortado from a flat white on the board?
Photograph the menu: Yaani Eh lists every drink on it and explains each in
plain words. Read on your phone, offline; the photo never leaves it.

**Caption (Egyptian Arabic):** واقف قدام المنيو ومش عارف الكورتادو من
الفلات وايت؟ صوّر المنيو، و«يعني إيه؟» يطلّعلك كل مشروب فيه ويشرحهولك
ببساطة. كله على موبايلك ومن غير نت، والصورة مش بتخرج منه.

**Hashtags:** #flutter #buildinpublic #coffee #Egypt #OCR
