import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yaani_eh/core/widgets/item_card.dart';
import 'package:yaani_eh/features/item_details/presentation/item_view.dart';

import 'helpers/demo.dart';
import 'helpers/demo_app.dart';

/// Demo: «صوّر المنيو، واعرف كل حاجة فيه» — "Photograph the menu, know
/// everything on it." The camera on Home, one photo of a café board, and
/// every drink on it as a card, in the menu's order. Open one, come back
/// to the rest. All on the phone: works offline.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('photograph a menu, open a drink from it, come back', (
    tester,
  ) async {
    final app = await DemoApp.start(pageSize: 100, scanner: true);
    await pumpUntil(tester, find.byKey(const Key('scan_button')));
    await tester.pumpAndSettle();
    await beat(tester, 1200);

    // Offline, on purpose: reading the menu happens on the phone.
    await app.setOnline(tester, online: false);
    await tester.pumpAndSettle();

    // 1. The camera next to search.
    await tester.tap(find.byKey(const Key('scan_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scan_intro')), findsOneWidget);
    await beat(tester, 1500);

    // 2. One photo of the menu; the phone reads it.
    await tester.tap(find.byKey(const Key('scan_camera')));
    // «بنقرا المنيو…» shows while it reads (long enough to see in a demo).
    await beat(tester);
    await pumpUntil(tester, find.byKey(const Key('scan_results')));
    await tester.pumpAndSettle();
    await beat(tester, 2200);

    // Every drink on the board, in its order; the croissant isn't one.
    expect(find.byType(ItemCard), findsNWidgets(6));
    expect(find.text('Croissant'), findsNothing);

    // 3. Scroll through what it found.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await beat(tester, 1500);

    // 4. Open one: what it is, in plain words.
    final flatWhite = find.widgetWithText(ItemCard, 'Flat White');
    await tester.ensureVisible(flatWhite);
    await tester.pumpAndSettle();
    await tester.tap(flatWhite);
    await tester.pumpAndSettle();
    expect(find.byType(ItemView), findsOneWidget);
    await beat(tester, 2200);

    // 5. Back: the rest of the menu is still there.
    await tester.tap(find.byKey(const Key('item_back')).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scan_results')), findsOneWidget);
    await beat(tester, 1500);
  });
}
