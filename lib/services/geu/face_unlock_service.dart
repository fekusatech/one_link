import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'geu_api_client.dart';

/// Challenge from the server: a single-use [nonce] (2 minutes) and the head
/// movements to capture, always starting with `front`.
class FaceUnlockChallenge {
  final String nonce;
  final List<String> steps;

  const FaceUnlockChallenge(this.nonce, this.steps);
}

/// Unlocks a device-locked account with the user's admin-approved face
/// (phase 2 of face verification, same flow as the GEU One Login web page).
/// Public endpoints — the user is not logged in yet; the conflict token from
/// [DeviceLockConflictException] identifies them.
class FaceUnlockService {
  static const _maxWidth = 640;

  static Future<FaceUnlockChallenge> challenge(String conflictToken) async {
    final dio = await GeuApiClient.instance;
    final res = await dio.post(
      '/api-auth/device-lock/face-challenge',
      data: {'conflict_token': conflictToken},
    );
    final body = res.data as Map<String, dynamic>;
    if (body['status'] != 'success') {
      throw Exception(body['message'] ?? 'Gagal memulai verifikasi wajah.');
    }
    final data = body['data'] as Map<String, dynamic>;
    return FaceUnlockChallenge(
      data['nonce'] as String,
      (data['steps'] as List).map((e) => e.toString()).toList(),
    );
  }

  static Future<void> verify(
    String conflictToken,
    String nonce,
    List<String> frames,
  ) async {
    final dio = await GeuApiClient.instance;
    final res = await dio.post(
      '/api-auth/device-lock/face-verify',
      data: {'conflict_token': conflictToken, 'nonce': nonce, 'frames': frames},
    );
    final body = res.data as Map<String, dynamic>;
    if (body['status'] != 'success') {
      throw Exception(body['message'] ?? 'Verifikasi wajah gagal.');
    }
  }

  /// Turns a camera JPEG into what the face service expects: EXIF rotation
  /// applied (OpenCV ignores EXIF), optionally un-mirrored, at most 640 px
  /// wide, plain base64 without a `data:` prefix.
  static String prepareFrame(List<int> jpegBytes, {required bool mirror}) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(Uint8List.fromList(jpegBytes));
    } catch (_) {
      // The image package can throw (e.g. RangeError) on garbage bytes.
      decoded = null;
    }
    if (decoded == null) {
      throw StateError('Foto kamera tidak bisa dibaca.');
    }
    var image = img.bakeOrientation(decoded);
    if (mirror) image = img.flipHorizontal(image);
    if (image.width > _maxWidth) {
      image = img.copyResize(
        image,
        width: _maxWidth,
        height: (image.height * _maxWidth / image.width).round(),
      );
    }
    return base64Encode(img.encodeJpg(image, quality: 85));
  }

  static String stepLabel(String step) {
    switch (step) {
      case 'front':
        return 'Lihat lurus ke kamera';
      case 'turn_left':
        return 'Tolehkan kepala ke kiri';
      case 'turn_right':
        return 'Tolehkan kepala ke kanan';
      case 'look_up':
        return 'Dongakkan kepala sedikit ke atas';
      default:
        return step;
    }
  }
}
