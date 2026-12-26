import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/geu/surat_jalan_models.dart';
import '../models/surat_jalan.dart';
import '../services/geu/gps_service.dart';
import '../services/geu/photo_watermark_service.dart';
import '../services/geu/pickup_service.dart';
import '../services/geu/surat_jalan_service.dart';
import '../utils/wa_format.dart';
import 'wa_estimasi_dialog.dart';

const _defaultMaxDistanceM = 200;
const _btnMinSize = Size(0, 44);
final _btnShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));

class CheckinSection extends StatefulWidget {
  const CheckinSection({
    super.key,
    required this.detail,
    required this.suratJalanKode,
    required this.canAct,
    required this.onChanged,
  });

  final SuratJalanDetail detail;
  final String suratJalanKode;
  final bool canAct;
  final Future<void> Function() onChanged;

  @override
  State<CheckinSection> createState() => _CheckinSectionState();
}

class _CheckinSectionState extends State<CheckinSection> {
  final _picker = ImagePicker();
  GeuWoPhotos? _wo;
  String? _woError;
  bool _woLoading = true;
  List<GeuSuratJalanPhoto> _bukti = const [];
  bool _unclear = false;
  bool _busy = false;
  int _maxDistanceM = _defaultMaxDistanceM;

  int get _id => int.parse(widget.detail.suratJalanDetailId);

  @override
  void initState() {
    super.initState();
    _loadWo();
    _loadBukti();
  }

  @override
  void didUpdateWidget(CheckinSection old) {
    super.didUpdateWidget(old);
    if (old.detail.buktiLokasiCount != widget.detail.buktiLokasiCount) _loadBukti();
  }

  Future<void> _loadWo() async {
    setState(() {
      _woLoading = true;
      _woError = null;
    });
    try {
      final wo = await GeuSuratJalanService.fetchWoPhotos(_id);
      if (!mounted) return;
      setState(() => _wo = wo);
    } catch (e) {
      if (!mounted) return;
      setState(() => _woError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _woLoading = false);
    }
  }

  Future<void> _loadBukti() async {
    if (widget.detail.buktiLokasiCount == 0) {
      if (_bukti.isNotEmpty) setState(() => _bukti = const []);
      return;
    }
    try {
      await PickupService.warmMediaConfig();
      final photos = await GeuSuratJalanService.getDetailPhotos(_id);
      if (!mounted) return;
      setState(() => _bukti = photos.where((p) => p.photoType == 'bukti_lokasi').toList());
    } catch (_) {
      // Foto lokasi tambahan: gagal dimuat tidak menghalangi check-in.
    }
  }

