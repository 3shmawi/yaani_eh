import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaani_eh/core/analytics/analytics.dart';
import 'package:yaani_eh/core/di/dependencies.dart';
import 'package:yaani_eh/core/feature_flags/feature_flags.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/catalog_sync/presentation/catalog_sync_controller.dart';
import 'package:yaani_eh/features/menu_scan/domain/entities/menu_matches.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/text_recognizer.dart';
import 'package:yaani_eh/features/menu_scan/domain/usecases/scan_menu.dart';

/// Override in tests with fakes.
final menuPhotosProvider = Provider<MenuPhotos>(
  (ref) => Dependencies.menuPhotos,
);
final textRecognizerProvider = Provider<TextRecognizer>(
  (ref) => Dependencies.textRecognizer,
);

/// The scanner's buttons show on Home and search ([Flags.menuScanner]).
final menuScannerEnabledProvider = FutureProvider<bool>(
  (ref) => FeatureFlags.isEnabled(Flags.menuScanner),
);

/// The name index, rebuilt whenever the catalog syncs.
final scanMenuProvider = Provider<ScanMenu?>((ref) {
  final items = ref.watch(catalogItemsProvider).value;
  return items == null ? null : ScanMenu(items);
});

/// One scan at a time, dropped (photo deleted) when the page closes.
final NotifierProvider<MenuScanController, MenuScanState> menuScanProvider =
    NotifierProvider.autoDispose<MenuScanController, MenuScanState>(
      MenuScanController.new,
    );

/// What the scan page shows.
sealed class MenuScanState {
  const new();
}

/// Before a photo: what it does, the camera and the photo picker.
final class ScanIdle extends MenuScanState {
  const new();
}

/// Reading the photo's text and matching it.
final class ScanReading extends MenuScanState {
  const new(this.photoPath);

  final String photoPath;
}

/// Done: the items the menu names (possibly none).
final class ScanDone extends MenuScanState {
  const new(this.photoPath, this.matches);

  final String photoPath;
  final MenuMatches matches;
}

/// The camera (or photos) was refused.
final class ScanDenied extends MenuScanState {
  const new(this.source);

  final PhotoSource source;
}

/// The photo couldn't be taken or read; [photoPath] is kept to retry.
final class ScanFailed extends MenuScanState {
  const new(this.failure, {this.photoPath});

  final AppFailure failure;
  final String? photoPath;
}

/// Takes the photo, reads it on the phone and matches it to the catalog.
/// Keeps no text: only the matched items and the line count reach the
/// state, and analytics get counts only.
class MenuScanController extends Notifier<MenuScanState> {
  late MenuPhotos _photos;
  String? _photo;
  bool _picking = false;

  @override
  MenuScanState build() {
    final photos = _photos = ref.watch(menuPhotosProvider);
    // Keeps the catalog and its name index loaded while the page is open
    // (a provider nobody listens to is paused), without rebuilding the scan
    // when the catalog syncs.
    ref.listen(scanMenuProvider, (_, _) {});
    ref.onDispose(() {
      final photo = _photo;
      if (photo != null) unawaited(photos.discard(photo));
    });
    return const ScanIdle();
  }

  /// Android closed the app while the camera was open: read that photo.
  Future<void> recoverLost() async {
    final path = await _photos.recoverLost();
    if (path != null && ref.mounted) await _read(path);
  }

  Future<void> take(PhotoSource source) async {
    if (_picking || state is ScanReading) return;
    _picking = true;
    try {
      unawaited(
        Analytics.capture('menu_scan_started', {'source': source.name}),
      );
      final picked = await _photos.pick(source);
      if (!ref.mounted) return;
      switch (picked) {
        case Failed(failure: PermissionFailure()):
          state = ScanDenied(source);
          _failed('denied');
        case Failed(:final failure):
          state = ScanFailed(failure);
          _failed('photo');
        case Success(value: final path?):
          await _read(path);
        case Success():
        // Backed out of the camera: keep what was on screen.
      }
    } finally {
      _picking = false;
    }
  }

  /// Reads the same photo again, or starts over without one.
  Future<void> retry() async {
    final photo = _photo;
    if (photo == null) {
      state = const ScanIdle();
    } else {
      await _read(photo);
    }
  }

  Future<void> _read(String path) async {
    final previous = _photo;
    if (previous != null && previous != path) {
      unawaited(_photos.discard(previous));
    }
    _photo = path;
    state = ScanReading(path);
    final watch = Stopwatch()..start();
    final lines = await ref.read(textRecognizerProvider).recognize(path);
    if (!ref.mounted) return;
    switch (lines) {
      case Failed(:final failure):
        state = ScanFailed(failure, photoPath: path);
        _failed('read');
      case Success(:final value):
        final scan =
            ref.read(scanMenuProvider) ??
            ScanMenu(await ref.read(catalogItemsProvider.future));
        if (!ref.mounted) return;
        final matches = scan(value);
        state = ScanDone(path, matches);
        unawaited(
          Analytics.capture('menu_scan_finished', {
            'matched_count': matches.items.length,
            'line_count': matches.lineCount,
            'ms': watch.elapsedMilliseconds,
          }),
        );
    }
  }

  void _failed(String reason) =>
      unawaited(Analytics.capture('menu_scan_failed', {'reason': reason}));
}
