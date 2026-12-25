import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../club/state/club_providers.dart' show membershipProvider;
import '../../manage/data/manage_models.dart' show normalizeWhatsapp;
import '../../manage/pages/manage_widgets.dart'
    show FieldError, LabeledField, confirmDestructive;
import '../../manage/state/manage_providers.dart' show manageProvider;
import '../data/join_request.dart';
import '../data/pb_models.dart';
import '../state/join_request_providers.dart';
import '../state/providers.dart';
import 'contact_sheet.dart';
import '../../moderation/pages/pb_actions.dart' show closedPbText;

/// Bar bawah Detail PB. PB yang punya pengurus di app: "Gabung" sebagai jalur
/// utama dan "Tanya" lewat WhatsApp di sebelahnya. PB yang belum punya
/// pengurus di app: hanya "Tanya pengurus".
class JoinBar extends ConsumerWidget {
  const JoinBar({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accepts = ref.watch(pbAcceptsJoinProvider(pb.id)).value ?? false;
    ref.watch(joinRequestsProvider);
    final mine = ref.read(joinRequestsProvider.notifier).mineFor(pb.id);
    final signedIn = ref.watch(sessionProvider) != null;

    // Warna biru tenang, bukan merah: hasil UAT menyebut tombol merah
    // terlalu mendesak untuk orang yang baru mau bertanya.
    final ask = FilledButton.icon(
      onPressed: () => showContactSheet(context, pb),
      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
      label: const Text('Tanya pengurus'),
    );
    if (!signedIn && pb.isOpen) return ask;

    // Pengurus PB ini tidak perlu gabung: langsung ke Kelola PB.
    final manages = ref.watch(manageProvider.select((s) => s.pb?.id)) == pb.id;
    if (manages) {
      return FilledButton.icon(
        onPressed: () => context.go('/kelola/beranda'),
        icon: const Icon(Icons.dashboard_outlined, size: 20),
        label: const Text('Kelola PB'),
      );
    }
    // Sudah member (termasuk yang ditambahkan langsung oleh pengurus).
    final member = ref.watch(
      membershipProvider.select((list) => list.any((m) => m.pbId == pb.id)),
    );
    final openClub = FilledButton.icon(
      onPressed: () => context.push('/pb-ku'),
      icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
      label: const Text('Buka di PB-ku'),
    );
    if (member) return openClub;
    if (closedPbText(pb) case final text?) {
      return Text(
        text,
        style: YbText.body(size: 14, color: YbColors.muted),
        textAlign: TextAlign.center,
      );
    }
    if (!accepts) return ask;

    return switch (mine?.status) {
      JoinRequestStatus.diterima => openClub,
      JoinRequestStatus.menunggu => OutlinedButton.icon(
        onPressed: () => _cancel(context, ref, mine!),
        icon: const Icon(Icons.hourglass_top_rounded, size: 20),
        label: const Text('Menunggu diterima'),
      ),
      _ => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mine?.status == JoinRequestStatus.ditolak) ...[
            Text(
              'Permintaan ditolak. Tanya pengurus dulu sebelum mengirim lagi.',
              style: YbText.body(size: 13, color: YbColors.muted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
          ] else if (pb.isFull) ...[
            Text(
              '${_fullText(pb)} Permintaanmu tetap sampai ke pengurus.',
              style: YbText.body(size: 13, color: YbColors.muted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
          ],
          // Jalur utama: Gabung di app. Bertanya lewat WhatsApp tetap ada
          // sebagai tombol kedua.
          Row(
            children: [
              // Tombol ikon bulat supaya teks tidak terpotong di layar sempit.
              Tooltip(
                message: 'Tanya pengurus',
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    fixedSize: const Size(52, 52),
                    padding: EdgeInsets.zero,
                    shape: const CircleBorder(),
                  ),
                  onPressed: () => showContactSheet(context, pb),
                  child: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 22,
                    semanticLabel: 'Tanya pengurus',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showJoinSheet(context, pb),
                  icon: const Icon(Icons.group_add_outlined, size: 20),
                  label: Text(pb.isFull ? 'Minta gabung' : 'Gabung'),
                ),
              ),
            ],
          ),
        ],
      ),
    };
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    JoinRequest r,
  ) async {
    final ok = await confirmDestructive(
      context,
      title: 'Batalkan permintaan gabung?',
      message:
          'Pengurus ${pb.name} tidak akan melihat permintaanmu lagi. Kamu bisa mengirim ulang kapan saja.',
      confirmLabel: 'Batalkan permintaan',
      cancelLabel: 'Tetap menunggu',
    );
    if (!ok) return;
    try {
      await ref.read(joinRequestsProvider.notifier).cancel(r);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(joinRequestError(error))));
      // Bisa jadi pengurus sudah memutuskan lebih dulu.
      await ref.read(joinRequestsProvider.notifier).refresh();
    }
  }
}

