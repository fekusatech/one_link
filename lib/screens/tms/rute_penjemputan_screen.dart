import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_text_styles.dart';
import '../../models/geu/surat_jalan_models.dart';
import '../../models/surat_jalan.dart';
import '../../services/geu/gps_service.dart';
import '../../services/geu/surat_jalan_service.dart';
import '../../widgets/wa_estimasi_dialog.dart';
import '../surat_jalan_detail_screen.dart';

class RutePenjemputanScreen extends StatefulWidget {
  const RutePenjemputanScreen({super.key});

  @override
  State<RutePenjemputanScreen> createState() => _RutePenjemputanScreenState();
}

class _RutePenjemputanScreenState extends State<RutePenjemputanScreen> {
  GeuRuteResponse? _data;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Kalau refresh gagal saat data sudah tampil, data lama tetap dipertahankan.
  Future<void> _load() async {
    try {
      final res = await GeuSuratJalanService.fetchRute();
      if (!mounted) return;
      setState(() {
        _data = res;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_data == null) {
        setState(() => _error = _msg(e));
      } else {
        _snack(_msg(e));
      }
    }
  }

  String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Satu aksi jalan sekaligus: tombol dinonaktifkan selama _busy, sehingga tap ganda tidak mengirim dua kali.
  Future<void> _guard(Future<void> Function() body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await body();
    } catch (e) {
      _snack(_msg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required Widget content,
    required String okLabel,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        title: Text(
          title,
          style: AppTextStyles.h6.copyWith(
            color: AppColors.primaryGreen,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(child: content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 44),
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(64, 44),
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: AppColors.white,
            ),
            child: Text(okLabel),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _start(GeuRuteGudang g) async {
    if (_busy) return;
    final pending = g.ordered.where((i) => i.isActive && i.startedAt == null).toList();
    final drivers = pending
        .map((i) => i.driverName)
        .whereType<String>()
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();
    final confirmed = await _confirm(
      title: 'Mulai perjalanan?',
      okLabel: 'Start',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Start berlaku untuk semua ${pending.length} POO gudang ini hari ini, '
            'termasuk POO milik driver lain. Urutan tidak bisa diubah setelah Start.',
            style: AppTextStyles.bodyMedium,
          ),
          if (drivers.length > 1) ...[
            const SizedBox(height: 12),
            Text(
              'POO ini milik lebih dari satu driver:',
              style: AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w600),
            ),
            for (final name in drivers)
              Text('- $name', style: AppTextStyles.bodySmall),
          ],
        ],
      ),
    );
    if (!confirmed || !mounted) return;

    await _guard(() async {
      final gps = await _currentGps();
      final wa = await GeuSuratJalanService.startRute(g.gudangId, gps);
      if (!mounted) return;
      _snack('Perjalanan dimulai');
      await _load();
      if (wa != null && mounted) {
        await showWaEstimasiDialog(context, wa, dari: 'Start dari gudang');
      }
    });
  }

  // Server memakai posisi gudang kalau GPS kosong.
  Future<String> _currentGps() async {
    try {
      final fix = await GpsService.getCurrentFix(timeout: const Duration(seconds: 8));
      return '${fix.latitude},${fix.longitude}';
    } catch (_) {
      return '';
    }
  }

  Future<void> _cancelStart(GeuRuteGudang g) async {
    if (_busy) return;
    final confirmed = await _confirm(
      title: 'Batalkan start?',
      okLabel: 'Batalkan Start',
      content: Text(
        'Start rute gudang ini akan dibatalkan.',
        style: AppTextStyles.bodyMedium,
      ),
    );
    if (!confirmed || !mounted) return;

    await _guard(() async {
      await GeuSuratJalanService.cancelStartRute(g.gudangId);
      if (!mounted) return;
      _snack('Start dibatalkan');
      await _load();
    });
  }

