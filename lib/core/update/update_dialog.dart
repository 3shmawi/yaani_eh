import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yaani_eh/core/adaptive/adaptive.dart';
import 'package:yaani_eh/core/theme/app_colors.dart';
import 'package:yaani_eh/core/theme/app_dimens.dart';
import 'package:yaani_eh/core/theme/app_icons.dart';
import 'package:yaani_eh/core/theme/app_text_styles.dart';
import 'package:yaani_eh/core/ui/app_message.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';
import 'package:yaani_eh/core/update/update_info.dart';
import 'package:yaani_eh/l10n/l10n.dart';

/// Shows the update in the app's own style: an optional update as a glass
/// sheet ("Update" / "Later", built on `showAppSheet`), a forced update as
/// a full screen the user can't leave.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  if (info.isForce) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ForcedUpdatePage(info: info),
      ),
    );
  }
  return showAppSheet<void>(
    context,
    closeLabel: context.l10n.updateLater,
    builder: (sheetContext) =>
        UpdateView(info: info, onLater: () => Navigator.of(sheetContext).pop()),
  );
}

/// "What's new" as separate points: one per line, list markers removed.
List<String> changelogPoints(String changelog) => [
  for (final line in changelog.split('\n'))
    if (line.replaceFirst(RegExp(r'^\s*([-*•·]|\d+[.)])\s*'), '').trim()
        case final point when point.isNotEmpty)
      point,
];

/// The update's content, shared by the sheet and the forced screen.
class UpdateView extends StatelessWidget {
  const new({required this.info, this.onLater, super.key});

  final UpdateInfo info;

  /// Shown as "Later" for an optional update.
  final VoidCallback? onLater;

  Future<void> _openStore(BuildContext context) async {
    final message = appMessenger(context);
    final failed = context.l10n.errorUnknown;
    final uri = Uri.tryParse(info.config.storeUrl);
    final opened =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) message(failed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final arabic = changelogPoints(info.config.changelogAr);
    // No Arabic text yet (e.g. the daily auto-announce found none) → English.
    final points = isArabic && arabic.isNotEmpty
        ? arabic
        : changelogPoints(info.config.changelogEn);
    final current = info.current.toString();
    final latest = info.config.latest.toString();
    final body = context.text(TextRole.body).copyWith(color: p.ink);

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppDimens.space6,
        AppDimens.space2,
        AppDimens.space6,
        AppDimens.space6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: AppDimens.icon * 3,
              height: AppDimens.icon * 3,
              decoration: BoxDecoration(
                color: p.brandSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                AdaptiveIcons.update(context),
                size: AppDimens.icon * 1.5,
                color: p.brand,
              ),
            ),
          ),
          SizedBox(height: AppDimens.space4),
          Semantics(
            header: true,
            child: Text(
              info.isForce ? l10n.updateForceTitle : l10n.updateOptionalTitle,
              style: context.text(TextRole.headline).copyWith(color: p.ink),
              textAlign: TextAlign.center,
            ),
          ),
          if (info.isForce) ...[
            SizedBox(height: AppDimens.space2),
            Text(
              l10n.updateForceMessage,
              style: body.copyWith(color: p.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
          SizedBox(height: AppDimens.space4),
          // "1.0.0 → 1.1.0" reads left to right in Arabic too; screen
          // readers get the full sentence.
          Semantics(
            label: l10n.updateVersions(current, latest),
            excludeSemantics: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              textDirection: TextDirection.ltr,
              spacing: AppDimens.space2,
              children: [
                _VersionChip(current, key: const Key('update_current')),
                // Points right in Arabic too, like the versions.
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Icon(
                    AppIcons.forward,
                    size: AppDimens.iconChip,
                    color: p.inkMuted,
                  ),
                ),
                _VersionChip(
                  latest,
                  key: const Key('update_latest'),
                  emphasis: true,
                ),
              ],
            ),
          ),
          if (points.isNotEmpty) ...[
            SizedBox(height: AppDimens.space6),
            Text(
              l10n.updateWhatsNew,
              style: context.text(TextRole.label).copyWith(color: p.ink),
            ),
            SizedBox(height: AppDimens.space2),
            for (final point in points)
              Padding(
                padding: EdgeInsetsDirectional.only(bottom: AppDimens.space1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppDimens.space2,
                  children: [
                    Text('•', style: body),
                    Expanded(
                      child: Text(
                        point,
                        style: AppTextStyles.forText(
                          point,
                          TextRole.body,
                        ).copyWith(color: p.ink),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          SizedBox(height: AppDimens.space6),
          AppButton(
            key: const Key('update_now'),
            label: l10n.updateNow,
            expand: true,
            onPressed: () => unawaited(_openStore(context)),
          ),
          if (!info.isForce && onLater != null) ...[
            SizedBox(height: AppDimens.space1),
            AppButton(
              key: const Key('update_later'),
              label: l10n.updateLater,
              kind: AppButtonKind.text,
              expand: true,
              onPressed: onLater,
            ),
          ],
        ],
      ),
    );
  }
}

class _VersionChip extends StatelessWidget {
  const new(this.version, {this.emphasis = false, super.key});

  final String version;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: AppDimens.space2,
        vertical: AppDimens.space1,
      ),
      decoration: BoxDecoration(
        color: emphasis ? p.brand : p.surfaceRaised,
        borderRadius: BorderRadius.circular(AppDimens.radiusSm),
      ),
      child: Text(
        version,
        style: AppTextStyles.latin(TextRole.label)
            .copyWith(color: emphasis ? p.onBrand : p.ink),
      ),
    );
  }
}

/// A forced update: the whole screen, no way back until the user updates.
class ForcedUpdatePage extends StatelessWidget {
  const new({required this.info, super.key});

  final UpdateInfo info;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AppScaffold(
        body: Center(
          child: SingleChildScrollView(child: UpdateView(info: info)),
        ),
      ),
    );
  }
}