/// Alasan PB tidak punya tempat untuk member baru.
String _fullText(Pb pb) => pb.memberCount >= pb.quota
    ? 'Slot penuh, ${pb.memberCount} dari ${pb.quota} terisi.'
    : 'PB ini sedang tidak membuka slot baru.';

Future<void> showJoinSheet(BuildContext context, Pb pb) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      showDragHandle: false,
      builder: (_) => _JoinSheet(pb: pb),
    );

class _JoinSheet extends ConsumerStatefulWidget {
  const _JoinSheet({required this.pb});

  final Pb pb;

  @override
  ConsumerState<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends ConsumerState<_JoinSheet> {
  final _form = GlobalKey<FormState>();
  late final _initialName = ref.read(sessionProvider)?.name ?? '';
  late final _name = TextEditingController(text: _initialName);
  final _whatsapp = TextEditingController();
  var _sending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(joinRequestsProvider.notifier)
          .send(
            pb: widget.pb,
            name: _name.text,
            whatsapp: _whatsapp.text,
            level: ref.read(preferencesProvider).level,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Permintaan terkirim. Tunggu pengurus ${widget.pb.name} menerimanya.',
          ),
        ),
      );
    } on Object {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = 'Permintaan belum terkirim. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_name, _whatsapp]),
    builder: (context, child) => DiscardGuard(
      dirty: _name.text != _initialName || _whatsapp.text.isNotEmpty,
      busy: _sending,
      child: child!,
    ),
    child: _sheet(context),
  );

  Widget _sheet(BuildContext context) {
    final pb = widget.pb;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${pb.isFull ? 'Minta gabung' : 'Gabung'} ${pb.name}',
                      style: YbText.display(size: 22),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.close_rounded, color: YbColors.ink),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Isi data ini, lalu pengurus menerima atau menghubungimu. '
                'Yang sudah pernah main di sini juga bisa.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Nama',
                child: TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Isi namamu, minimal 2 huruf.'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              LabeledField(
                label: 'Nomor WhatsApp',
                helper: 'Dipakai pengurus untuk mencocokkan dan menghubungimu.',
                child: TextFormField(
                  controller: _whatsapp,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  decoration: const InputDecoration(
                    hintText: 'Misal: 0812 3456 7890',
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) => normalizeWhatsapp(v ?? '') == null
                      ? 'Isi nomor WhatsApp yang aktif, misalnya 0812 3456 7890.'
                      : null,
                ),
              ),
              if (_error != null) FieldError(_error!),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _sending ? null : _send,
                child: Text(_sending ? 'Mengirim…' : 'Kirim permintaan'),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Masih ragu?',
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                pb.isFull
                    ? '${_fullText(pb)} Tanya pengurus lewat WhatsApp, apa kamu bisa masuk daftar tunggu.'
                    : 'Tanya pengurus lewat WhatsApp. Pesannya sudah kami siapkan.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  showContactSheet(context, pb);
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                label: const Text('Tanya pengurus dulu'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
