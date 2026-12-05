import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:yaani_eh/core/analytics/analytics.dart';

/// Remote feature flags (PostHog). Turn features on/off, or roll them out to
/// a percentage of users, from the PostHog dashboard — no release needed.
///
/// Keep flag names in [Flags] so they're easy to find and remove later.
abstract final class FeatureFlags {
  /// Flags a demo or integration test turns on without PostHog.
  @visibleForTesting
  static final Set<String> forcedOn = {};

  static Future<bool> isEnabled(String flag) async {
    if (forcedOn.contains(flag)) return true;
    if (!Analytics.isEnabled) return false;
    return await Posthog().isFeatureEnabled(flag);
  }

  static Future<void> reload() async {
    if (!Analytics.isEnabled) return;
    await Posthog().reloadFeatureFlags();
  }
}

/// All feature flag keys used by the app.
abstract final class Flags {
  static const example = 'example_flag';

  /// The menu scanner's buttons on Home and search
  /// (docs/features/menu_scan.md). `/scan` links work either way.
  static const menuScanner = 'menu_scanner';

  /// Ask for a store rating (core/review/review_prompt.dart). Off until you
  /// create the flag in PostHog and turn it on.
  static const reviewPrompt = 'review_prompt';
}
