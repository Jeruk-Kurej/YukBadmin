import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/pages/manage_widgets.dart' show confirmProceed;
import '../data/moderation.dart';
import '../state/moderation_providers.dart';
import 'moderation_sheet.dart';
import 'moderation_widgets.dart' show formatMoment;

/// Bagian admin di detail PB dan toko: nonaktifkan dengan alasan, baca
/// permintaan tinjau ulang, lalu aktifkan lagi atau jelaskan kenapa tetap
/// nonaktif.
class AdminModerationCard extends ConsumerStatefulWidget {
  const AdminModerationCard({
    super.key,
    required this.target,
    required this.id,
    required this.name,
    required this.suspended,
  });

  final ModerationTarget target;
  final String id;
  final String name;
  final bool suspended;

  @override
  ConsumerState<AdminModerationCard> createState() =>
      _AdminModerationCardState();
}

class _AdminModerationCardState extends ConsumerState<AdminModerationCard> {
  bool _busy = false;

  bool get _pb => widget.target == ModerationTarget.pb;

  /// "Pengurus" atau "Pemilik toko": yang membaca alasannya.
  String get _reader => _pb ? 'Pengurus' : 'Pemilik toko';

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _suspend() async {
    final desk = ref.read(moderationDeskProvider);
    final done = await showModerationSheet(
      context,
      title: 'Nonaktifkan ${widget.name}?',
      message: _pb
          ? 'Hilang dari Cari PB. Pengurus membaca alasannya.'
          : 'Produknya hilang dari Perlengkapan. Pemilik toko membaca '
                'alasannya.',
      reasons: true,
      destructive: true,
      label: 'Catatan untuk ${_reader.toLowerCase()}',
      hint: 'Misal: ganti nama yang menyinggung.',
      action: 'Nonaktifkan',
      onSend: (reason, note) =>
          desk.suspend(widget.target, widget.id, reason!, note),
    );
    if (done && mounted) _say('${widget.name} dinonaktifkan.');
  }

  Future<void> _restore() async {
    final ok = await confirmProceed(
      context,
      title: 'Aktifkan ${widget.name} lagi?',
      message: '$_reader dikabari lewat notifikasi.',
      confirmLabel: 'Aktifkan',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(moderationDeskProvider).restore(widget.target, widget.id);
      if (mounted) _say('${widget.name} aktif lagi.');
    } on RequestFailure catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    final desk = ref.read(moderationDeskProvider);
    final done = await showModerationSheet(
      context,
      title: 'Tetap nonaktif',
      message: '$_reader membaca jawabanmu di notifikasi.',
      label: 'Jawabanmu',
      hint: 'Misal: fotonya masih belum diganti.',
      action: 'Kirim jawaban',
      onSend: (_, text) => desk.declineAppeal(widget.target, widget.id, text!),
    );
    if (done && mounted) _say('Jawaban terkirim.');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.suspended) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: YbColors.error,
          side: BorderSide(color: YbColors.error),
        ),
        onPressed: _suspend,
        icon: const Icon(Icons.block_rounded, size: 20),
        label: Text(_pb ? 'Nonaktifkan PB' : 'Nonaktifkan toko'),
      );
    }
    final async = ref.watch(moderationProvider((widget.target, widget.id)));
    final m = async.value;
    final waiting = m?.waiting ?? false;
    return YbCard(
      highlight: waiting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            waiting ? 'Minta ditinjau ulang' : 'Sedang nonaktif',
            style: YbText.display(size: 17),
          ),
          const SizedBox(height: 8),
          if (m != null)
            YbFacts([
              (label: 'Alasan', value: m.reason.label, action: null),
              if (m.note case final note?)
                (label: 'Catatan', value: note, action: null),
              (label: 'Sejak', value: formatMoment(m.at), action: null),
              if (m.appeal case final appeal?)
                (label: 'Penjelasan', value: appeal, action: null),
              if (m.appealAt case final at?)
                (label: 'Dikirim', value: formatMoment(at), action: null),
              if (m.answer case final answer?)
                (label: 'Jawabanmu', value: answer, action: null),
            ])
          else if (loadFailed(async))
            OutlinedButton(
              onPressed: () => ref.invalidate(moderationProvider),
              child: const Text('Muat alasannya'),
            )
          else if (async.isLoading)
            const Center(child: YbLoading()),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _restore,
            child: const Text('Aktifkan lagi'),
          ),
          if (waiting) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _decline,
              child: const Text('Tetap nonaktif'),
            ),
          ],
        ],
      ),
    );
  }
}
