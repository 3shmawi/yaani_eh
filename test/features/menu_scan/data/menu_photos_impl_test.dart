import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/menu_scan/data/repositories/menu_photos_impl.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';

class _Picker extends Mock implements ImagePicker;

void main() {
  setUpAll(() => registerFallbackValue(ImageSource.camera));

  late _Picker picker;
  late MenuPhotosImpl photos;

  setUp(() {
    picker = _Picker();
    photos = MenuPhotosImpl(picker);
  });

  void pickReturns(Future<XFile?> Function() answer) => when(
    () => picker.pickImage(
      source: any(named: 'source'),
      maxWidth: any(named: 'maxWidth'),
      maxHeight: any(named: 'maxHeight'),
      imageQuality: any(named: 'imageQuality'),
      requestFullMetadata: any(named: 'requestFullMetadata'),
    ),
  ).thenAnswer((_) => answer());

  test(
    'camera and gallery map to the system sources, small and private',
    () async {
      pickReturns(() async => XFile('/tmp/a.jpg'));
      expect(
        (await photos.pick(PhotoSource.camera) as Success<String?>).value,
        '/tmp/a.jpg',
      );
      await photos.pick(PhotoSource.gallery);
      final sources = verify(
        () => picker.pickImage(
          source: captureAny(named: 'source'),
          maxWidth: MenuPhotosImpl.maxSide,
          maxHeight: MenuPhotosImpl.maxSide,
          imageQuality: 85,
          requestFullMetadata: false,
        ),
      ).captured;
      expect(sources, [ImageSource.camera, ImageSource.gallery]);
    },
  );

  test('backing out of the camera is not a failure', () async {
    pickReturns(() async => null);
    final result = await photos.pick(PhotoSource.camera);
    expect((result as Success<String?>).value, isNull);
  });

  test('the camera refused: a permission failure', () async {
    pickReturns(
      () async => throw PlatformException(code: 'camera_access_denied'),
    );
    final result = await photos.pick(PhotoSource.camera);
    expect((result as Failed).failure, isA<PermissionFailure>());
  });

  test("only the picker's temporary copies can be deleted", () {
    final temp = Directory.systemTemp.path;
    expect(MenuPhotosImpl.isTemporaryCopy('$temp/image_picker_1.jpg'), isTrue);
    expect(
      MenuPhotosImpl.isTemporaryCopy(
        '/data/user/0/com.mohager.yaanieh/cache/scaled_1.jpg',
      ),
      isTrue,
    );
    for (final path in [
      '/storage/emulated/0/DCIM/Camera/menu.jpg',
      '/var/mobile/Media/DCIM/100APPLE/IMG_0001.JPG',
      '$temp/../etc/passwd',
      '',
    ]) {
      expect(MenuPhotosImpl.isTemporaryCopy(path), isFalse, reason: path);
    }
  });

  test('discard deletes a temporary copy, and ignores the rest', () async {
    final dir = Directory.systemTemp.createTempSync('scan_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final copy = File('${dir.path}/menu.jpg')..writeAsStringSync('x');
    await photos.discard(copy.path);
    expect(copy.existsSync(), isFalse);
    // Already gone, or never ours: no error.
    await photos.discard(copy.path);
    await photos.discard('/storage/emulated/0/DCIM/menu.jpg');
  });

  test('no lost photo outside Android', () async {
    expect(await photos.recoverLost(), isNull);
  });
}
