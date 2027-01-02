import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/manage_widgets.dart'
    show YbAlertCard, confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import '../widgets/competition_board.dart' show PromoTrack;
import 'competition_pages.dart' show PromoPayCard;
import '../../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../manage/data/manage_models.dart' show formatLongDate;

void _say(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

/// Membuat pengajuan baru dari lomba yang dibatalkan atau lewat batas bayar.
Future<void> resubmitCompetition(
  BuildContext context,
  WidgetRef ref,
  Competition c,
) async {
  try {
    final copy = Competition(
      id: '',
      title: c.title,
      organizer: c.organizer,
      city: c.city,
      venue: c.venue,
      startDate: c.startDate,
      endDate: c.endDate,
      registrationDeadline: c.registrationDeadline,
      categories: c.categories,
      entryFee: c.entryFee,
      contactWhatsapp: c.contactWhatsapp,
      registrationUrl: c.registrationUrl,
      status: CompetitionStatus.menungguTinjauan,
      createdBy: c.createdBy,
      createdAt: ref.read(nowProvider)(),
      posterPath: c.posterPath,
      latitude: c.latitude,
      longitude: c.longitude,
      mapsUrl: c.mapsUrl,
    );
    final saved = await ref.read(competitionsProvider.notifier).save(copy);
    if (context.mounted) context.pushReplacement('/info-lomba/${saved.id}');
  } on Object {
    if (context.mounted) {
      _say(context, 'Gagal mengajukan lagi. Periksa koneksi, lalu coba lagi.');
    }
  }
}

/// Bertanya dulu, lalu menghapus lomba. True kalau jadi terhapus. [mine] false
/// berarti admin yang menghapus lomba orang lain.
Future<bool> deleteCompetition(
  BuildContext context,
  WidgetRef ref,
  Competition c, {
  required bool mine,
}) async {
  final live = c.isPublic(ref.read(nowProvider)());
  final ok = await confirmDestructive(
    context,
    title: 'Hapus lomba?',
    message: [
      live
          ? '${c.title} langsung hilang dari Info lomba dan Beranda pemain.'
          : '${c.title} hilang dari riwayat.',
      if (live && c.promoted) 'Uang promosinya tidak kembali.',
      if (!mine) 'Penyelenggaranya juga tidak bisa melihatnya lagi.',
      'Ini tidak bisa dibatalkan.',
    ].join(' '),
    confirmLabel: 'Hapus',
  );
  if (!ok || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(competitionsProvider.notifier).delete(c.id);
    messenger.showSnackBar(
      SnackBar(content: Text('${c.title} sudah dihapus.')),
    );
    return true;
  } on Object {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Gagal menghapus. Periksa koneksi, lalu coba lagi.'),
      ),
    );
    return false;
  }
}

/// "Hapus lomba" di detail, dengan tanggal terhapus sendiri untuk riwayat.
class DeleteCompetitionRow extends ConsumerWidget {
  const DeleteCompetitionRow({
    super.key,
    required this.competition,
    required this.mine,
  });

  final Competition competition;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = competition.removeAt(ref.watch(nowProvider)());
    return YbGroup(
      children: [
        YbListRow(
          icon: YbDeleteButton.icon,
          iconTone: YbTagTone.error,
          title: 'Hapus lomba',
          subtitle: at == null
              ? 'Hilang untuk selamanya.'
              : 'Terhapus sendiri ${formatLongDate(at)}.',
          onTap: () async {
            final router = GoRouter.of(context);
            if (!await deleteCompetition(
              context,
              ref,
              competition,
              mine: mine,
            )) {
              return;
            }
            router.canPop() ? router.pop() : router.go('/info-lomba');
          },
        ),
      ],
    );
  }
}

/// Alasan tim menolak lomba, di kotak merah muda.
class RejectedReason extends StatelessWidget {
  const RejectedReason(this.note, {super.key});

  final String? note;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: YbColors.errorSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Alasannya',
          style: YbText.body(
            size: 13,
            weight: FontWeight.w600,
            color: YbColors.error,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          note?.trim().isNotEmpty ?? false
              ? note!.trim()
              : 'Tidak ditulis. Tanyakan lewat Bantuan.',
          style: YbText.body(size: 15),
        ),
      ],
    ),
  );
}

/// Status pengajuan lomba untuk penyelenggaranya, dengan aksi yang sesuai.
class OrganizerStatusCard extends ConsumerWidget {
  const OrganizerStatusCard({super.key, required this.competition});

