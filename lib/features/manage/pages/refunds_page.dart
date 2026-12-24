import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show dayNames;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart';

/// K24 Pembatalan dan pengembalian: member yang batal setelah bayar.
/// Pengurus mentransfer balik di luar app, lalu menandainya di sini.
class RefundsPage extends ConsumerStatefulWidget {
  const RefundsPage({super.key});

  @override
  ConsumerState<RefundsPage> createState() => _RefundsPageState();
}

class _RefundsPageState extends ConsumerState<RefundsPage> {
  static const _pageSize = 10;

  /// Halaman tiap bagian. Disimpan di sini, bukan di bagiannya, supaya tidak
  /// kembali ke awal saat bagian itu tergulir jauh.
  final _pages = <RefundStatus, int>{};

  static String _when(DateTime t) =>
      '${dayNames[t.weekday]}, ${t.day} ${monthNames[t.month - 1].substring(0, 3)} '
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final notifier = ref.read(manageProvider.notifier);
    final all = state.refunds;

    List<(SessionEvent, String, Due)> by(RefundStatus s) =>
        all.where((r) => r.$3.refund!.status == s).toList();

    String name(String id) => state.memberById(id)?.name ?? 'Member';
    String initials(String id) => state.memberById(id)?.initials ?? '?';

    String title((SessionEvent, String, Due) r) =>
        '${name(r.$2)} · ${formatRupiah(r.$3.moneyIn)}';

    String cancelLine((SessionEvent, String, Due) r) {
      final refund = r.$3.refund!;
      final days = r.$1.start.difference(refund.cancelledAt).inDays;
      final base = 'Batal ${_when(refund.cancelledAt)}';
      if (refund.requested && refund.status == RefundStatus.perlu) {
        return 'Pengajuan disetujui · alasan: ${refund.reason?.toLowerCase() ?? '-'}';
      }
      if (refund.requested && refund.status == RefundStatus.diajukan) {
        return '$base · alasan: ${refund.reason?.toLowerCase() ?? '-'}';
      }
      if (refund.status == RefundStatus.selesai && refund.doneAt != null) {
        final d = refund.doneAt!;
        return 'Dikembalikan ${dayNames[d.weekday]}, ${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
      }
      if (refund.status == RefundStatus.tidakKembali) {
        return refund.rejected
            ? '$base · pengajuan ditolak'
            : '$base · tidak mengajukan';
      }
      return days >= 1 ? '$base ($days hari sebelum sesi)' : base;
    }

    void undo(String message, VoidCallback revert) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            // Tanpa ini, pesan bertombol tidak pernah hilang sendiri.
            persist: false,
            action: SnackBarAction(label: 'Batalkan', onPressed: revert),
          ),
        );
    }

    Widget section(
      String heading,
      RefundStatus status,
      Widget Function((SessionEvent, String, Due) r) actions,
    ) {
      final rows = by(status);
      if (rows.isEmpty) return const SizedBox.shrink();
      final pageCount = ybPageCount(rows.length, _pageSize);
      // Baris terakhir di halaman terakhir bisa pindah ke bagian lain.
      final page = (_pages[status] ?? 0).clamp(0, pageCount - 1);
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbSectionTitle(heading),
            const SizedBox(height: 10),
            for (final r in ybPageSlice(rows, page, _pageSize)) ...[
              YbGroup(
                children: [
                  YbListRow(
                    leading: YbAvatar(initials(r.$2), size: 40),
                    title: title(r),
                    subtitle: cancelLine(r),
                    trailing: switch (r.$3.refund!.status) {
                      RefundStatus.tidakKembali => const YbStatusText(
                        'Tidak kembali',
                        tone: YbTagTone.neutral,
                      ),
                      RefundStatus.selesai => const YbStatusText(
                        'Selesai',
                        tone: YbTagTone.success,
                      ),
                      _ => null,
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              actions(r),
              const SizedBox(height: 4),
            ],
            if (pageCount > 1) ...[
              const SizedBox(height: 10),
              Center(
                child: YbPager(
                  page: page,
                  pageCount: pageCount,
                  onChanged: (p) => setState(() => _pages[status] = p),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Pembatalan',
          bottom: Text('Transfer balik, lalu tandai.'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (all.isEmpty)
                const YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.undo_rounded,
                  title: 'Belum ada pembatalan',
                  message: 'Member yang batal ikut setelah membayar akan muncul di sini.',
                ),
              section(
                'Perlu dikembalikan',
                RefundStatus.perlu,
                (r) => OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    foregroundColor: YbColors.primary,
                    side: BorderSide(color: YbColors.primary),
                  ),
                  onPressed: () {
                    notifier.markRefunded(r.$1.id, r.$2);
                    undo(
                      'Pengembalian ke ${name(r.$2)} ditandai selesai',
                      () => notifier.setRefundStatus(
                        r.$1.id,
                        r.$2,
                        RefundStatus.perlu,
                      ),
                    );
                  },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Tandai sudah dikembalikan'),
                ),
              ),
              section(
                'Pengajuan pengembalian',
                RefundStatus.diajukan,
                (r) => Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final ok = await confirmDestructive(
                            context,
                            title: 'Tolak pengajuan ${name(r.$2)}?',
                            message:
                                'Uang ${formatRupiah(r.$3.moneyIn)} tidak dikembalikan. Member melihat pengajuannya ditolak.',
                            confirmLabel: 'Tolak',
                          );
                          if (ok) {
                            notifier.decideRefund(
                              r.$1.id,
                              r.$2,
                              approve: false,
                            );
                          }
                        },
                        child: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () {
                          notifier.decideRefund(r.$1.id, r.$2, approve: true);
                          undo(
                            'Pengajuan ${name(r.$2).split(' ').first} disetujui',
                            () => notifier.setRefundStatus(
                              r.$1.id,
                              r.$2,
                              RefundStatus.diajukan,
                            ),
                          );
                        },
                        child: const Text('Setujui'),
                      ),
                    ),
                  ],
                ),
              ),
              section(
                'Tidak dikembalikan',
                RefundStatus.tidakKembali,
                (_) => const SizedBox.shrink(),
              ),
              section(
                'Sudah dikembalikan',
                RefundStatus.selesai,
                (_) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
