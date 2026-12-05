import 'dart:io';

import 'package:flutter/material.dart';
import 'package:yaani_eh/core/theme/app_colors.dart';
import 'package:yaani_eh/core/theme/app_dimens.dart';
import 'package:yaani_eh/core/theme/app_icons.dart';
import 'package:yaani_eh/core/theme/app_text_styles.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';
import 'package:yaani_eh/core/widgets/header_band.dart';
import 'package:yaani_eh/core/widgets/item_grid.dart';
import 'package:yaani_eh/core/widgets/offline_banner.dart';
import 'package:yaani_eh/core/widgets/state_views.dart';
import 'package:yaani_eh/features/catalog_sync/domain/entities/catalog.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_controller.dart';
import 'package:yaani_eh/l10n/l10n.dart';

/// The menu scanner (`/scan`): the band with back and the title, then by
/// state: what it does with the camera and photo buttons; the photo while
/// it's read; the photo, how many items it named and their cards in menu
/// order; nothing known (tips, scan again); the camera refused (Settings,
/// or a photo instead); or the error with retry. Works offline.
class MenuScanView extends StatelessWidget {
  const new({
    required this.state,
    required this.onTake,
    required this.onRetry,
    required this.onBack,
    required this.onOpenItem,
    this.onOpenSettings,
    this.onPreviewItem,
    this.cardAction,
    this.cardTrailingAction,
    super.key,
  });

  final MenuScanState state;
  final ValueChanged<PhotoSource> onTake;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  /// An item's card was tapped; its position counts from 1, in menu order.
  final void Function(CatalogItem item, int position) onOpenItem;

  /// The system's settings for this app (iOS); null hides the button.
  final VoidCallback? onOpenSettings;
  final ValueChanged<CatalogItem>? onPreviewItem;
  final Widget Function(CatalogItem item)? cardAction;
  final Widget Function(CatalogItem item)? cardTrailingAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottom = AppDimens.space8 + MediaQuery.paddingOf(context).bottom;

