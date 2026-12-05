import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/core/router/app_router.dart';
import 'package:yaani_eh/core/router/app_routes.dart';
import 'package:yaani_eh/core/router/not_found_page.dart';
import 'package:yaani_eh/core/theme/app_dimens.dart';
import 'package:yaani_eh/core/theme/app_theme.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';
import 'package:yaani_eh/features/browse/presentation/browse_page.dart';
import 'package:yaani_eh/features/browse/presentation/section_view.dart';
import 'package:yaani_eh/features/catalog_sync/presentation/catalog_sync_controller.dart';
import 'package:yaani_eh/features/favorites/presentation/favorites_view.dart';
import 'package:yaani_eh/features/item_details/presentation/item_view.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_page.dart';
import 'package:yaani_eh/features/recipes/presentation/step_by_step_view.dart';
import 'package:yaani_eh/features/settings/presentation/settings_controller.dart';
import 'package:yaani_eh/features/settings/presentation/settings_view.dart';
import 'package:yaani_eh/features/smart_search/presentation/search_page.dart';
import 'package:yaani_eh/features/welcome/presentation/welcome_view.dart';
import 'package:yaani_eh/l10n/l10n.dart';

import '../helpers/fake_catalog_repository.dart';
import '../helpers/fake_favorites.dart';
import '../helpers/fake_menu_scan.dart';
import '../helpers/fake_settings.dart';
import '../helpers/fake_welcome.dart';

