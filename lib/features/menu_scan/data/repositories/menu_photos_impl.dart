import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';

/// The system camera and photo picker (image_picker). Android needs no
/// permission: the system camera app takes the photo, and the Photo Picker
/// needs none. iOS asks once (Info.plist + InfoPlist.strings).
class MenuPhotosImpl implements MenuPhotos {
  new([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Plenty for text (ML Kit wants ≥ 16 px per character) without making
  /// the phone read a 48-megapixel photo.
  static const maxSide = 2048.0;

  /// camera_access_denied / photo_access_denied (iOS) become a
  /// `PermissionFailure` in [guard].
  @override
  Future<Result<String?>> pick(PhotoSource source) => guard(
    () async {
      final photo = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxSide,
        maxHeight: maxSide,
        imageQuality: 85,
        // No location or other metadata is needed, and iOS then doesn't
        // ask for the whole library.
        requestFullMetadata: false,
      );
      return photo?.path;
    },
    retries: 0,
    // The person may take their time framing the menu.
    timeout: const Duration(minutes: 30),
  );

  @override
  Future<String?> recoverLost() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final lost = await _picker.retrieveLostData();
      return lost.file?.path;
    } on Object {
      return null;
    }
  }

  /// Only the picker's copies, which live in the app's temporary or cache
  /// folder; anything else is left alone.
  @visibleForTesting
  static bool isTemporaryCopy(String path) {
    if (path.contains('..')) return false;
    return path.startsWith(Directory.systemTemp.path) ||
        RegExp(r'^/data/(user/\d+|data)/[^/]+/cache/').hasMatch(path);
  }

  @override
  Future<void> discard(String path) async {
    if (!isTemporaryCopy(path)) return;
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } on Object {
      // Already gone, or the system cleans its cache itself.
    }
  }
}
