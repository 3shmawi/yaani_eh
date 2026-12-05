import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/features/catalog_sync/domain/entities/catalog.dart';
import 'package:yaani_eh/features/menu_scan/domain/usecases/scan_menu.dart';

import '../../../helpers/fake_catalog_repository.dart';

void main() {
  final scan = ScanMenu(sampleCatalogItems());
  List<String> slugs(List<String> lines) =>
      scan(lines).items.map((i) => i.slug).toList();

  test('a real menu: names with prices, dots and sizes, in menu order', () {
    expect(
      slugs([
        'HOT COFFEE',
        'Espresso ........ 45 / 55',
        'Cortado   60',
        'Flat White 75',
        'Cappuccino  S 70  L 85',
        'ICED',
        'Iced Spanish Latte 95',
        'Cold Brew - 80 EGP',
      ]),
      [
        'espresso',
        'cortado',
        'flat_white',
        'cappuccino',
        'iced_spanish_latte',
        'cold_brew',
      ],
    );
  });

  test('the longest name wins: Iced Spanish Latte is not also a Latte', () {
    expect(slugs(['Iced Spanish Latte']), ['iced_spanish_latte']);
    expect(slugs(['Spanish Latte']), ['spanish_latte']);
    expect(slugs(['Latte']), ['latte']);
  });

  test('two names on one line (two columns) are both found', () {
    expect(slugs(['Latte 65      Mocha 70']), ['latte', 'mocha']);
  });

  test('case, accents and punctuation do not matter', () {
    expect(slugs(['CAPPUCCINO', 'flat-white', 'Café Mocha', 'Lattè']), [
      'cappuccino',
      'flat_white',
      'mocha',
      'latte',
    ]);
  });

  test('one letter off is still found, on names of 5+ letters', () {
    expect(slugs(['Capuccino']), ['cappuccino']);
    expect(slugs(['Affogatto']), ['affogato']);
    expect(slugs(['Cortadoo']), ['cortado']);
    // Too short to guess: "Moca" could be anything.
    expect(slugs(['Moca']), isEmpty);
    // Two letters off is another word.
    expect(slugs(['Cappucinno x']), isEmpty);
  });

  test('Arabic and Latin on one line: the names in either are found', () {
    expect(slugs(['لاتيه Latte 65']), ['latte']);
    expect(slugs(['كورتادو']), ['cortado']);
  });

  test('a drink named twice is listed once, where it first appears', () {
    expect(slugs(['Mocha', 'Latte', 'Mocha', 'MOCHA 60']), ['mocha', 'latte']);
  });

  test('nothing the app knows: no items, but the lines are counted', () {
    final result = scan(['Croissant 40', 'Club sandwich', '', '   ']);
    expect(result.items, isEmpty);
    expect(result.isEmpty, isTrue);
    expect(result.lineCount, 4);
  });

  test('descriptions are not names: "with milk and foam" finds nothing', () {
    expect(slugs(['Espresso with milk and foam']), ['espresso']);
    expect(slugs(['milk and foam, a little chocolate']), isEmpty);
  });

  test('a menu named through an item term (kind name) is found', () {
    const item = CatalogItem(
      id: 't1',
      categoryId: 'c',
      slug: 'turkish_coffee',
      menuName: 'Turkish Coffee',
      menuNameAr: 'قهوة تركي',
      explanationAr: '',
      explanationEn: '',
      terms: [
        ItemTerm(term: 'Ahwa', lang: TermLang.en, kind: TermKind.name),
        ItemTerm(term: 'dark', lang: TermLang.en, kind: TermKind.description),
      ],
    );
    final scan = ScanMenu([item]);
    expect(scan(['AHWA 25']).items.single.slug, 'turkish_coffee');
    expect(scan(['Dark roast']).items, isEmpty);
  });

  group('hostile or huge input', () {
    test('empty input', () {
      expect(scan([]).items, isEmpty);
      expect(scan([]).lineCount, 0);
    });

    test('at most 200 lines are read', () {
      final lines = [for (var i = 0; i < 1000; i++) 'Line $i', 'Mocha'];
      final result = scan(lines);
      expect(result.lineCount, ScanMenu.maxLines);
      expect(result.items, isEmpty);
    });

    test('a very long line is cut at 60 characters', () {
      expect(slugs(['${'x' * 59} Latte']), isEmpty);
      expect(slugs(['Latte ${'x' * 10000}']), ['latte']);
    });

    test('injection-like and control text is only text', () {
      expect(
        slugs([
          "'; DROP TABLE items; --",
          '<script>alert(1)</script> Latte',
          '\u202Eetta L\u202C',
          '\u0000\u0007 Mocha \u200F',
          r'${jndi:ldap://x} %s %n',
        ]),
        ['latte', 'mocha'],
      );
    });

    test('a thousand long lines finish quickly', () {
      const words = 'Hazelnut Caramel Vanilla Syrup Extra Shot Oat Milk Large';
      final lines = [for (var i = 0; i < 1000; i++) '$words $i'];
      final watch = Stopwatch()..start();
      scan(lines);
      expect(watch.elapsedMilliseconds, lessThan(500));
    });
  });
}