/// Deep links are untrusted input: unknown or crafted paths must land on a
/// safe screen, never crash or open something unexpected.
void main() {
  late FakeFavoritesRepository favorites;

  Future<void> pumpRouter(
    WidgetTester tester, {
    FakeWelcomeRepository? welcome,
    bool scanner = false,
  }) async {
    favorites = FakeFavoritesRepository();
    tester.view
      ..physicalSize = const Size(1125, 2436)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            FakeCatalogRepository(has: true),
          ),
          ...favoritesOverrides(favorites),
          ...welcomeOverrides(welcome),
          ...menuScanOverrides(enabled: scanner),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
        child: AppUi.testWrap(
          ScreenUtilInit(
            designSize: AppDimens.designSize,
            builder: (context, _) => MaterialApp.router(
              routerConfig: appRouter,
              theme: AppTheme.light,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('unknown and crafted paths show the not-found page', (
    tester,
  ) async {
    await pumpRouter(tester);

    for (final path in [
      '/does-not-exist',
      '/settings/../../etc/passwd',
      '/%2e%2e/admin',
      for (final base in ['/item', '/drink']) ...[
        '$base/../../etc/passwd',
        '$base/%3Cscript%3Ealert(1)%3C%2Fscript%3E',
        "$base/latte');DROP TABLE items;--",
        '$base/FLAT_WHITE',
        '$base/${'a' * 200}',
        '$base/',
        '$base/../steps',
        '$base/FLAT_WHITE/steps',
        "$base/latte');DROP TABLE items;--/steps",
        '$base/flat_white/steps/../../etc/passwd',
        '$base/flat_white/steps/1',
        '$base//steps',
      ],
      '/drinks/latte',
      '/drinkx/latte',
      // Sections: only a slug, nothing under it.
      '/section',
      '/section/',
      '/section/../../etc/passwd',
      '/section/%3Cscript%3Ealert(1)%3C%2Fscript%3E',
      "/section/cafe');DROP TABLE categories;--",
      '/section/CAFE',
      '/section/${'a' * 200}',
      '/section/cafe/extra',
      '/section/cafe/../../admin',
      '/sections/cafe',
      '/settings/secret',
      '/favorites/secret',
      '/favorites/../../etc/passwd',
      '/favorites%2F..%2Fadmin',
      // «ذوقي» was removed: its old links land safely on «not found».
      '/taste',
      '/taste?section=cafe',
      '/taste/../admin',
      '/taste/cafe',
      '/welcome/../admin',
      '/welcome/1',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(NotFoundPage), findsOneWidget, reason: path);
    }
  });

  testWidgets('query parameters cannot redirect the app', (tester) async {
    await pumpRouter(tester);

    appRouter.go('/?redirect=https://evil.example.com');
    await tester.pumpAndSettle();

    expect(find.byType(BrowsePage), findsOneWidget);
  });

  testWidgets('a fresh install opens on the welcome; links still work', (
    tester,
  ) async {
    final welcome = FakeWelcomeRepository(seen: false);
    await pumpRouter(tester, welcome: welcome);

    appRouter.go('/');
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeView), findsOneWidget);

    // A link opens what it links to, not the welcome.
    appRouter.go(AppRoutes.item('cortado'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemView), findsOneWidget);
    appRouter.go(AppRoutes.section('cafe'));
    await tester.pumpAndSettle();
    expect(find.byType(SectionView), findsOneWidget);
    expect(find.byType(WelcomeView), findsNothing);

    // A crafted query on Home is ignored: still the welcome.
    appRouter.go('/?redirect=https://evil.example.com');
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeView), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome_skip')));
    await tester.pumpAndSettle();
    expect(find.byType(BrowsePage), findsOneWidget);
    expect(welcome.seen, isTrue);

    // Seen: Home opens directly; /welcome still opens the welcome itself.
    appRouter.go('/welcome?next=https://evil.example.com');
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeView), findsOneWidget);
    appRouter.go('/');
    await tester.pumpAndSettle();
    expect(find.byType(BrowsePage), findsOneWidget);
  });

  testWidgets(
    'an item link (and an old /drink link) opens the item; an unknown one is safe',
    (tester) async {
      await pumpRouter(tester);

      appRouter.go(AppRoutes.item('cortado'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemView), findsOneWidget);

      appRouter.go('/item/no_such_drink');
      await tester.pumpAndSettle();
      expect(find.byType(ItemMissingView), findsOneWidget);

      // Old links from earlier versions land on the same item.
      appRouter.go('/drink/cortado');
      await tester.pumpAndSettle();
      expect(find.byType(ItemView), findsOneWidget);
      expect(
        appRouter.routerDelegate.currentConfiguration.uri.path,
        '/item/cortado',
      );

      appRouter.go('/drink/no_such_drink');
      await tester.pumpAndSettle();
      expect(find.byType(ItemMissingView), findsOneWidget);

      appRouter.go('/');
      await tester.pumpAndSettle();
    },
  );

  testWidgets('a steps link opens step by step, or says there is none', (
    tester,
  ) async {
    await pumpRouter(tester);

    for (final path in [
      AppRoutes.itemSteps('flat_white'),
      '/item/flat_white/steps?step=999',
      '/item/flat_white/steps?redirect=https://evil.example.com',
      '/drink/flat_white/steps',
      '/drink/flat_white/steps?redirect=https://evil.example.com',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(StepByStepView), findsOneWidget, reason: path);
      expect(tester.takeException(), isNull);
    }

    // Closing goes back to the drink, not out of the app.
    await tester.tap(find.byKey(const Key('steps_close')));
    await tester.pumpAndSettle();
    expect(find.byType(ItemView), findsOneWidget);

    // A drink without a recipe, and one that doesn't exist.
    for (final slug in ['latte', 'no_such_drink']) {
      appRouter.go(AppRoutes.itemSteps(slug));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('steps_missing')), findsOneWidget);
    }
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('the favorites link opens the Favorites tab, nothing else', (
    tester,
  ) async {
    await pumpRouter(tester);
    for (final path in [
      AppRoutes.favorites,
      '/favorites?redirect=https://evil.example.com',
      '/favorites#<script>',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(FavoritesView), findsOneWidget, reason: path);
      expect(tester.takeException(), isNull);
    }
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('the tab bar switches tabs and counts saved drinks', (
    tester,
  ) async {
    await pumpRouter(tester);
    appRouter.go('/');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_tab_bar')), findsOneWidget);
    expect(find.byType(BrowsePage), findsOneWidget);

    // Home opens on the drinks, with the section tabs on top.
    expect(find.byType(SectionView), findsOneWidget);
    expect(find.byKey(const Key('section_tabs')), findsOneWidget);
    expect(find.byKey(const Key('app_tab_bar')), findsOneWidget);

    // Clear of the pinned chips.
    final heart = find.byKey(const Key('favorite_espresso'));
    await Scrollable.ensureVisible(tester.element(heart), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(favorites.saved, hasLength(1));
    expect(
      find.descendant(
        of: find.byKey(const Key('app_tab_bar')),
        matching: find.text('1'),
      ),
      // The tab draws its icon twice to cross-fade into the active one.
      findsWidgets,
    );

    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('app_tab_bar')),
            matching: find.text('Favorites'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesView), findsOneWidget);
    expect(find.text('Espresso'), findsWidgets);

    // A drink opened from Favorites covers the tab bar; back returns.
    await tester.tap(find.text('Espresso').first);
    await tester.pumpAndSettle();
    expect(find.byType(ItemView), findsOneWidget);
    expect(find.byKey(const Key('app_tab_bar')), findsNothing);
    await tester.tap(find.byKey(const Key('item_back')));
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesView), findsOneWidget);

    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('app_tab_bar')),
            matching: find.text('Home'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    // The Home tab comes back where it was: the drinks, tabs on top.
    expect(find.byType(BrowsePage), findsOneWidget);
    expect(find.byKey(const Key('section_tabs')), findsOneWidget);

    // Settings is the third tab.
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('app_tab_bar')),
            matching: find.text('Settings'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsOneWidget);
    expect(find.byKey(const Key('app_tab_bar')), findsOneWidget);
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('section links open the section, or say there is none', (
    tester,
  ) async {
    await pumpRouter(tester);

    for (final path in [
      AppRoutes.section('cafe'),
      '/section/cafe?redirect=https://evil.example.com',
      '/section/cafe#<script>',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(SectionView), findsOneWidget, reason: path);
      expect(find.text('Flat White'), findsWidgets, reason: path);
      expect(tester.takeException(), isNull);
    }

    // Opened from a link, back goes Home (nothing under it).
    await tester.tap(find.byKey(const Key('section_back')));
    await tester.pumpAndSettle();
    expect(find.byType(BrowsePage), findsOneWidget);

    // A section without items yet, and one that doesn't exist.
    appRouter.go(AppRoutes.section('desserts'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('browse_coming_soon')), findsOneWidget);
    for (final slug in ['no_such_section', 'coffee']) {
      appRouter.go(AppRoutes.section(slug));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('section_missing')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('section_back')));
    await tester.pumpAndSettle();
    expect(find.byType(BrowsePage), findsOneWidget);
  });

  testWidgets('the settings link opens the Settings tab, nothing else', (
    tester,
  ) async {
    await pumpRouter(tester);
    for (final path in [
      AppRoutes.settings,
      '/settings?redirect=https://evil.example.com',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsView), findsOneWidget, reason: path);
    }
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('search links: any query is shown safely, never executed', (
    tester,
  ) async {
    await pumpRouter(tester);
    for (final query in [
      'latte',
      '<script>alert(1)</script>',
      "'; DROP TABLE items; --",
      '%00%0A',
      'a' * 500,
    ]) {
      appRouter.go(AppRoutes.searchFor(query));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget, reason: query);
      expect(tester.takeException(), isNull);
    }
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('the scan link opens the scanner, and starts nothing', (
    tester,
  ) async {
    await pumpRouter(tester);
    for (final path in [
      AppRoutes.scan,
      // Anything a link adds is ignored: it can't pass a photo or a path.
      '${AppRoutes.scan}?path=/etc/passwd',
      '${AppRoutes.scan}?source=camera&lines=Latte',
      '${AppRoutes.scan}#camera',
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(MenuScanPage), findsOneWidget, reason: path);
      // The camera only opens on a tap.
      expect(find.byKey(const Key('scan_intro')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    for (final path in ['/scan/../../etc/passwd', '/scan/x', '/scan%2F..']) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(NotFoundPage), findsOneWidget, reason: path);
    }
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets("the scanner's buttons are hidden while its flag is off", (
    tester,
  ) async {
    await pumpRouter(tester);
    appRouter.go('/');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scan_button')), findsNothing);
    appRouter.go(AppRoutes.search);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search_scan')), findsNothing);
    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('with its flag on, Home and search open the scanner', (
    tester,
  ) async {
    await pumpRouter(tester, scanner: true);
    appRouter.go('/');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scan_button')));
    await tester.pumpAndSettle();
    expect(find.byType(MenuScanPage), findsOneWidget);
    // Back goes Home.
    await tester.tap(find.byKey(const Key('scan_back')));
    await tester.pumpAndSettle();
    expect(find.byType(MenuScanPage), findsNothing);

    appRouter.go(AppRoutes.search);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('search_scan')));
    await tester.pumpAndSettle();
    expect(find.byType(MenuScanPage), findsOneWidget);
    appRouter.go('/');
    await tester.pumpAndSettle();
  });
}
