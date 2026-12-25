import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/data/manage_models.dart' show SessionEvent, formatLongDate;
import '../data/moderation.dart';
import '../state/moderation_providers.dart';
import 'moderation_sheet.dart';

/// "1 Januari 2027, 14.30"
String formatMoment(DateTime t) =>
    '${formatLongDate(t)}, ${SessionEvent.hmOf(t)}';

typedef DataRowText = (IconData, String);

/// Yang ikut terhapus di atas, yang tetap ada di bawah, dengan net di
/// antaranya. Dipakai Hapus akun, Hapus PB, dan Hapus toko.
class GoneAndKept extends StatelessWidget {
  const GoneAndKept({
    super.key,
    required this.gone,
    required this.kept,
    this.keptTitle = 'Tetap ada',
  });

  final List<DataRowText> gone;
  final List<DataRowText> kept;
  final String keptTitle;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _part('Ikut terhapus', gone),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: YbDepth.popEdge, width: 1.5),
            ),
          ),
          child: SizedBox(
            height: 14,
            child: YbNetPattern(
              color: YbDepth.popEdge.withValues(alpha: 0.35),
              cell: 7,
            ),
          ),
        ),
        _part(keptTitle, kept),
      ],
    ),
  );

  Widget _part(String title, List<DataRowText> rows) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: YbText.display(size: 17)),
        ),
        for (final (icon, text) in rows)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 21, color: YbColors.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: YbText.body())),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Kartu peringatan: judul berikon, lalu isi.
class _WarningCard extends StatelessWidget {
  const _WarningCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => YbCard(
    edgeColor: YbColors.error,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: YbColors.error, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: YbText.display(size: 17)),
              ),
            ),
          ],
        ),
        ...children,
      ],
    ),
  );
}

Widget _note(String text) => Padding(
  padding: const EdgeInsets.only(top: 6),
  child: Text(text, style: YbText.body(size: 14, color: YbColors.muted)),
);

/// PB atau toko yang sedang dihapus: kapan hilangnya, dan tombol batal untuk
/// pemiliknya.
class ClosingCard extends ConsumerStatefulWidget {
  const ClosingCard({
    super.key,
    required this.what,
    required this.deleteAt,
    this.message,
    this.onCancel,
  });

  /// "PB ini" atau "Toko ini".
  final String what;
  final DateTime deleteAt;
  final String? message;

  /// Null untuk yang bukan pemiliknya.
  final Future<void> Function()? onCancel;

  @override
  ConsumerState<ClosingCard> createState() => _ClosingCardState();
}

class _ClosingCardState extends ConsumerState<ClosingCard> {
  bool _busy = false;

  Future<void> _cancel() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.onCancel!();
      messenger.showSnackBar(
        SnackBar(content: Text('${widget.what} tidak jadi dihapus.')),
      );
    } on RequestFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _WarningCard(
    icon: Icons.hourglass_bottom_rounded,
    title: '${widget.what} akan dihapus',
    children: [
      _note('Terhapus permanen ${formatMoment(widget.deleteAt)}.'),
      if (widget.message case final message?) _note(message),
      if (widget.onCancel != null) ...[
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _cancel,
          child: const Text('Batalkan penghapusan'),
        ),
      ],
    ],
  );
}

/// PB atau toko yang dinonaktifkan admin: alasannya, akibatnya, dan cara
/// memintanya aktif lagi.
class SuspendedCard extends ConsumerWidget {
  const SuspendedCard({
    super.key,
    required this.target,
    required this.id,
    required this.onFix,
  });

  final ModerationTarget target;
  final String id;

  /// Membuka profil yang perlu diperbaiki.
  final VoidCallback onFix;

  bool get _pb => target == ModerationTarget.pb;

  Future<void> _appeal(BuildContext context, WidgetRef ref) async {
    final desk = ref.read(moderationDeskProvider);
    final messenger = ScaffoldMessenger.of(context);
    final sent = await showModerationSheet(
      context,
      title: 'Ajukan tinjau ulang',
      message: 'Admin YukBadmin membacanya. Jawabannya masuk ke notifikasi.',
      label: 'Penjelasanmu',
      hint: _pb
          ? 'Misal: nama PB sudah kami ganti.'
          : 'Misal: foto produknya sudah kami ganti.',
      maxLength: 500,
      action: 'Kirim',
      onSend: (_, text) => desk.appeal(target, id, text!),
    );
    if (sent) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Terkirim. Tunggu jawaban admin.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(moderationProvider((target, id)));
    final m = async.value;
    final what = _pb ? 'PB ini' : 'Toko ini';
    return _WarningCard(
      icon: Icons.block_rounded,
      title: '$what dinonaktifkan',
      children: [
        _note(
          _pb
              ? 'Tidak tampil di Cari PB dan tidak bisa menerima member baru. '
                    'Member tetap bisa melihat iurannya.'
              : 'Produkmu tidak tampil ke pemain.',
        ),
        if (m == null) ...[
          const SizedBox(height: 12),
          if (loadFailed(async) || async.hasValue)
            OutlinedButton(
              onPressed: () => ref.invalidate(moderationProvider),
              child: const Text('Muat alasannya'),
            )
          else
            const Center(child: YbLoading()),
        ] else ...[
          const SizedBox(height: 12),
          YbFacts([
            (label: 'Alasan', value: m.reason.label, action: null),
            if (m.note case final note?)
              (label: 'Catatan', value: note, action: null),
            (label: 'Sejak', value: formatMoment(m.at), action: null),
            if (m.appeal case final appeal?)
              (label: 'Penjelasanmu', value: appeal, action: null),
            if (m.answer case final answer?)
              (label: 'Jawaban admin', value: answer, action: null),
          ]),
          const SizedBox(height: 14),
          if (m.waiting)
            YbStatusText(
              'Menunggu jawaban admin sejak ${formatMoment(m.appealAt!)}',
              tone: YbTagTone.warning,
              size: 14,
            )
          else
            FilledButton(
              onPressed: () => _appeal(context, ref),
              child: const Text('Ajukan tinjau ulang'),
            ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onFix,
            child: Text(_pb ? 'Perbaiki profil PB' : 'Perbaiki profil toko'),
          ),
        ],
      ],
    );
  }
}
