import 'package:yaani_eh/features/catalog_sync/domain/entities/catalog.dart';

/// What a menu photo named that the app can explain.
class MenuMatches {
  const new({required this.items, required this.lineCount});

  /// Each item once, in the order the menu lists it.
  final List<CatalogItem> items;

  /// How many lines of text were read (for analytics; never the text).
  final int lineCount;

  bool get isEmpty => items.isEmpty;
}
