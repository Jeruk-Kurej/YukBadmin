import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/yb_widgets.dart';
import '../../auth/guest_gate.dart';
import '../../club/data/club_models.dart' show Membership;
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/pages/manage_widgets.dart'
    show FieldError, confirmDestructive;
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart' show Pb;
import '../state/moderation_providers.dart';
import 'moderation_sheet.dart';

/// "Laporkan PB" di bagian bawah Detail PB. Tidak tampil untuk pengurusnya.
class ReportPbRow extends ConsumerWidget {
  const ReportPbRow(this.pb, {super.key});

  final Pb pb;

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    if (!await requireLogin(context, 'melaporkan PB')) return;
    if (!context.mounted) return;
    final desk = ref.read(moderationDeskProvider);
    final messenger = ScaffoldMessenger.of(context);
    final sent = await showModerationSheet(
      context,
      title: 'Laporkan ${pb.name}',
      message: 'Hanya admin YukBadmin yang membacanya.',
      reasons: true,
      label: 'Ceritakan',
      hint: 'Misal: sudah ke lapangannya, PB ini tidak ada.',
      action: 'Kirim laporan',
      onSend: (reason, text) => desk.reportPb(pb.id, reason!, text),
    );
    if (sent) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Laporan terkirim. Terima kasih!')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(myPbsProvider).any((p) => p.id == pb.id)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: YbGroup(
        children: [
          YbListRow(
            icon: Icons.outlined_flag_rounded,
            title: 'Laporkan PB',
            subtitle: 'Kalau ada yang tidak beres.',
            onTap: () => _report(context, ref),
          ),
        ],
      ),
    );
  }
}

/// "Keluar dari PB" untuk member. Pengurus berhenti dulu lewat halaman
/// Pengurus PB, jadi barisnya tidak tampil untuk mereka.
class LeavePbRow extends ConsumerStatefulWidget {
  const LeavePbRow({super.key, required this.pb, required this.membership});

  final Pb pb;
  final Membership membership;

  @override
  ConsumerState<LeavePbRow> createState() => _LeavePbRowState();
}

class _LeavePbRowState extends ConsumerState<LeavePbRow> {
  bool _busy = false;
  String? _error;

  Future<void> _leave() async {
    final Pb(:id, :name) = widget.pb;
    final blocker = leaveBlocker(
      widget.membership.events,
      widget.membership.memberId,
      ref.read(nowProvider)(),
    );
    setState(() => _error = blocker);
    if (blocker != null) return;
    final ok = await confirmDestructive(
      context,
      title: 'Keluar dari $name?',
      message:
          'Jadwal dan riwayatmu di PB ini hilang dari app. '
          'Kamu bisa minta gabung lagi nanti.',
      confirmLabel: 'Keluar',
    );
    if (!ok || !mounted) return;
    // Halaman ini kosong begitu keanggotaannya hilang.
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(moderationDeskProvider).leavePb(id);
      router.go('/pb-ku');
      messenger.showSnackBar(
        SnackBar(content: Text('Kamu sudah keluar dari $name.')),
      );
    } on RequestFailure catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(myPbsProvider).any((p) => p.id == widget.pb.id)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbGroup(
            children: [
              YbListRow(
                icon: Icons.logout_rounded,
                title: 'Keluar dari PB',
                onTap: _busy ? null : _leave,
                trailing: _busy ? const YbLoading(radius: 10) : null,
              ),
            ],
          ),
          if (_error case final error?) FieldError(error),
        ],
      ),
    );
  }
}

/// Kabar untuk member dan pengunjung kalau PB-nya sedang tertutup.
String? closedPbText(Pb pb) => pb.isOpen
    ? null
    : pb.deleteAt != null
    ? 'PB ini sedang dihapus pemiliknya.'
    : 'PB ini sedang dinonaktifkan admin.';
