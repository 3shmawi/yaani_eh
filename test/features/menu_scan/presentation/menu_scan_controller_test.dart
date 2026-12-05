import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/catalog_sync/presentation/catalog_sync_controller.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_controller.dart';

import '../../../helpers/fake_catalog_repository.dart';
import '../../../helpers/fake_menu_scan.dart';

void main() {
  late FakeMenuPhotos photos;
  late FakeTextRecognizer recognizer;
  late ProviderContainer container;
  late ProviderSubscription<MenuScanState> sub;

  setUp(() {
    photos = FakeMenuPhotos();
    recognizer = FakeTextRecognizer();
    container = ProviderContainer(
      overrides: [
        catalogRepositoryProvider.overrideWithValue(
          FakeCatalogRepository(has: true),
        ),
        ...menuScanOverrides(photos: photos, recognizer: recognizer),
      ],
    );
    // Keeps the auto-disposed scan alive, like the page does.
    sub = container.listen(menuScanProvider, (_, _) {});
    addTearDown(container.dispose);
  });

  MenuScanController controller() => container.read(menuScanProvider.notifier);
  MenuScanState state() => container.read(menuScanProvider);

  test('starts idle', () => expect(state(), isA<ScanIdle>()));

  test("camera photo → read → the menu's drinks, in menu order", () async {
    await controller().take(PhotoSource.camera);
    expect(photos.picked, [PhotoSource.camera]);
    expect(recognizer.read, ['/tmp/menu.jpg']);
    final done = state() as ScanDone;
    expect(done.photoPath, '/tmp/menu.jpg');
    expect(done.matches.items.map((i) => i.slug), [
      'espresso',
      'cortado',
      'flat_white',
      'spanish_latte',
      'iced_spanish_latte',
      'cold_brew',
    ]);
    expect(done.matches.lineCount, sampleMenuLines.length);
  });

  test('shows "reading" while the photo is read', () async {
    recognizer.gate = Completer<void>();
    final taking = controller().take(PhotoSource.gallery);
    await pumpEventQueue();
    expect(state(), isA<ScanReading>());
    // A second tap while reading does nothing.
    await controller().take(PhotoSource.camera);
    expect(photos.picked, [PhotoSource.gallery]);
    recognizer.gate!.complete();
    await taking;
    expect(state(), isA<ScanDone>());
  });

  test('backing out of the camera keeps what was on screen', () async {
    await controller().take(PhotoSource.camera);
    final before = state();
    photos.next = const Success(null);
    await controller().take(PhotoSource.camera);
    expect(state(), same(before));
  });

  test('nothing known on the menu: done, with no items', () async {
    recognizer.lines = ['Croissant 40', 'Club sandwich 95'];
    await controller().take(PhotoSource.camera);
    expect((state() as ScanDone).matches.isEmpty, isTrue);
  });

  test('the camera refused: denied, with the source', () async {
    photos.next = const Failed(PermissionFailure());
    await controller().take(PhotoSource.camera);
    expect((state() as ScanDenied).source, PhotoSource.camera);
    expect(recognizer.read, isEmpty);
  });

  test(
    'the picker failed: an error without a photo; retry starts over',
    () async {
      photos.next = const Failed(UnknownFailure());
      await controller().take(PhotoSource.gallery);
      final failed = state() as ScanFailed;
      expect(failed.photoPath, isNull);
      await controller().retry();
      expect(state(), isA<ScanIdle>());
    },
  );

  test('reading failed: retry reads the same photo again', () async {
    recognizer.failWith = const TimeoutFailure();
    await controller().take(PhotoSource.camera);
    expect((state() as ScanFailed).photoPath, '/tmp/menu.jpg');
    recognizer.failWith = null;
    await controller().retry();
    expect(recognizer.read, ['/tmp/menu.jpg', '/tmp/menu.jpg']);
    expect(state(), isA<ScanDone>());
  });

  test(
    'a new photo deletes the last one; closing deletes the current',
    () async {
      photos.next = const Success('/tmp/one.jpg');
      await controller().take(PhotoSource.camera);
      photos.next = const Success('/tmp/two.jpg');
      await controller().take(PhotoSource.camera);
      expect(photos.discarded, ['/tmp/one.jpg']);
      sub.close();
      await pumpEventQueue();
      expect(photos.discarded, ['/tmp/one.jpg', '/tmp/two.jpg']);
    },
  );

  test('a photo lost when Android closed the app is read on return', () async {
    photos.lost = '/tmp/lost.jpg';
    await controller().recoverLost();
    expect((state() as ScanDone).photoPath, '/tmp/lost.jpg');
  });

  test('no lost photo: stays idle', () async {
    await controller().recoverLost();
    expect(state(), isA<ScanIdle>());
  });

  test('hostile text from a photo is only matched, never kept', () async {
    recognizer.lines = [
      '<script>alert(1)</script>',
      "'; DROP TABLE items; --",
      'x' * 100000,
      'Latte',
    ];
    await controller().take(PhotoSource.camera);
    final done = state() as ScanDone;
    expect(done.matches.items.map((i) => i.slug), ['latte']);
  });
}
