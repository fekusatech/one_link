import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:one_link/services/geu/face_unlock_service.dart';

List<int> _jpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  // Left half black, right half white — lets the mirror test see a flip.
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final v = x < width ~/ 2 ? 0 : 255;
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return img.encodeJpg(image, quality: 95);
}

void main() {
  group('FaceUnlockService.prepareFrame', () {
    test('returns plain base64 JPEG (no data: prefix) capped at 640 px wide', () {
      final out = FaceUnlockService.prepareFrame(_jpeg(1280, 960), mirror: false);
      expect(out.startsWith('data:'), isFalse);
      final decoded = img.decodeJpg(base64Decode(out))!;
      expect(decoded.width, 640);
      expect(decoded.height, 480);
    });

    test('keeps small frames at their size', () {
      final decoded = img.decodeJpg(
        base64Decode(FaceUnlockService.prepareFrame(_jpeg(320, 240), mirror: false)),
      )!;
      expect(decoded.width, 320);
      expect(decoded.height, 240);
    });

    test('mirror: true flips the image horizontally', () {
      final plain = img.decodeJpg(
        base64Decode(FaceUnlockService.prepareFrame(_jpeg(320, 240), mirror: false)),
      )!;
      final flipped = img.decodeJpg(
        base64Decode(FaceUnlockService.prepareFrame(_jpeg(320, 240), mirror: true)),
      )!;
      expect(plain.getPixel(10, 120).r, lessThan(60)); // left stays dark
      expect(flipped.getPixel(10, 120).r, greaterThan(200)); // left now bright
    });

    test('throws on bytes that are not an image', () {
      expect(
        () => FaceUnlockService.prepareFrame([1, 2, 3], mirror: false),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('FaceUnlockService.stepLabel', () {
    test('uses the same Indonesian instructions as the web', () {
      expect(FaceUnlockService.stepLabel('front'), 'Lihat lurus ke kamera');
      expect(FaceUnlockService.stepLabel('turn_left'), 'Tolehkan kepala ke kiri');
      expect(FaceUnlockService.stepLabel('turn_right'), 'Tolehkan kepala ke kanan');
      expect(FaceUnlockService.stepLabel('look_up'), 'Dongakkan kepala sedikit ke atas');
    });
  });
}
