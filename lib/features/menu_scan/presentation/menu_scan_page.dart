import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yaani_eh/core/analytics/analytics.dart';
import 'package:yaani_eh/core/router/app_routes.dart';
import 'package:yaani_eh/features/catalog_sync/domain/entities/catalog.dart';
import 'package:yaani_eh/features/favorites/presentation/favorites_controller.dart';
import 'package:yaani_eh/features/favorites/presentation/item_preview.dart';
import 'package:yaani_eh/features/favorites/presentation/widgets/favorite_button.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_controller.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_view.dart';
import 'package:yaani_eh/features/pronunciation/presentation/pronounce.dart';

/// `/scan`: wires [menuScanProvider] to [MenuScanView].
class MenuScanPage extends ConsumerStatefulWidget {
  const new({super.key});

  /// The app's page in the system Settings (iOS), to allow the camera.
  static final Uri settingsUri = Uri.parse('app-settings:');

  @override
  ConsumerState<MenuScanPage> createState() => _MenuScanPageState();
}

class _MenuScanPageState extends ConsumerState<MenuScanPage> {
  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() {
        if (mounted) return ref.read(menuScanProvider.notifier).recoverLost();
      }),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  void _open(CatalogItem item) =>
      unawaited(context.push<void>(AppRoutes.item(item.slug)));

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(menuScanProvider.notifier);
    final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return MenuScanView(
      state: ref.watch(menuScanProvider),
      onTake: (source) => unawaited(controller.take(source)),
      onRetry: () => unawaited(controller.retry()),
      onBack: _back,
      onOpenItem: (item, position) {
        unawaited(
          Analytics.capture('menu_scan_item_opened', {'position': position}),
        );
        _open(item);
      },
      onOpenSettings: ios
          ? () => unawaited(launchUrl(MenuScanPage.settingsUri))
          : null,
      cardAction: (item) => ItemPlayButton(item: item),
      cardTrailingAction: (item) =>
          FavoriteButton(item: item, from: FavoriteSource.card),
      onPreviewItem: (item) => unawaited(
        showItemPreview(context, ref, item, onOpen: () => _open(item)),
      ),
    );
  }
}
