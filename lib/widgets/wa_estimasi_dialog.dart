import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/geu/surat_jalan_models.dart';

Future<void> showWaEstimasiDialog(
  BuildContext context,
  GeuWaEstimasi wa, {
  required String dari,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final phoneLabel = wa.phone.isEmpty ? '-' : wa.phone;
      final sourceLabel = switch (wa.phoneSource) {
        'pic_outlet' => ' (PIC Outlet)',
        'supplier' => ' (master supplier)',
        _ => '',
      };
      final osrm = wa.osrmMinutes;

      Future<void> bukaWa() async {
        final navigator = Navigator.of(ctx);
        final messenger = ScaffoldMessenger.of(context);
        bool ok = false;
        try {
          ok = await launchUrl(
            Uri.parse(wa.waUrl!),
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          ok = false;
        }
        if (ok) {
          if (navigator.mounted) navigator.pop();
        } else {
          messenger.showSnackBar(
            const SnackBar(content: Text('Tidak bisa membuka WhatsApp')),
          );
        }
      }

      return AlertDialog(
        backgroundColor: AppColors.white,
        title: Text(
          'Kirim Estimasi WA',
          style: AppTextStyles.h6.copyWith(
            color: AppColors.primaryGreen,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$dari ke POO ke-${wa.urutan ?? '-'}',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              _row('Tujuan', wa.supplierName),
              _row('Nomor', '$phoneLabel$sourceLabel'),
              if (osrm != null)
                _row(
                  'Estimasi',
                  '${wa.straightLine ? 'Garis lurus' : 'OSRM'} $osrm mnt + berhenti ${wa.stopMinutes} mnt',
                ),
              if (wa.message.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundGrey,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(wa.message, style: AppTextStyles.bodyMedium),
                ),
              ],
              if (wa.note != null) ...[
                const SizedBox(height: 10),
                Text(
                  wa.note!,
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 44),
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Nanti'),
          ),
          ElevatedButton.icon(
            onPressed: wa.waUrl == null ? null : bukaWa,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: AppColors.white,
            ),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('Buka WhatsApp'),
          ),
        ],
      );
    },
  );
}

Widget _row(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
