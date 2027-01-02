import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_art.dart';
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
      '${formatFullDate(t)}, ${SessionEvent.hmOf(t)}';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final notifier = ref.read(manageProvider.notifier);
    final all = state.refunds;

    List<(SessionEvent, String, Due)> by(RefundStatus s) =>
        all.where((r) => r.$3.refund!.status == s).toList();

    String name(String id) => state.memberById(id)?.name ?? 'Member';
    String initials(String id) => state.memberById(id)?.initials ?? '?';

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
        return 'Dikembalikan ${formatFullDate(refund.doneAt!)}';
      }
      if (refund.status == RefundStatus.tidakKembali) {
        return refund.rejected
            ? '$base · pengajuan ditolak'
            : '$base · tidak mengajukan';
      }
      return days >= 1 ? '$base ($days hari sebelum sesi)' : base;
    }

    void undo(String message, VoidCallback revert) =>
        showYbUndo(ScaffoldMessenger.of(context), message, revert);

    Widget section(
      String heading,
      RefundStatus status,
      Widget? Function((SessionEvent, String, Due) r) actions,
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
            YbFlatList(
              children: [
                for (final r in ybPageSlice(rows, page, _pageSize))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            YbAvatar(initials(r.$2), size: 44),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name(r.$2),
                                    style: YbText.display(size: 16),
                                  ),
                                  Text(
                                    formatRupiah(r.$3.moneyIn),
                                    style: YbText.score(size: 22),
                                  ),
                                  Text(
                                    cancelLine(r),
                                    style: YbText.body(
                                      size: 13,
                                      color: YbColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        ?actions(r),
                      ],
                    ),
                  ),
              ],
            ),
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
        body: all.isEmpty
            ? const YbCourtEmpty(
                title: 'Belum ada pembatalan',
                message: 'Yang batal setelah bayar muncul di sini.',
                art: ManageArtwork(ManageArt.calendar),
              )
            : Builder(
                builder: (context) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    18,
                    20,
                    ybScrollBottom(context),
                  ),
                  children: [
                    section(
                      'Perlu dikembalikan',
                      RefundStatus.perlu,
                      (r) => Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: FilledButton(
                          style: YbButtons.blue,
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
                          child: const Text('Tandai sudah dikembalikan'),
                        ),
                      ),
                    ),
                    section(
                      'Pengajuan pengembalian',
                      RefundStatus.diajukan,
                      (r) => Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                style: YbButtons.danger,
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
                                style: YbButtons.blue,
                                onPressed: () {
                                  notifier.decideRefund(
                                    r.$1.id,
                                    r.$2,
                                    approve: true,
                                  );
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
                    ),
                    section(
                      'Tidak dikembalikan',
                      RefundStatus.tidakKembali,
                      (_) => null,
                    ),
                    section(
                      'Sudah dikembalikan',
                      RefundStatus.selesai,
                      (_) => null,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
