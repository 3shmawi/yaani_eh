import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/core/widgets/item_card.dart';
import 'package:yaani_eh/core/widgets/offline_banner.dart';
import 'package:yaani_eh/features/catalog_sync/presentation/catalog_sync_controller.dart';
import 'package:yaani_eh/features/menu_scan/domain/entities/menu_matches.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_controller.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_page.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_view.dart';
import 'package:yaani_eh/l10n/l10n.dart';

import '../../../helpers/fake_catalog_repository.dart';
import '../../../helpers/fake_favorites.dart';
import '../../../helpers/fake_menu_scan.dart';
import '../../../helpers/fake_pronunciation.dart';
import '../../../helpers/pump_app.dart';

void main() {
  late FakeMenuPhotos photos;
  late FakeTextRecognizer recognizer;

  setUp(() {
    photos = FakeMenuPhotos();
    recognizer = FakeTextRecognizer();
  });

  Future<void> pumpScan(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    ThemeMode mode = ThemeMode.light,
    Stream<bool>? onlineChanges,
  }) async {
    await tester.pumpApp(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            FakeCatalogRepository(has: true),
          ),
          ...favoritesOverrides(FakeFavoritesRepository()),
          ...pronunciationOverrides(
            FakePronunciationRepository(),
            FakeClipPlayer(),
          ),
          ...menuScanOverrides(photos: photos, recognizer: recognizer),
        ],
        child: const MenuScanPage(),
      ),
      locale: locale,
      themeMode: mode,
      onlineChanges: onlineChanges,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('first: what it does, the camera and a photo instead', (
    tester,
  ) async {
    await pumpScan(tester);
    expect(find.text(l10nEn.scanTitle), findsOneWidget);
    expect(find.text(l10nEn.scanIntroTitle), findsOneWidget);
    expect(find.byKey(const Key('scan_camera')), findsOneWidget);
    expect(find.byKey(const Key('scan_gallery')), findsOneWidget);
    await tester.expectAccessible();
  });

  testWidgets('a photo of a menu → its drinks as cards, in menu order', (
    tester,
  ) async {
    await pumpScan(tester);
    await tapKey(tester, 'scan_camera');
    expect(photos.picked, [PhotoSource.camera]);
    expect(find.text(l10nEn.scanFound(6)), findsOneWidget);
    expect(find.byType(ItemCard), findsNWidgets(6));
    final names = tester
        .widgetList<ItemCard>(find.byType(ItemCard))
        .map((c) => c.item.slug)
        .toList();
    expect(names.first, 'espresso');
    expect(names.last, 'cold_brew');
    expect(find.bySemanticsLabel(l10nEn.scanPhoto), findsOneWidget);
    await tester.expectAccessible();
  });

  testWidgets('from the gallery too', (tester) async {
    await pumpScan(tester);
    await tapKey(tester, 'scan_gallery');
    expect(photos.picked, [PhotoSource.gallery]);
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
  });

  testWidgets('says it is reading while the photo is read', (tester) async {
    recognizer.gate = Completer<void>();
    await pumpScan(tester);
    await tester.tap(find.byKey(const Key('scan_camera')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('scan_reading')), findsOneWidget);
    expect(find.text(l10nEn.scanReading), findsOneWidget);
    recognizer.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
  });

  testWidgets('nothing known: tips, and scan again opens the camera', (
    tester,
  ) async {
    recognizer.lines = ['Croissant 40', 'Club sandwich'];
    await pumpScan(tester);
    await tapKey(tester, 'scan_camera');
    expect(find.byKey(const Key('scan_nothing')), findsOneWidget);
    expect(find.text(l10nEn.scanNothingBody), findsOneWidget);
    await tester.expectAccessible();
    recognizer.lines = sampleMenuLines;
    await tapKey(tester, 'scan_again');
    expect(photos.picked, [PhotoSource.camera, PhotoSource.camera]);
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
  });

  testWidgets('camera refused on Android: a photo instead, no Settings', (
    tester,
  ) async {
    photos.next = const Failed(PermissionFailure());
    await pumpScan(tester);
    await tapKey(tester, 'scan_camera');
    expect(find.byKey(const Key('scan_denied')), findsOneWidget);
    expect(find.byKey(const Key('scan_settings')), findsNothing);
    expect(find.byKey(const Key('scan_gallery')), findsOneWidget);
    await tester.expectAccessible();
  });

  testWidgets('camera refused on iOS: open Settings', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      photos.next = const Failed(PermissionFailure());
      await pumpScan(tester);
      await tapKey(tester, 'scan_camera');
      expect(find.byKey(const Key('scan_settings')), findsOneWidget);
      expect(find.text(l10nEn.scanOpenSettings), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('reading failed: the error, and retry reads it again', (
    tester,
  ) async {
    recognizer.failWith = const UnknownFailure();
    await pumpScan(tester);
    await tapKey(tester, 'scan_camera');
    expect(find.byKey(const Key('scan_error')), findsOneWidget);
    expect(find.text(l10nEn.scanFailedTitle), findsOneWidget);
    await tester.expectAccessible();
    recognizer.failWith = null;
    await tester.tap(find.text(l10nEn.retry));
    await tester.pumpAndSettle();
    expect(recognizer.read, hasLength(2));
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
  });

  testWidgets('backing out of the camera stays on the intro', (tester) async {
    photos.next = const Success(null);
    await pumpScan(tester);
    await tapKey(tester, 'scan_camera');
    expect(find.byKey(const Key('scan_intro')), findsOneWidget);
    expect(recognizer.read, isEmpty);
  });

  testWidgets('offline: the banner shows and scanning still works', (
    tester,
  ) async {
    final online = StreamController<bool>();
    addTearDown(online.close);
    await pumpScan(tester, onlineChanges: online.stream);
    online.add(false);
    await tester.pumpAndSettle();
    expect(find.text(l10nEn.offlineBanner), findsOneWidget);
    await tapKey(tester, 'scan_camera');
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
    expect(find.byType(OfflineBanner), findsOneWidget);
  });

  testWidgets('Arabic, dark: right to left, every state reads', (tester) async {
    final ar = lookupAppLocalizations(const Locale('ar'));
    await pumpScan(tester, locale: const Locale('ar'), mode: ThemeMode.dark);
    expect(find.text(ar.scanIntroTitle), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(MenuScanView))),
      TextDirection.rtl,
    );
    await tester.expectAccessible();
    await tapKey(tester, 'scan_camera');
    expect(find.text(ar.scanFound(6)), findsOneWidget);
    await tester.expectAccessible();
  });

  testWidgets('large text: no overflow on the intro or the results', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScan(tester);
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'scan_camera');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card reports its place on the menu, counting from 1', (
    tester,
  ) async {
    final items = sampleCatalogItems().take(3).toList();
    final opened = <int>[];
    await tester.pumpApp(
      MenuScanView(
        state: ScanDone(
          '/tmp/menu.jpg',
          MenuMatches(items: items, lineCount: 3),
        ),
        onTake: (_) {},
        onRetry: () {},
        onBack: () {},
        onOpenItem: (item, position) => opened.add(position),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ItemCard).at(2));
    await tester.tap(find.byType(ItemCard).first);
    expect(opened, [3, 1]);
  });
}
