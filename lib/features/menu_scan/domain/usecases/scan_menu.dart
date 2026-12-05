import 'package:yaani_eh/features/catalog_sync/domain/entities/catalog.dart';
import 'package:yaani_eh/features/menu_scan/domain/entities/menu_matches.dart';
import 'package:yaani_eh/features/smart_search/domain/entities/search_text.dart';

/// Finds the items a menu names, from the lines of text read off its photo.
///
/// Each line is normalized like search ([SearchText.normalize]: case,
/// accents and punctuation don't matter, so `Latte ...... 45` reads
/// `latte 45`), then read word by word: at each word the longest run of up
/// to [maxWords] words that is an item's name wins and its words are used
/// up, so `Iced Spanish Latte` is one drink, not a Latte too. A name may be
/// one letter off (a misread or a typo on the menu) when it has at least
/// [typoMinLength] letters. Only names count, never descriptions: a menu
/// line saying "with milk" isn't a drink. Each item is listed once, in the
/// order the menu first names it.
///
/// Built once per catalog; a call is cheap and bounded: at most [maxLines]
/// lines of [maxLineLength] characters each, so a photo of a whole wall of
/// text can't stall the phone.
class ScanMenu {
  new(List<CatalogItem> items) {
    final sorted = [...items]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    for (final item in sorted) {
      for (final name in namesOf(item)) {
        if (name.isEmpty || _exact.containsKey(name)) continue;
        _exact[name] = item;
        if (name.length < typoMinLength) continue;
        final entry = (name: name, item: item, order: _exact.length);
        for (final key in _withOneLetterLess(name)) {
          (_nearby[key] ??= []).add(entry);
        }
      }
    }
  }

  static const maxLines = 200;
  static const maxLineLength = 60;
  static const maxWords = 4;
  static const typoMinLength = 5;

  /// Normalized name → item (the first by menu order when two share one).
  final _exact = <String, CatalogItem>{};

  /// Every name and every way of dropping one of its letters → the names:
  /// two words one letter apart always share one of these keys (a
  /// symmetric-delete index), so a lookup is a few map reads, not a pass
  /// over every name.
  final _nearby = <String, List<_Name>>{};

  /// The names a menu may print for [item]: its menu name, its Arabic
  /// spelling and its other names (not descriptions or Franco spellings).
  static Iterable<String> namesOf(CatalogItem item) => {
    SearchText.normalize(item.menuName),
    SearchText.normalize(item.menuNameAr),
    for (final t in item.terms)
      if (t.kind == TermKind.name) SearchText.normalize(t.term),
  };

  MenuMatches call(List<String> lines) {
    final found = <CatalogItem>[];
    final seen = <String>{};
    final read = lines.length > maxLines ? lines.sublist(0, maxLines) : lines;
    for (final raw in read) {
      final line = raw.length > maxLineLength
          ? raw.substring(0, maxLineLength)
          : raw;
      final words = SearchText.normalize(line)
          .split(' ')
          .where((w) => w.isNotEmpty)
          .toList();
      var i = 0;
      while (i < words.length) {
        CatalogItem? hit;
        var size = 1;
        final longest = words.length - i < maxWords
            ? words.length - i
            : maxWords;
        for (var n = longest; n >= 1 && hit == null; n--) {
          hit = _lookup(words.sublist(i, i + n).join(' '));
          size = n;
        }
        if (hit != null && seen.add(hit.id)) found.add(hit);
        i += hit == null ? 1 : size;
      }
    }
    return MenuMatches(items: found, lineCount: read.length);
  }

  CatalogItem? _lookup(String phrase) {
    final exact = _exact[phrase];
    if (exact != null || phrase.length < typoMinLength) return exact;
    _Name? best;
    for (final key in _withOneLetterLess(phrase)) {
      for (final name in _nearby[key] ?? const <_Name>[]) {
        if ((best == null || name.order < best.order) &&
            SearchText.distance(phrase, name.name, max: 1) <= 1) {
          best = name;
        }
      }
    }
    return best?.item;
  }

  /// [word] itself and [word] with each one of its letters left out.
  static Iterable<String> _withOneLetterLess(String word) sync* {
    yield word;
    for (var i = 0; i < word.length; i++) {
      yield word.substring(0, i) + word.substring(i + 1);
    }
  }
}

typedef _Name = ({String name, CatalogItem item, int order});