  final Competition competition;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDestructive(
      context,
      title: 'Batalkan pengajuan?',
      message: 'Lomba tidak akan ditinjau atau ditayangkan. Kamu bisa mengajukannya lagi nanti.',
      confirmLabel: 'Batalkan pengajuan',
      cancelLabel: 'Tetap ajukan',
    );
    if (!ok) return;
    try {
      await ref.read(competitionsProvider.notifier).cancel(competition.id);
    } on Object {
      if (context.mounted) {
        _say(context, 'Gagal membatalkan. Periksa koneksi, lalu coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    Widget card(
      String title,
      String message,
      List<Widget> actions, {
      bool highlight = true,
      int? step,
    }) => YbCard(
      highlight: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: YbText.display(size: 17)),
          if (step != null) ...[
            const SizedBox(height: 10),
            PromoTrack(step: step),
          ],
          if (message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(message, style: YbText.body(size: 14, color: YbColors.muted)),
          ],
          if (actions.isNotEmpty) ...[const SizedBox(height: 14), ...actions],
        ],
      ),
    );
    final cancel = TextButton(
      onPressed: () => _cancel(context, ref),
      child: const Text('Batalkan pengajuan'),
    );

    if (c.isExpired(now)) {
      return card(
        'Batas bayar sudah lewat',
        'Tidak dibayar dalam 7 hari. Ajukan lagi untuk ditinjau ulang.',
        [
          FilledButton(
            onPressed: () => resubmitCompetition(context, ref, c),
            child: const Text('Ajukan lagi'),
          ),
        ],
      );
    }
    return switch (c.status) {
      CompetitionStatus.menungguTinjauan => card(
        'Sedang ditinjau',
        'Belum ada biaya. Kami kabari kalau sudah disetujui.',
        [
          OutlinedButton(
            onPressed: () => context.push('/info-lomba/${c.id}/ubah'),
            child: const Text('Ubah pengajuan'),
          ),
          cancel,
        ],
        highlight: false,
        step: promoStep(c, now),
      ),
      CompetitionStatus.ditolak => card('Pengajuan ditolak', '', [
        RejectedReason(c.reviewNote),
        const SizedBox(height: 14),
        FilledButton(
          style: YbButtons.blue,
          onPressed: () => context.push('/info-lomba/${c.id}/ubah'),
          child: const YbFitLabel('Perbaiki dan ajukan lagi'),
        ),
      ]),
      CompetitionStatus.menungguBayar => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PromoPayCard(competition: c),
          if (c.payDeadline() case final deadline?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Bayar sampai ${formatLongDate(deadline)}.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ),
          cancel,
        ],
      ),
      CompetitionStatus.dibatalkan => card(
        'Pengajuan dibatalkan',
        'Lomba ini tidak ditayangkan.',
        [
          OutlinedButton(
            onPressed: () => resubmitCompetition(context, ref, c),
            child: const Text('Ajukan lagi'),
          ),
        ],
      ),
      CompetitionStatus.diturunkan => card(
        'Diturunkan',
        'Lomba ini tidak tampil ke pemain. Hubungi kami lewat Bantuan di Akun.',
        const [],
        highlight: false,
      ),
      CompetitionStatus.tayang => const SizedBox.shrink(),
    };
  }
}

/// Kartu tinjauan untuk admin: setujui (penyelenggara lanjut bayar) atau
/// tolak dengan alasan.
class AdminReviewCard extends ConsumerStatefulWidget {
  const AdminReviewCard({super.key, required this.competition});

  final Competition competition;

  @override
  ConsumerState<AdminReviewCard> createState() => _AdminReviewCardState();
}

class _AdminReviewCardState extends ConsumerState<AdminReviewCard> {
  var _busy = false;

  Future<void> _decide(bool approve) async {
    String? reason;
    if (!approve) {
      reason = await askReason(
        context,
        title: 'Tolak pengajuan lomba?',
        hint: 'Misal: poster belum memuat tanggal dan lokasi.',
      );
      if (reason == null) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(competitionsProvider.notifier)
          .review(widget.competition.id, approve: approve, reason: reason);
      if (mounted) {
        _say(
          context,
          approve
              ? 'Disetujui. Penyelenggara bisa membayar promosi.'
              : 'Ditolak. Penyelenggara melihat alasannya.',
        );
      }
    } on Object {
      if (mounted) {
        _say(context, 'Gagal menyimpan. Periksa koneksi, lalu coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return YbCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tinjau pengajuan', style: YbText.display(size: 17)),
          const SizedBox(height: 6),
          Text(
            'Periksa poster, tanggal, dan kontak. Setelah disetujui, penyelenggara membayar promosi lalu lomba tayang.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _decide(false),
                  child: const Text('Tolak'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _decide(true),
                  child: const Text('Setujui'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog alasan penolakan. Null kalau dibatalkan.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String hint,
}) => showDialog<String>(
  context: context,
  // Sama dengan alert lain: di iOS hanya ditutup lewat tombolnya.
  barrierDismissible: !ybIos,
  builder: (context) => _ReasonDialog(title: title, hint: hint),
);

/// Memegang controller-nya sendiri supaya tidak dibuang saat dialog masih
/// beranimasi menutup.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DiscardGuard(
    dirty: _controller.text.trim().isNotEmpty,
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) => YbAlertCard(
    title: Text(widget.title),
    content: Semantics(
      label: widget.title,
      child: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        maxLength: 300,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: widget.hint, errorText: _error),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: YbColors.error),
        onPressed: () {
          final text = _controller.text.trim();
          if (text.isEmpty) {
            setState(() => _error = 'Tulis alasannya supaya bisa diperbaiki.');
            return;
          }
          Navigator.of(context).pop(text);
        },
        child: const Text('Tolak'),
      ),
    ],
  );
}
