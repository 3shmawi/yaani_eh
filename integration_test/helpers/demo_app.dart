import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/app/app.dart';
import 'package:yaani_eh/bootstrap.dart';
import 'package:yaani_eh/core/di/dependencies.dart';
import 'package:yaani_eh/core/feature_flags/feature_flags.dart';
import 'package:yaani_eh/core/network/connectivity.dart';
import 'package:yaani_eh/core/privacy/consent.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';
import 'package:yaani_eh/features/catalog_sync/data/datasources/catalog_database.dart';
import 'package:yaani_eh/features/favorites/data/datasources/favorites_database.dart';

import '../../test/helpers/fake_catalog_remote.dart';
import '../../test/helpers/fake_menu_scan.dart';
import '../../test/helpers/fake_pronunciation.dart';
import '../../test/helpers/fake_welcome.dart';
import 'demo.dart';

/// Starts the real app as a fresh install, with the menu served by
/// [FakeCatalogRemote] (CI has no Supabase), nothing saved in favorites,
/// pronunciation clips by
/// [FakePronunciationRepository] + [FakeClipPlayer] (no speakers needed),
/// and connectivity under the test's control, so flows like "go offline"
/// are scripted.
class DemoApp {
  new _(this.remote, this._online, this.clips, this.player);

  final FakeCatalogRemote remote;
  final StreamController<bool> _online;
  final FakePronunciationRepository clips;
  final FakeClipPlayer player;

  /// [welcomed]: false opens on the first-open welcome, as a real fresh
  /// install does; the other demos start past it, on Home.
  /// [scanner]: the menu scanner's buttons on (its flag), with a camera
  /// and text reader that work on a simulator ([FakeMenuPhotos] returns a
  /// photo, [FakeTextRecognizer] reads [sampleMenuLines] off it).
  static Future<DemoApp> start({
    int pageSize = 4,
    bool welcomed = true,
    bool scanner = false,
  }) async {
    if (scanner) {
      FeatureFlags.forcedOn.add(Flags.menuScanner);
    } else {
      FeatureFlags.forcedOn.remove(Flags.menuScanner);
    }
    final remote = FakeCatalogRemote(items: sampleItems(withAudio: true))
      // Slow enough for the download to be seen in a recorded demo.
      ..pageDelay = const Duration(milliseconds: isDemo ? 700 : 30);
    final online = StreamController<bool>.broadcast();
    final clips = FakePronunciationRepository()
      ..delay = const Duration(milliseconds: isDemo ? 350 : 50);
    // About as long as a spoken drink name.
    final player = FakeClipPlayer()
      ..length = const Duration(milliseconds: isDemo ? 1600 : 400);
    ConnectivityStatus.override = online.stream;
    // The usage-data question (only asked when the env file has a PostHog
    // key) is answered «no», so every flow starts on its own screen.
    await Consent.load();
    await Consent.set(ConsentChoice.denied);
    await bootstrap(
      () => const App(),
      overrides: DependencyOverrides(
        catalogRemote: remote,
        catalogDatabase: CatalogDatabase(NativeDatabase.memory()),
        catalogPageSize: pageSize,
        pronunciationRepository: clips,
        clipPlayer: player,
        favoritesDatabase: FavoritesDatabase(NativeDatabase.memory()),
        welcomeRepository: FakeWelcomeRepository(seen: welcomed),
        // The item of the day changes daily. On this day it is Iced Spanish
        // Latte, which has clips; on an Iced Mocha day (no clip, and its
        // name twice on Home) the demos would fail.
        today: demoDay,
        // The system camera can't be driven from a test, and a simulator
        // has none: the photo and its text come from here.
        menuPhotos: FakeMenuPhotos()
          ..delay = isDemo ? const Duration(milliseconds: 800) : Duration.zero,
        textRecognizer: FakeTextRecognizer()
          ..delay = const Duration(milliseconds: isDemo ? 1200 : 50),
      ),
    );
    return DemoApp._(remote, online, clips, player);
  }

  /// Airplane mode on / off.
  Future<void> setOnline(WidgetTester tester, {required bool online}) async {
    remote.online = online;
    clips.online = online;
    _online.add(online);
    await tester.pump();
  }

  /// Closes the app and opens it again (the device keeps its data).
  Future<void> relaunch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(AppUi.wrap(const App()));
    await tester.pump();
  }
}

/// Waits in real time until [condition] holds, or fails with [what].
/// Doesn't force frames while waiting (the app still draws its own
/// animations), so a long wait can't trip Liquid Glass's frame budget the
/// way a pump loop can.
Future<void> waitFor(
  WidgetTester tester,
  bool Function() condition,
  String what, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  await tester.pump();
}

/// Pumps until [finder] shows up (async work like a sync), or fails.
Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      fail('Timed out waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Home opens on the drinks (the first section with items): wait for its
/// list and the item of the day.
Future<void> openDrinks(WidgetTester tester) async {
  await pumpUntil(tester, find.byKey(const Key('browse_list')));
  await pumpUntil(tester, find.byKey(const Key('item_of_the_day')));
  await tester.pumpAndSettle();
}