    Widget fill(Widget child) => SliverAppReadableWidth(
      sliver: SliverFillRemaining(hasScrollBody: false, child: child),
    );
    Widget photo(String path) => SliverAppReadableWidth(
      sliver: SliverPadding(
        padding: EdgeInsetsDirectional.fromSTEB(
          AppDimens.space4,
          AppDimens.space4,
          AppDimens.space4,
          0,
        ),
        sliver: SliverToBoxAdapter(child: _PhotoThumb(path: path)),
      ),
    );
    final camera = AppButton(
      key: const Key('scan_camera'),
      label: l10n.scanCamera,
      icon: AppIcons.camera,
      onPressed: () => onTake(PhotoSource.camera),
    );
    final again = AppButton(
      key: const Key('scan_again'),
      label: l10n.scanAgain,
      icon: AppIcons.camera,
      onPressed: () => onTake(PhotoSource.camera),
    );
    final gallery = AppButton(
      key: const Key('scan_gallery'),
      label: l10n.scanGallery,
      icon: AppIcons.photo,
      kind: AppButtonKind.text,
      onPressed: () => onTake(PhotoSource.gallery),
    );
    Widget actions(List<Widget> buttons) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0) SizedBox(height: AppDimens.space2),
          button,
        ],
      ],
    );

    final List<Widget> body;
    switch (state) {
      case ScanIdle():
        body = [
          fill(
            StateMessage(
              key: const Key('scan_intro'),
              icon: AppIcons.camera,
              title: l10n.scanIntroTitle,
              message: l10n.scanIntroBody,
              action: actions([camera, gallery]),
            ),
          ),
        ];
      case ScanReading(:final photoPath):
        body = [photo(photoPath), fill(const _Reading())];
      case ScanDone(:final photoPath, :final matches) when matches.isEmpty:
        body = [
          photo(photoPath),
          fill(
            StateMessage(
              key: const Key('scan_nothing'),
              icon: AppIcons.coffee,
              title: l10n.scanNothingTitle,
              message: l10n.scanNothingBody,
              action: actions([again, gallery]),
            ),
          ),
        ];
      case ScanDone(:final photoPath, :final matches):
        final p = context.palette;
        body = [
          photo(photoPath),
          SliverAppReadableWidth(
            sliver: SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(
                AppDimens.space4,
                AppDimens.space4,
                AppDimens.space4,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        l10n.scanFound(matches.items.length),
                        key: const Key('scan_found'),
                        style: context
                            .text(TextRole.headline)
                            .copyWith(color: p.ink),
                      ),
                    ),
                    Text(
                      l10n.scanFoundHint,
                      style: context
                          .text(TextRole.body)
                          .copyWith(color: p.inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsetsDirectional.fromSTEB(
              AppDimens.space4,
              AppDimens.space3,
              AppDimens.space4,
              AppDimens.space6,
            ),
            sliver: SliverToBoxAdapter(
              child: ItemGrid(
                key: const Key('scan_results'),
                items: matches.items,
                // The drink page's photo flies from Home's grid only.
                hero: false,
                onOpenItem: (item) =>
                    onOpenItem(item, matches.items.indexOf(item) + 1),
                onPreviewItem: onPreviewItem,
                cardAction: cardAction,
                cardTrailingAction: cardTrailingAction,
              ),
            ),
          ),
          SliverAppReadableWidth(
            sliver: SliverPadding(
              padding: EdgeInsetsDirectional.only(bottom: bottom),
              sliver: SliverToBoxAdapter(
                child: Center(child: actions([again, gallery])),
              ),
            ),
          ),
        ];
      case ScanDenied():
        body = [
          fill(
            StateMessage(
              key: const Key('scan_denied'),
              icon: AppIcons.camera,
              iconColor: context.palette.danger,
              title: l10n.scanDeniedTitle,
              message: l10n.scanDeniedBody,
              action: actions([
                if (onOpenSettings != null)
                  AppButton(
                    key: const Key('scan_settings'),
                    label: l10n.scanOpenSettings,
                    icon: AppIcons.settings,
                    onPressed: onOpenSettings,
                  ),
                gallery,
              ]),
            ),
          ),
        ];
      case ScanFailed(:final failure, :final photoPath):
        body = [
          if (photoPath != null) photo(photoPath),
          fill(
            ErrorView(
              key: const Key('scan_error'),
              failure: failure,
              title: photoPath == null ? null : l10n.scanFailedTitle,
              onRetry: onRetry,
            ),
          ),
        ];
    }

    return Material(
      color: context.palette.surface,
      child: HeaderOverscroll(
        child: CustomScrollView(
          key: const Key('scan_scroll'),
          slivers: [
            SliverToBoxAdapter(
              child: HeaderBand(
                key: const Key('scan_header'),
                compact: true,
                leading: AppIconButton(
                  key: const Key('scan_back'),
                  icon: AppIcons.back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  tone: GlassTone.dark,
                  onPressed: onBack,
                ),
                title: l10n.scanTitle,
              ),
            ),
            const SliverToBoxAdapter(child: OfflineBanner()),
            ...body,
          ],
        ),
      ),
    );
  }
}

/// Reading the photo: a spinner and what's happening, announced once.
class _Reading extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      key: const Key('scan_reading'),
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator.adaptive(),
            SizedBox(height: AppDimens.space3),
            Text(
              context.l10n.scanReading,
              style: context.text(TextRole.body).copyWith(color: p.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// The photo taken, small: the reader sees which menu this is.
class _PhotoThumb extends StatelessWidget {
  const new({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = AppDimens.scanThumb;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final placeholder = ColoredBox(
      color: p.surfaceRaised,
      child: Icon(AppIcons.photo, color: p.inkMuted, size: AppDimens.icon),
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        image: true,
        label: context.l10n.scanPhoto,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppDimens.radiusSm),
          child: SizedBox.square(
            dimension: size,
            child: Image.file(
              File(path),
              key: const Key('scan_photo'),
              fit: BoxFit.cover,
              // Decoded small: the photo may be 2048 px wide.
              cacheWidth: (size * ratio).round(),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => placeholder,
              // A frame or two while it decodes: the placeholder, not a hole.
              frameBuilder: (_, child, frame, sync) =>
                  sync || frame != null ? child : placeholder,
            ),
          ),
        ),
      ),
    );
  }
}
