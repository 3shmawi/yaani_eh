import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yaani_eh/core/analytics/analytics.dart';
import 'package:yaani_eh/core/config/env.dart';
import 'package:yaani_eh/core/privacy/consent.dart';
import 'package:yaani_eh/core/router/app_router.dart';
import 'package:yaani_eh/core/router/app_routes.dart';
import 'package:yaani_eh/core/theme/app_colors.dart';
import 'package:yaani_eh/core/theme/app_dimens.dart';
import 'package:yaani_eh/core/theme/app_text_styles.dart';
import 'package:yaani_eh/core/ui/app_ui.dart';
import 'package:yaani_eh/l10n/l10n.dart';

/// The question itself: what is collected, why, and that it can be changed
/// later. Both answers look the same (no nudging, as GDPR guidance asks).
class ConsentSheet extends StatelessWidget {
  const new({required this.onChoice, super.key});

  final ValueChanged<ConsentChoice> onChoice;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppDimens.space6,
        0,
        AppDimens.space6,
        AppDimens.space6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.consentTitle,
              style: context.text(TextRole.title).copyWith(color: p.ink),
            ),
          ),
          SizedBox(height: AppDimens.space2),
          Text(
            l10n.consentBody,
            style: context.text(TextRole.body).copyWith(color: p.ink),
          ),
          SizedBox(height: AppDimens.space6),
          // Both answers look the same: no nudging.
          Row(
            spacing: AppDimens.space2,
            children: [
              Expanded(
                child: AppButton(
                  key: const Key('consent_deny'),
                  label: l10n.consentDeny,
                  expand: true,
                  onPressed: () => onChoice(ConsentChoice.denied),
                ),
              ),
              Expanded(
                child: AppButton(
                  key: const Key('consent_allow'),
                  label: l10n.consentAllow,
                  expand: true,
                  onPressed: () => onChoice(ConsentChoice.granted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks once, on the home screen (after onboarding, never on top of
/// another screen or the update dialog's launch), when there is something
/// to ask about: a PostHog key or a Clarity id in the env file. Closing the
/// sheet without answering asks again next launch; nothing is collected
/// meanwhile.
class ConsentListener extends StatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  /// An analytics SDK is set up in this build's env file.
  static bool get isNeeded =>
      Analytics.isConfigured || Env.clarityProjectId.isNotEmpty;

  @override
  State<ConsentListener> createState() => _ConsentListenerState();
}

class _ConsentListenerState extends State<ConsentListener> {
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    if (!ConsentListener.isNeeded) return;
    appRouter.routerDelegate.addListener(_maybeAsk);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAsk());
  }

  @override
  void dispose() {
    appRouter.routerDelegate.removeListener(_maybeAsk);
    super.dispose();
  }

  void _maybeAsk() {
    if (_asked || Consent.analytics.value != ConsentChoice.unknown) return;
    final location = appRouter.routerDelegate.currentConfiguration.uri.path;
    final context = rootNavigatorKey.currentContext;
    if (location != AppRoutes.home || context == null) return;
    _asked = true;
    appRouter.routerDelegate.removeListener(_maybeAsk);
    unawaited(
      showAppSheet<void>(
        context,
        builder: (sheetContext) => ConsentSheet(
          onChoice: (choice) {
            unawaited(Consent.set(choice));
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
