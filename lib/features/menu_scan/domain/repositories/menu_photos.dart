import 'package:yaani_eh/core/network/result.dart';

/// Where the menu photo comes from.
enum PhotoSource { camera, gallery }

/// Takes or picks one photo of a menu with the system camera or photo
/// picker. The app keeps only a temporary copy, deleted with [discard].
abstract interface class MenuPhotos {
  /// The photo's path, or null when the person backed out.
  /// `Failed(PermissionFailure)` when the camera or photos were refused.
  Future<Result<String?>> pick(PhotoSource source);

  /// Android may close the app while the camera is open; the photo taken
  /// then comes back here on the next start. Null when there is none.
  Future<String?> recoverLost();

  /// Deletes the app's copy of a photo (never the person's own photo).
  Future<void> discard(String path);
}