  Future<void> _openSj(GeuRutePoo p) async {
    if (_busy) return;
    SuratJalan? sj;
    await _guard(() async {
      sj = await GeuSuratJalanService.getById(p.suratJalanId);
    });
    if (sj == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SuratJalanDetailScreen(suratJalan: sj!)),
    );
    if (mounted) await _load();
  }

  String? _hm(String? s) => (s == null || s.length < 16) ? null : s.substring(11, 16);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        title: Text(
          'Rute Penjemputan',
          style: AppTextStyles.h5.copyWith(
            color: AppColors.primaryGreen,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.primaryGreen),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final data = _data;
    if (data == null) {
      if (_error == null) {
        return const Center(
          child: CircularProgressIndicator(color: AppColors.primaryGreen),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() => _error = null);
                  _load();
                },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(120, 44),
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: AppColors.white,
                ),
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primaryGreen,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_busy) ...[
            const LinearProgressIndicator(color: AppColors.primaryGreen),
            const SizedBox(height: 12),
          ],
          if (data.gudang.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Tidak ada rute penjemputan hari ini',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
              ),
            )
          else
            for (final g in data.gudang) ...[
              _buildGudangCard(g),
              const SizedBox(height: 16),
            ],
        ],
      ),
    );
  }

  Widget _buildGudangCard(GeuRuteGudang g) {
    final ordered = g.ordered;
    final done = ordered.where((i) => i.status == 'done').length;
    final hasStarted = ordered.any((i) => i.startedAt != null || i.status == 'done');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderColor.withOpacity(0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  g.gudangName,
                  style: AppTextStyles.bodyLarge.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              if (g.onTrip) ...[
                const SizedBox(width: 8),
                _badge('Dalam perjalanan', AppColors.accentOrange),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$done/${ordered.length} selesai',
            style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          ..._warnings(g),
          if (g.canDrive && !g.onTrip) ...[
            ElevatedButton.icon(
              onPressed: (g.canStart && !_busy) ? () => _start(g) : null,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: AppColors.white,
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(hasStarted ? 'Start Lagi' : 'Start'),
            ),
            const SizedBox(height: 12),
          ],
          if (g.canCancelStart) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _cancelStart(g),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
              ),
              icon: const Icon(Icons.undo_rounded),
              label: const Text('Batalkan Start'),
            ),
            const SizedBox(height: 12),
          ],
          if (ordered.isNotEmpty)
            for (var i = 0; i < ordered.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.borderColor),
              _buildPooRow(ordered[i]),
            ],
        ],
      ),
    );
  }

  List<Widget> _warnings(GeuRuteGudang g) {
    final unordered = g.unordered;
    final noGps = g.noGps;
    final messages = <String>[
      if (unordered.isNotEmpty)
        '${unordered.length} POO belum diurutkan. Start bisa setelah kepala gudang selesai mengurutkan.',
      if (g.ordered.isEmpty) 'Belum ada POO yang diurutkan',
    ];
    return [
      for (final m in messages) _warningBox(m),
      for (final p in noGps)
        _warningBox('${p.supplierName ?? '-'} belum punya titik GPS, hubungi CRO/RO'),
      if (messages.isNotEmpty || noGps.isNotEmpty) const SizedBox(height: 12),
    ];
  }

  Widget _warningBox(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: AppTextStyles.bodySmall),
    );
  }

  Widget _buildPooRow(GeuRutePoo p) {
    final times = [
      if (_hm(p.startedAt) != null) 'Start ${_hm(p.startedAt)}',
      if (_hm(p.checkinAt) != null) 'Check-in ${_hm(p.checkinAt)}',
      if (_hm(p.checkoutAt) != null) 'Check-out ${_hm(p.checkoutAt)}',
    ];
    final alamat = p.alamat;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openSj(p),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${p.urutan ?? '-'}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.supplierName ?? '-',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (alamat != null && alamat.isNotEmpty)
                      Text(
                        alamat,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                      ),
                    Text(
                      '${p.driverName ?? '-'} · ${p.fleetPlat ?? '-'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _statusBadge(p.status),
                        if (times.isNotEmpty)
                          Text(
                            times.join(' · '),
                            style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 4, top: 4),
                child: Icon(Icons.chevron_right, color: AppColors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(String status) {
    final (label, color) = switch (status) {
      'progress' => ('Belum', AppColors.grey),
      'pickup' => ('Pickup', AppColors.info),
      'done' => ('Selesai', AppColors.success),
      'cancel' => ('Dibatalkan', AppColors.error),
      _ => (status, AppColors.grey),
    };
    return _badge(label, color);
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
