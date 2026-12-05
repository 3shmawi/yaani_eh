# Design: menu scanner («صوّر المنيو»)

Status: **approved** · drafted 2026-11-22 · approved by the owner 2026-12-05
("go with the recommendations": the three open questions below) ·
built as `features/menu_scan` ([feature doc](../features/menu_scan.md))

## Goal
Point the phone at a café menu, take one photo, and get a card for every
name on it that Yaani Eh can explain. It's the app's promise ("explains
cafe menus") in one step: no typing names you can't spell.

## What the user sees
1. Home header and search page: a camera button «صوّر المنيو» (key
   `scan_button`). Route `/scan` (name `menu_scan`, deep link
   `yaanieh://scan`).
2. The system camera opens (or "pick a photo" for one already taken).
3. «بنقرا المنيو…» (loading), then «لقينا ٧ حاجات في المنيو»: the photo
   thumbnail on top, then the matched items as `ItemCard`s in menu order.
   Tap one → `/item/:slug`; back returns to the results.
4. Nothing matched → empty state «مالقيناش حاجة نعرفها» + tips (closer, more
   light, straight) + «صوّر تاني». The camera was refused → a message
   with «افتح الإعدادات». Recognition failed → `ErrorView` + retry.
5. Works offline: recognition and matching both run on the phone.

## How it works
- **Photo:** `image_picker` 1.2.4 (camera or gallery). No live camera
  preview in v1: one photo is simpler, cheaper and enough for a menu.
- **Text recognition, on the phone:**
  - Android: ML Kit Text Recognition v2, Latin model through Google Play
    services (≈ 260 KB in the app, model downloaded by Play services).
  - iOS: Apple's Vision framework (`VNRecognizeTextRequest`, built into
    iOS, adds nothing) through a small method channel in
    `core/text_recognition/`. ML Kit's iOS pod adds ≈ 38 MB, so it's not used.
  - Latin script only. Menus print the names we explain in Latin letters;
    Arabic lines are ignored in v1.
- **Matching:** each recognized line (and every 1–3-word window in it) is
  looked up with the existing `SearchItems` index (one typo allowed, names
  only, no description matches). An item counts once, in the order it first
  appears. Lines are capped (200 lines, 60 chars each) so a huge photo
  can't stall the phone.
- **Layers:** `features/menu_scan/` (layered). Domain: `TextRecognizer`
  interface + `ScanMenu` use case (lines → items) — pure Dart and unit
  tested with fixed lines. Data: `MlKitTextRecognizer` / `VisionTextRecognizer`.
  Presentation: `scan_page.dart` → `scan_view.dart`.

## Privacy and stores
- The photo never leaves the phone, isn't saved by the app, and is dropped
  when the results page closes. Recognized text isn't logged or sent.
- iOS `NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` in
  Arabic and English. Android: no new permission (the system camera takes
  the photo).
- Privacy policy (`website/`): one line on the camera, on-device only.
  Play "Data safety": unchanged (nothing collected).

## Flag, analytics, errors
- `FeatureFlags.isEnabled(Flags.menuScanner)`, off until it's checked on
  real menus.
- Events: `menu_scan_started {source: camera|gallery}`,
  `menu_scan_finished {matched_count, line_count, ms}`,
  `menu_scan_item_opened {position}`. No text, no item names from the photo.
- Recognition errors → `Monitoring.captureException` (no image attached).

## Tests
- Unit: `ScanMenu` with real menu lines (typos, prices, "Latte ...... 45",
  Arabic + Latin on one line, duplicates, 0 matches, 1,000 lines, hostile
  strings).
- Widget: every state (loading, results, empty, permission denied, error,
  offline) with `expectAccessible()`; RTL and dark.
- Integration: demo flow with a fake recognizer returning a sample menu.
- Security: deep link `yaanieh://scan` case.

## Decisions (2026-12-05)
1. **iOS reads with Apple Vision** (`VNRecognizeTextRequest`, nothing added
   to the app); Android with ML Kit v2 Latin from Google Play services.
2. **One photo first**; no live camera with boxes in v1.
3. **Latin lines only** in v1; Arabic recognition later.

## Changed while building (the code is the reference)
- **One channel, no plugin.** Both readers sit behind one method channel,
  `yaanieh/text_recognition` (`recognize {path}` → lines): Swift in
  `ios/Runner/AppDelegate.swift`, Kotlin in `TextRecognitionChannel.kt`.
  No `google_mlkit_text_recognition` package: it would pull ML Kit's iOS pod
  (the +38 MB that decision 1 avoids). Dart: `TextRecognitionChannel` →
  `TextRecognizerImpl` (data); `TextRecognizer` + `MenuPhotos` interfaces,
  `ScanMenu` (domain).
- **Matching has its own name index**, not `SearchItems` per window: that
  scanned the whole catalog for every window (≈ 1.3 s for a 200-line photo
  against 1,500 items). `ScanMenu` keeps an exact map of names plus a
  symmetric-delete index for one-letter-off names (≈ 25 ms for the same
  photo). It reuses `SearchText.normalize` and `distance`. Windows are up to
  **4** words (longest first, words used up), and one letter off is allowed
  for names of **5+** letters (OCR noise makes 4-letter guesses risky).
- **`/scan` opens on an intro**, not straight into the camera: a link never
  starts the camera, backing out of the camera has somewhere to land, and
  the gallery is one tap away.
- Vision runs with **language correction off**: menu names are Italian,
  French, Spanish…, which an English dictionary would "correct".
- Android: the manifest asks Play services to fetch the model at install
  (`com.google.mlkit.vision.DEPENDENCIES = ocr`); a scan before it arrives
  is retried once, then shows "took too long" with retry.
- The photo picked is the picker's temporary copy; the app deletes it when a
  new photo replaces it and when the page closes (only paths in the app's
  temporary/cache folder are ever deleted).
- One more event, `menu_scan_failed {reason: denied|photo|read}`, and a new
  failure kind, `PermissionFailure` (camera or photos refused).