  List<String> get _urls {
    final wo = _wo;
    return [
      if (wo?.checkinPhoto != null) wo!.checkinPhoto!,
      if (wo?.checkoutPhoto != null) wo!.checkoutPhoto!,
      for (final p in _bukti) PickupService.resolveMediaUrl(p.filePath),
    ].where((u) => u.isNotEmpty).toList();
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  // Satu aksi berjalan sekaligus; error ditampilkan sebagai SnackBar.
  Future<T?> _run<T>(Future<T> Function() action) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await action();
    } catch (e) {
      if (mounted) _snack(e.toString().replaceFirst('Exception: ', ''));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadBukti() async {
    await _run(() async {
      final photo = await _picker.pickImage(source: ImageSource.camera, imageQuality: 90);
      if (photo == null) return;
      final raw = await photo.readAsBytes();
      if (!mounted) return;
      final bytes = await PhotoWatermarkService.applyAndEncode(
        raw,
        label: 'Foto Lokasi',
        suratJalanKode: widget.suratJalanKode,
      );
      if (!mounted) return;
      await GeuSuratJalanService.uploadPhotos(_id, [GeuPhotoUpload(bytes: bytes, photoType: 'bukti_lokasi')]);
      if (!mounted) return;
      await widget.onChanged();
    });
  }

  Future<void> _checkin() async {
    await _run(() async {
      final fix = await GpsService.getCurrentFix();
      if (!mounted) return;
      final res = await GeuSuratJalanService.checkin(
        _id,
        gps: '${fix.latitude},${fix.longitude}',
        fotoTidakJelas: _unclear,
      );
      if (!mounted) return;
      final max = res.maxDistanceM > 0 ? res.maxDistanceM : _maxDistanceM;
      setState(() => _maxDistanceM = max);
      final dist = res.distanceM;
      _snack(
        dist != null && dist > max
            ? 'Check-in tersimpan. Posisi $dist m dari titik supplier.'
            : 'Check-in tersimpan',
      );
      await widget.onChanged();
    });
  }

  Future<void> _skip() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lewati POO?'),
        content: Text(
          '${widget.detail.supplierName} keluar dari urutan. Setelah balik ke gudang, kepala gudang bisa memasukkannya lagi, lalu Start lagi.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lewati'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final wa = await _run<GeuWaEstimasi?>(() async {
      // GPS gagal tidak boleh membatalkan skip; server menerima gps kosong.
      var gps = '';
      try {
        final fix = await GpsService.getCurrentFix();
        gps = '${fix.latitude},${fix.longitude}';
      } catch (_) {}
      if (!mounted) return null;
      final res = await GeuSuratJalanService.skipPoo(_id, gps);
      if (!mounted) return res;
      _snack('POO dilewati, keluar dari urutan');
      await widget.onChanged();
      return res;
    });
    if (wa != null && mounted) {
      await showWaEstimasiDialog(context, wa, dari: 'Setelah melewati ${widget.detail.supplierName}');
    }
  }

  Future<void> _openPic() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _PicDialog(initialNama: widget.detail.picOutletNama ?? ''),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      await GeuSuratJalanService.submitPicOutlet(_id, nama: result.$1, phone: result.$2);
      if (!mounted) return;
      _snack('Nomor PIC outlet tersimpan');
      await widget.onChanged();
    });
  }

  Future<void> _openWa(String phone) async {
    final ok = await WaFormat.launchWhatsApp(
      phone: phone,
      message: 'Halo PIC ${widget.detail.supplierName}, saya driver GEU One Link terkait Surat Jalan ${widget.suratJalanKode}.',
    );
    if (!ok && mounted) _snack('WhatsApp tidak bisa dibuka');
  }

  void _preview(String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url))),
    );
  }

  String? _jam(String? at) => at != null && at.length >= 16 ? at.substring(11, 16) : null;

  Widget _badge(String text, Color color, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
          Text(text, style: AppTextStyles.caption.copyWith(color: color, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _photosSection() {
    if (_woLoading) {
      return Text('Memuat foto WO...', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary));
    }
    if (_woError != null) {
      return Row(
        children: [
          Expanded(
            child: Text(_woError!, style: AppTextStyles.caption.copyWith(color: AppColors.error)),
          ),
          TextButton(onPressed: _loadWo, child: const Text('Coba lagi')),
        ],
      );
    }
    final urls = _urls;
    if (urls.isEmpty) {
      return Text('Belum ada foto lokasi.', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary));
    }
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => InkWell(
          onTap: () => _preview(urls[i]),
          borderRadius: BorderRadius.circular(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              urls[i],
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 56,
                height: 56,
                color: AppColors.backgroundGrey,
                child: const Icon(Icons.broken_image_outlined, color: AppColors.grey),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final hasWoPhoto = _wo?.hasAny ?? false;
    final needBukti = (!hasWoPhoto || _unclear) && d.buktiLokasiCount == 0;
    final woReady = !_woLoading && _woError == null;
    final canCheckin = widget.canAct && d.canCheckin && woReady;
    final jam = _jam(d.checkinAt);
    final dist = d.checkinDistanceM;
    final hasPicPhone = (d.picOutletPhone ?? '').isNotEmpty;
    final picNama = d.picOutletNama ?? '';
    final accent = AppColors.primaryGreen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 24),
        Row(
          children: [
            Icon(Icons.login, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                d.urutan != null ? 'Check-in · POO ke-${d.urutan}' : 'Check-in',
                style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            d.isCheckedIn
                ? _badge('Check-in${jam == null ? '' : ' $jam'}', AppColors.success, icon: Icons.check)
                : _badge('Belum check-in', AppColors.textSecondary),
          ],
        ),
        const SizedBox(height: 10),
        _photosSection(),
        if (d.isCheckedIn && dist != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.place_outlined, size: 16, color: accent),
              const SizedBox(width: 6),
              Text('Jarak $dist m', style: AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              dist > _maxDistanceM
                  ? _badge('Lebih dari $_maxDistanceM m', AppColors.accentOrange, icon: Icons.warning_amber_rounded)
                  : _badge('Dalam radius', AppColors.success, icon: Icons.check),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (!d.isStarted && d.isActivePoo)
          Text(
            'Belum Start. Buka Rute Penjemputan di beranda lalu Start sebelum check-in.',
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
          )
        else if (canCheckin && needBukti)
          Text(
            '${_unclear ? 'Foto WO dinilai tidak jelas.' : 'Foto WO tidak ada.'} Upload foto lokasi dulu sebelum check-in.',
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.accentOrange),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'PIC Outlet${picNama.isNotEmpty ? ': $picNama' : ''}',
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (hasPicPhone)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _openWa(d.picOutletPhone!),
                style: OutlinedButton.styleFrom(minimumSize: _btnMinSize, shape: _btnShape),
                icon: const Icon(Icons.chat_rounded, size: 16),
                label: Text(d.picOutletPhone!),
              )
            else
              Text('Nomor kosong', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
            if (d.picOutletPending)
              _badge('Menunggu approval', AppColors.accentOrange)
            else if (widget.canAct && d.isCheckedIn && d.isActivePoo)
              OutlinedButton.icon(
                onPressed: _busy ? null : _openPic,
                style: OutlinedButton.styleFrom(minimumSize: _btnMinSize, shape: _btnShape),
                icon: Icon(hasPicPhone ? Icons.phone_disabled : Icons.add, size: 16),
                label: Text(hasPicPhone ? 'Tidak bisa dihubungi' : 'Isi PIC'),
              ),
          ],
        ),
        if (widget.canAct && (canCheckin || d.canSkip)) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canCheckin && needBukti)
                FilledButton.icon(
                  onPressed: _busy ? null : _uploadBukti,
                  style: FilledButton.styleFrom(minimumSize: _btnMinSize, shape: _btnShape),
                  icon: const Icon(Icons.camera_alt_outlined, size: 16),
                  label: const Text('Upload Foto Lokasi'),
                ),
              if (canCheckin && !needBukti)
                FilledButton.icon(
                  onPressed: _busy ? null : _checkin,
                  style: FilledButton.styleFrom(minimumSize: _btnMinSize, shape: _btnShape),
                  icon: const Icon(Icons.my_location, size: 16),
                  label: const Text('Check-in'),
                ),
              if (canCheckin && !needBukti && hasWoPhoto && !_unclear && d.buktiLokasiCount == 0)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => setState(() => _unclear = true),
                  style: OutlinedButton.styleFrom(minimumSize: _btnMinSize, shape: _btnShape),
                  icon: const Icon(Icons.image_not_supported_outlined, size: 16),
                  label: const Text('Foto tidak jelas'),
                ),
              if (d.canSkip)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _skip,
                  style: OutlinedButton.styleFrom(
                    minimumSize: _btnMinSize,
                    shape: _btnShape,
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                  icon: const Icon(Icons.skip_next, size: 16),
                  label: const Text('Lewati POO'),
                ),
            ],
          ),
        ],
        if (_busy) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 2, color: AppColors.primaryGreen),
        ],
      ],
    );
  }
}

// Controller dimiliki dialog ini, jadi dispose terjadi setelah dialog selesai animasi keluar.
class _PicDialog extends StatefulWidget {
  const _PicDialog({required this.initialNama});

  final String initialNama;

  @override
  State<_PicDialog> createState() => _PicDialogState();
}

class _PicDialogState extends State<_PicDialog> {
  late final _nama = TextEditingController(text: widget.initialNama);
  final _phone = TextEditingController();

  @override
  void dispose() {
    _nama.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nama = _nama.text.trim();
    final phone = _phone.text.trim();
    final digits = WaFormat.formatTo62(phone).length;
    final phoneValid = digits >= 9 && digits <= 15;

    return AlertDialog(
      scrollable: true,
      title: const Text('PIC Outlet'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Diisi kalau nomor kosong atau tidak bisa dihubungi. Nomor langsung dipakai, simpan ke master supplier menunggu approval.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nama,
            decoration: const InputDecoration(labelText: 'Nama PIC'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Nomor PIC',
              errorText: phone.isNotEmpty && !phoneValid ? '9-15 digit angka' : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: nama.isNotEmpty && phoneValid ? () => Navigator.pop(context, (nama, phone)) : null,
          child: const Text('Ajukan'),
        ),
      ],
    );
  }
}
