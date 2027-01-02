import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../manage/data/manage_models.dart' show displayWhatsapp;
import '../../manage/pages/manage_widgets.dart' show openExternal, openWhatsApp;
import '../data/pb_models.dart';
import '../state/providers.dart';
import '../../auth/guest_gate.dart';

/// PB yang baru berganti pemilik belum punya nomor sampai pemilik barunya
/// mengisi. Mengembalikan false setelah menjelaskannya.
bool hasManagerContact(BuildContext context, Pb pb) {
  if (pb.manager.whatsapp.isNotEmpty) return true;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text(
          'Pengurus baru PB ini belum mengisi nomor WhatsApp. Coba lagi nanti.',
        ),
      ),
    );
  return false;
}

/// Nama panggilan pengurus: "Pak Hendra" tetap utuh, "Bryan Carlie" cukup
/// "Bryan". Sapaan tidak ditebak dari nama. Pemilik yang baru menggantikan
/// belum menampilkan namanya.
String managerShortName(Pb pb) {
  if (pb.manager.whatsapp.isEmpty) return 'pengurus';
  final parts = pb.manager.name.trim().split(RegExp(r'\s+'));
  const titles = {'pak', 'bu', 'bapak', 'ibu', 'kak', 'mas', 'mbak'};
  if (parts.length > 1 && titles.contains(parts.first.toLowerCase())) {
    return '${parts[0]} ${parts[1]}';
  }
  return parts.first;
}

/// Membuka WhatsApp pengurus dengan salam dari member PB-nya.
Future<void> askManager(BuildContext context, Pb pb) async {
  if (!hasManagerContact(context, pb)) return;
  final messenger = ScaffoldMessenger.of(context);
  final manager = pb.manager;
  final ok = await openWhatsApp(
    manager.whatsapp,
    'Halo ${manager.name}, saya member ${pb.name}. ',
  );
  if (ok || !messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          'WhatsApp tidak bisa dibuka. Hubungi '
          '${displayWhatsapp(manager.whatsapp)} secara manual.',
        ),
      ),
    );
}

/// P10 Hubungi pengurus.
Future<void> showContactSheet(BuildContext context, Pb pb) async {
  if (!await requireLogin(context, 'menghubungi pengurus PB')) return;
  if (!context.mounted || !hasManagerContact(context, pb)) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
    enableDrag: false,
    showDragHandle: false,
    builder: (_) => _ContactSheet(pb: pb),
  );
}

class _ContactSheet extends ConsumerStatefulWidget {
  const _ContactSheet({required this.pb});

  final Pb pb;

  @override
  ConsumerState<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends ConsumerState<_ContactSheet> {
  late final _initial = _defaultMessage();
  late final _message = TextEditingController(text: _initial);
  String? _error;

  String _defaultMessage() {
    final name = ref.read(sessionProvider)?.firstName ?? '';
    final intro = name.isEmpty
        ? 'Halo'
        : 'Halo ${widget.pb.manager.name}, saya $name';
    return '$intro. Saya baru mulai main badminton dan ingin ikut sesi '
        '${widget.pb.name}. Boleh tahu cara bergabungnya?';
  }

  String get _displayNumber {
    final n = widget.pb.manager.whatsapp;
    return n.startsWith('62') ? '0${n.substring(2)}' : n;
  }

  Future<void> _openWhatsApp() async {
    final text = _message.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = 'Tulis pesan dulu supaya pengurus tahu maksudmu.',
      );
      return;
    }
    final uri = Uri.https('wa.me', '/${widget.pb.manager.whatsapp}', {
      'text': text,
    });
    final ok = await openExternal(uri);
    if (!mounted) return;
    if (ok) {
      ref
          .read(contactedProvider.notifier)
          .mark(widget.pb.id, ref.read(nowProvider)());
      Navigator.of(context).pop();
    } else {
      setState(
        () => _error = 'WhatsApp tidak bisa dibuka. Salin nomor pengurus lalu hubungi langsung.',
      );
    }
  }

  Future<void> _copyNumber() async {
    await Clipboard.setData(ClipboardData(text: _displayNumber));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Nomor $_displayNumber disalin')));
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _message,
    builder: (context, child) =>
        DiscardGuard(dirty: _message.text != _initial, child: child!),
    child: _sheet(context),
  );

  Widget _sheet(BuildContext context) {
    final manager = widget.pb.manager;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tanya pengurus', style: YbText.display(size: 22)),
            const SizedBox(height: 6),
            // Hasil UAT: pemain baru canggung menghubungi orang asing.
            Text(
              'Pengurus PB memang menerima pertanyaan dari calon member. '
              'Kirim pesan dulu untuk tanya jadwal atau coba main sekali, '
              'tidak harus langsung jadi member.',
              style: YbText.body(color: YbColors.muted),
            ),
            const SizedBox(height: 14),
            YbCard(
              look: YbCardLook.edged,
              child: Row(
                children: [
                  YbAvatar(manager.initials, photoPath: manager.photoPath),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          manager.name,
                          style: YbText.body(size: 15, weight: FontWeight.w700),
                        ),
                        Text(
                          'Pengurus ${widget.pb.name} · $_displayNumber',
                          style: YbText.label(),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Salin nomor',
                    onPressed: _copyNumber,
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 20,
                      color: YbColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pesan pembuka',
                    style: YbText.body(weight: FontWeight.w700),
                  ),
                ),
                const YbTag('Bisa diubah', tone: YbTagTone.accent),
              ],
            ),
            const SizedBox(height: 8),
            Semantics(
              label: 'Pesan pembuka',
              child: TextField(
                controller: _message,
                minLines: 3,
                maxLines: 6,
                style: YbText.body(height: 1.5),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  errorText: _error,
                  errorMaxLines: 3,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openWhatsApp,
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
              label: const Text('Buka WhatsApp'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
  }
}
