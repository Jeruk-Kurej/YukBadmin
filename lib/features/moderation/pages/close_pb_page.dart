import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/pages/managers_page.dart' show HandOverPb;
import '../../manage/state/manage_providers.dart';
import '../../pb/pages/pb_avatar.dart';
import '../../pb_plus/pb_plus_providers.dart' show pbPlusStatusProvider;
import '../data/moderation.dart';
import '../state/moderation_providers.dart';
import 'close_page.dart';

/// Hapus PB, khusus pemiliknya.
class ClosePbPage extends ConsumerWidget {
  const ClosePbPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final pb = state.pb;
    if (pb == null) return const Scaffold();
    final now = ref.watch(nowProvider)();
    final plus = ref.watch(pbPlusStatusProvider).value;
    final dues = state.events.fold(0, (sum, e) => sum + e.dues.length);
    final blocked = owesRefunds(state.events);
    return ClosePage(
      title: 'Hapus PB',
      name: pb.name,
      place: '${pb.venue}, ${pb.district}',
      avatar: PbAvatar(name: pb.name, pb: pb, size: 48),
      numbers: [
        ('${state.members.length}', 'Member'),
        ('${state.events.length}', 'Sesi'),
        ('$dues', 'Catatan iuran'),
      ],
      before: [
        if (blocked)
          YbCard(
            highlight: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Kembalikan uang member dulu',
                  style: YbText.display(size: 17),
                ),
                const SizedBox(height: 6),
                Text(
                  'PB bisa dihapus setelah semuanya selesai.',
                  style: YbText.body(size: 14, color: YbColors.muted),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => context.push('/kelola/pembatalan'),
                  child: const Text('Buka pengembalian'),
                ),
              ],
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbSectionTitle('Cuma mau berhenti?'),
            const SizedBox(height: 10),
            HandOverPb(pb),
          ],
        ),
      ],
      now: 'Hilang dari Cari PB. Semua member dikabari.',
      until: now.add(closingGrace),
      gone: [
        (Icons.badge_outlined, 'Profil dan foto PB'),
        (Icons.groups_outlined, 'Daftar member dan pengurus'),
        (Icons.event_outlined, 'Jadwal dan kehadiran'),
        (Icons.payments_outlined, 'Catatan iuran dan kas'),
        if (plus case final p? when p.plus)
          (
            Icons.workspace_premium_outlined,
            p.planUntil == null
                ? 'Sisa PB Plus, uangnya tidak kembali'
                : 'PB Plus sampai ${formatLongDate(p.planUntil!)}, '
                      'uangnya tidak kembali',
          ),
      ],
      kept: const [
        (Icons.person_outline_rounded, 'Akunmu dan akun semua member'),
      ],
      nameLabel: 'Nama PB',
      blocked: blocked,
      onClose: () async {
        // Halaman ini tertutup begitu PB-nya masuk masa batal.
        final router = GoRouter.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final at = await ref.read(moderationDeskProvider).closePb(pb.id);
        router.go('/kelola/beranda');
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${pb.name} terhapus ${formatLongDate(at)}. Sampai saat itu '
              'masih bisa dibatalkan.',
            ),
          ),
        );
      },
    );
  }
}
