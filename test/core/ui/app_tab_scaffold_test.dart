import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/core/theme/app_icons.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('AppTabScaffold (flat, as on Android)', () {
    Future<List<int>> pumpTabs(WidgetTester tester) async {
      final taps = <int>[];
      await tester.pumpApp(
        AppTabScaffold(
          body: const SizedBox.expand(),
          selectedIndex: 0,
          onSelected: taps.add,
          tabs: const [
            AppTab(icon: AppIcons.home, activeIcon: AppIcons.home, label: 'A'),
            AppTab(
              icon: AppIcons.heart,
              activeIcon: AppIcons.heart,
              label: 'B',
            ),
          ],
        ),
      );
      return taps;
    }

    testWidgets('the press ink is a pill inside the bar, not a rectangle', (
      tester,
    ) async {
      await pumpTabs(tester);

      for (final i in [0, 1]) {
        final ink = tester.widget<InkWell>(find.byKey(Key('app_tab_$i')));
        expect(ink.customBorder, isA<StadiumBorder>());
      }
      // Inset from the bar's edge, so the pill never touches it.
      final bar = tester.getRect(find.byKey(const Key('app_tab_bar')));
      final tab = tester.getRect(find.byKey(const Key('app_tab_0')));
      expect(tab.top, greaterThan(bar.top));
      expect(tab.bottom, lessThan(bar.bottom));
      expect(tab.left, greaterThan(bar.left));
    });

    testWidgets('tapping a tab selects it', (tester) async {
      final taps = await pumpTabs(tester);

      await tester.tap(find.byKey(const Key('app_tab_1')));
      await tester.pumpAndSettle();

      expect(taps, [1]);
      await tester.expectAccessible();
    });
  });
}
