import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../services/geu/face_unlock_service.dart';

/// Whether photos taken with the front camera come out mirrored (like the
/// preview) and must be flipped back before upload. The face service needs
/// unmirrored frames, otherwise "toleh kiri" and "toleh kanan" are swapped.
/// ponytail: per-platform guess — Android (CameraX) saves the sensor image,
/// iOS (AVFoundation) mirrors front-camera photos. Verify on a real device.
bool get _frontPhotoIsMirrored => Platform.isIOS;

String _prepareFrameIsolate(List<int> bytes) =>
    FaceUnlockService.prepareFrame(bytes, mirror: _frontPhotoIsMirrored);

/// Camera flow for unlocking a device-locked account with the user's
/// approved face. Pops `true` when the device lock moved to this device —
/// the caller then retries its login.
class FaceUnlockScreen extends StatefulWidget {
  final String conflictToken;

  const FaceUnlockScreen({super.key, required this.conflictToken});

  @override
  State<FaceUnlockScreen> createState() => _FaceUnlockScreenState();
}

class _FaceUnlockScreenState extends State<FaceUnlockScreen> {
  CameraController? _camera;
  FaceUnlockChallenge? _challenge;
  final List<String> _frames = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
      _frames.clear();
      _challenge = null;
    });
    try {
      final challenge = await FaceUnlockService.challenge(widget.conflictToken);
      if (_camera == null) {
        final cameras = await availableCameras();
        final front = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => throw StateError('Kamera depan tidak ditemukan.'),
        );
        final controller = CameraController(
          front,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        _camera = controller;
      }
      if (!mounted) return;
      setState(() {
        _challenge = challenge;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(e);
        _busy = false;
      });
    }
  }

  Future<void> _capture() async {
    final camera = _camera;
    final challenge = _challenge;
    if (camera == null || challenge == null || _busy) return;
    setState(() => _busy = true);
    try {
      final photo = await camera.takePicture();
      final bytes = await photo.readAsBytes();
      final frame = await compute(_prepareFrameIsolate, bytes.toList());
      _frames.add(frame);
      if (_frames.length < challenge.steps.length) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      await FaceUnlockService.verify(widget.conflictToken, challenge.nonce, List.of(_frames));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      // The nonce is single-use: any failure needs a fresh challenge.
      setState(() {
        _error = _friendly(e);
        _challenge = null;
        _busy = false;
      });
    }
  }

  String _friendly(Object e) {
    if (e is CameraException) {
      if (e.code.contains('AccessDenied') || e.code.contains('Restricted')) {
        return 'Izin kamera ditolak. Izinkan kamera di pengaturan, lalu coba lagi.';
      }
      return 'Kamera tidak dapat dibuka.';
    }
    if (e is StateError) return e.message;
    final text = e.toString().replaceFirst('Exception: ', '');
    return text.isEmpty ? 'Verifikasi wajah gagal.' : text;
  }

  @override
  Widget build(BuildContext context) {
    final challenge = _challenge;
    final camera = _camera;
    final step = challenge != null && _frames.length < challenge.steps.length
        ? challenge.steps[_frames.length]
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi Wajah')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: camera != null && camera.value.isInitialized
                      ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: camera.value.previewSize?.height ?? 480,
                            height: camera.value.previewSize?.width ?? 640,
                            child: CameraPreview(camera),
                          ),
                        )
                      : Container(color: AppColors.backgroundGrey),
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _busy ? null : _start,
                  child: const Text('Coba lagi'),
                ),
              ] else if (step != null) ...[
                Text(
                  'Langkah ${_frames.length + 1} dari ${challenge!.steps.length}',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  FaceUnlockService.stepLabel(step),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tahan posisi, lalu tekan Ambil Foto.',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _capture,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(_busy ? 'Memproses...' : 'Ambil Foto'),
                  ),
                ),
              ] else
                const Center(child: CircularProgressIndicator()),
            ],
          ),
        ),
      ),
    );
  }
}
