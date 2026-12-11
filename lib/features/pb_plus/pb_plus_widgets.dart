import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_widgets.dart';
import '../competition/data/competition_models.dart' show shortDate;
import '../manage/pages/manage_widgets.dart' show YbAlertCard;
import '../manage/state/manage_providers.dart';
import 'pb_plus_models.dart';
import 'pb_plus_providers.dart';

/// Label kecil "PB Plus" di kartu dan halaman PB.
class PlusBadge extends StatelessWidget {
  const PlusBadge({super.key});

  @override
  Widget build(BuildContext context) =>
      const YbTag('PB Plus', tone: YbTagTone.accent, icon: Icons.bolt_rounded);
}

/// Pengingat kecil yang bisa ditutup, dengan tautan ke halaman Paket PB.
class PlusHint extends ConsumerWidget {
  const PlusHint({
    super.key,
    required this.closeKey,
    required this.icon,
    required this.title,
    required this.message,
    this.linkLabel = 'Lihat paket',
  });

  /// Kunci penutupan. Memuat bulan atau tanggal berakhir supaya pengingat
  /// muncul lagi saat keadaannya berubah.
  final String closeKey;
  final IconData icon;
  final String title;
  final String message;
  final String linkLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(plusHintsClosedProvider).contains(closeKey)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: YbColors.warningSoft,
        borderRadius: BorderRadius.circular(YbRadius.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 20, color: YbColors.warning),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => context.push('/kelola/paket'),
                      child: Text(linkLabel),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup pengingat',
                onPressed: () =>
                    ref.read(plusHintsClosedProvider.notifier).close(closeKey),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pengingat PB Plus di beranda pengurus: mendekati batas member aktif, atau
/// Plus yang hampir berakhir. Tidak menampilkan apa pun kalau tidak ada.
class PlusHints extends ConsumerWidget {
  const PlusHints({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pbPlusStatusProvider).value;
    if (status == null) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    if (status.blocked) {
      return const _AlwaysHint(
        title: 'Penerimaan member baru ditahan',
        message:
            'PB Gratis sudah melewati batas member aktif dan masa '
            'tenggangnya habis. Naik ke PB Plus untuk menerima member baru.',
      );
    }
    if (status.atLimit) {
      final until = status.graceUntil;
      return PlusHint(
        closeKey: 'batas|${now.year}-${now.month}',
        icon: Icons.groups_rounded,
        title: 'Batas ${status.memberLimit} member aktif tercapai',
        message: until == null
            ? 'Naik ke PB Plus supaya member baru tetap bisa bergabung.'
            : 'Member baru masih diterima sampai ${shortDate(until)}. '
                  'Setelah itu naik ke PB Plus untuk menerima member baru.',
      );
    }
    if (status.nearLimit) {
      return PlusHint(
        closeKey: 'dekat|${now.year}-${now.month}',
        icon: Icons.groups_rounded,
        title:
            '${status.activeMembers} dari ${status.memberLimit} member aktif',
        message:
            'PB Gratis menerima sampai ${status.memberLimit} member aktif. '
            'Lihat paket sebelum batasnya tercapai.',
      );
    }
    if (status.plus && status.endingSoon(now)) {
      final until = status.planUntil!;
      return PlusHint(
        closeKey: 'berakhir|${until.toIso8601String()}',
        icon: Icons.hourglass_bottom_rounded,
        title: 'PB Plus berakhir ${shortDate(until)}',
        message:
            'Perpanjang supaya laporan kas, rekap kehadiran, dan pengurus '
            'tambahan tetap tersedia.',
        linkLabel: 'Perpanjang',
      );
    }
    return const SizedBox.shrink();
  }
}

/// Pengingat yang tidak bisa ditutup karena menyangkut hal yang sedang
/// tertahan.
class _AlwaysHint extends StatelessWidget {
  const _AlwaysHint({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Material(
      color: YbColors.errorSoft,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.lock_outline, size: 20, color: YbColors.error),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => context.push('/kelola/paket'),
                    child: const Text('Lihat paket'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Memeriksa apakah PB boleh menerima member baru. Kalau ditahan, tampil
/// penjelasan dengan jalan ke halaman Paket PB dan hasilnya false. Kalau
/// status tidak terbaca (misalnya tanpa koneksi), tindakan tetap boleh:
/// server yang menjadi penjaga terakhir.
Future<bool> ensureCanAddMembers(BuildContext context, WidgetRef ref) async {
  PbPlusStatus? status;
  try {
    status = await ref.read(pbPlusStatusProvider.future);
  } on Object {
    return true;
  }
  if (status == null || !status.blocked || !context.mounted) return true;
  final limit = status.memberLimit;
  final open = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    builder: (context) => YbAlertCard(
      title: const Text('Member baru ditahan'),
      content: Text(
        'PB Gratis menerima sampai $limit member aktif, dan masa tenggang '
        'PB-mu sudah habis. Naik ke PB Plus untuk menerima member baru. '
        'Member yang sudah ada tetap bisa hadir seperti biasa.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Nanti', textAlign: TextAlign.center),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Lihat paket', textAlign: TextAlign.center),
        ),
      ],
    ),
  );
  if (open == true && context.mounted) context.push('/kelola/paket');
  return false;
}

/// Pratinjau fitur Plus untuk PB Gratis: contoh isi fitur dan jalan ke
/// halaman Paket PB, bukan layar kosong atau gembok.
class PlusPreview extends StatelessWidget {
  const PlusPreview({
    super.key,
    required this.title,
    required this.message,
    required this.example,
  });

  final String title;
  final String message;

  /// Contoh isi fitur, selalu ditandai sebagai contoh.
  final Widget example;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const PlusBadge(),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: YbText.display(size: 18))),
          ],
        ),
        const SizedBox(height: 8),
        Text(message, style: YbText.body(size: 14, color: YbColors.muted)),
        const SizedBox(height: 16),
        Text(
          'CONTOH TAMPILAN',
          style: YbText.body(
            size: 12,
            color: YbColors.muted,
            weight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(child: Opacity(opacity: 0.75, child: example)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => context.push('/kelola/paket'),
          child: const Text('Coba PB Plus'),
        ),
      ],
    );
  }
}
