import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb_plus/pb_plus_providers.dart' show managedPlusProvider;
import '../../pb_plus/pb_plus_widgets.dart' show AutoReminderRow;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_art.dart';
import 'manage_widgets.dart';
import 'reminder_sheet.dart';
import 'session_page.dart' show MissingSession;

/// Isi pesan pengingat bawaan. {nama}, {nominal}, dan {batas} diganti per
/// penerima.
String reminderTemplate(String pbName, SessionEvent event) =>
    'Halo {nama}, iuran $pbName {nominal} belum masuk.\n\n'
    'Sesi: ${formatFullDate(event.start)}\n'
    'Batas bayar: {batas}\n\n'
    'Terima kasih.';

final _blank = RegExp(r'\{nama\}|\{nominal\}|\{batas\}');

String _value(String blank, Member member, Due due, PayDeadline deadline) =>
    switch (blank) {
      '{nama}' => member.name.split(' ').first,
      '{nominal}' => formatRupiah(due.remaining),
      _ => deadline.label,
    };

String fillReminder(
  String template,
  Member member,
  Due due,
  PayDeadline deadline,
) => template.replaceAllMapped(
  _blank,
  (m) => _value(m[0]!, member, due, deadline),
);

/// K10 Kirim pengingat lewat WhatsApp. PB Gratis: untuk semua yang belum bayar.
/// PB Plus: hanya member tanpa akun, yang lain lewat app. WhatsApp dibuka
/// per orang, karena satu pesan hanya bisa dikirim ke satu nomor. Yang ditulis
/// di balon dan yang tombolnya menonjol selalu orang berikutnya yang belum
/// dikirimi, jadi pengurus tinggal turun satu per satu.
class ReminderPage extends ConsumerStatefulWidget {
  const ReminderPage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends ConsumerState<ReminderPage>
    with ReminderClock {
  // Dibuat di initState, bukan malas: kalau baru dibuat saat dispose, ref
  // sudah tidak boleh dipakai.
  late final TextEditingController _message;
  bool _editing = false;

  static const _pageSize = 10;
  final _recipients = GlobalKey();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _message = TextEditingController(text: _defaultMessage());
  }

  String _defaultMessage() {
    final state = ref.read(manageProvider);
    final event = state.eventById(widget.eventId);
    final pb = state.pb;
    if (event == null || pb == null) return '';
    return reminderTemplate(pb.name, event);
  }

  Future<void> _send(Member member, Due due, PayDeadline deadline) async {
    final ok = await openWhatsApp(
      member.whatsapp!,
      fillReminder(_message.text, member, due, deadline),
    );
    if (!mounted) return;
    if (ok) {
      ref.read(manageProvider.notifier).remind(widget.eventId, member.id);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('WhatsApp tidak bisa dibuka.'),
          action: SnackBarAction(
            label: 'Salin pesan',
            onPressed: () => _copy(member, due, deadline),
          ),
        ),
      );
    }
  }

  Future<void> _copy(Member member, Due due, PayDeadline deadline) async {
    await Clipboard.setData(
      ClipboardData(text: fillReminder(_message.text, member, due, deadline)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pesan untuk ${member.name} disalin')),
    );
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(widget.eventId);
    if (event == null) return const MissingSession();
    final now = ref.watch(nowProvider)();
    keepReminderFresh(event, now);

    final plus = ref.watch(managedPlusProvider);
    final unpaid = [
      for (final entry in event.dues.entries)
        if (entry.value.remindable)
          if (state.memberById(entry.key) case final member?)
            // PB Plus: yang punya akun diingatkan lewat app.
            if (!plus || member.account == null) (member, entry.value),
    ];
    final next = unpaid
        .where((u) => u.$1.whatsapp != null && !u.$2.remindedRecently(now))
        .firstOrNull;
    PayDeadline deadline(Due due) => state.duesSystem.deadlineOf(event, due);

    if (unpaid.isEmpty) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Kirim pengingat'),
          body: YbCourtEmpty(
            title: plus
                ? 'Tidak ada yang perlu lewat WhatsApp'
                : 'Tidak ada yang perlu diingatkan',
            message: plus ? 'Member yang punya akun diingatkan lewat app.' : 'Iurannya sudah lunas, dibatalkan, atau buktinya menunggu dicek.',
            art: const ManageArtwork(ManageArt.calendar),
            actionLabel: 'Kembali',
            onAction: () => context.pop(),
          ),
        ),
      );
    }
    final shown = next ?? unpaid.first;

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Kirim pengingat'),
        // Bukan ListView: judul penerima harus tetap ada supaya pindah halaman
        // bisa kembali ke awal daftarnya.
        body: Builder(
          builder: (context) => SingleChildScrollView(
            padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: YbBrand.chat,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Receiver(
                        member: shown.$1,
                        action: _editing ? 'Selesai' : 'Ubah pesan',
                        onAction: () => setState(() => _editing = !_editing),
                      ),
                      const SizedBox(height: 10),
                      if (_editing) ...[
                        Semantics(
                          label: 'Isi pesan',
                          child: TextField(
                            controller: _message,
                            autofocus: true,
                            minLines: 3,
                            maxLines: 10,
                            style: YbText.body(height: 1.5),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '{nama}, {nominal}, dan {batas} diganti otomatis '
                          'untuk tiap penerima.',
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                      ] else
                        _MessageBubble(
                          template: _message.text,
                          member: shown.$1,
                          due: shown.$2,
                          deadline: deadline(shown.$2),
                        ),
                    ],
                  ),
                ),
                Padding(
                  key: _recipients,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      YbSectionTitle('${unpaid.length} penerima'),
                      Text(
                        plus
                            ? 'Yang belum punya akun'
                            : 'Dikirim satu per satu',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ],
                  ),
                ),
                YbFlatList(
                  children: [
                    for (final (member, due) in ybPageSlice(
                      unpaid,
                      _page,
                      _pageSize,
                    ))
                      _RecipientRow(
                        member: member,
                        due: due,
                        now: now,
                        next: member.id == next?.$1.id,
                        onSend: () => _send(member, due, deadline(due)),
                      ),
                  ],
                ),
                Divider(height: 1, color: YbColors.line),
                if (unpaid.length > _pageSize) ...[
                  const SizedBox(height: 14),
                  Center(
                    child: YbPager(
                      page: _page,
                      pageCount: ybPageCount(unpaid.length, _pageSize),
                      onChanged: (p) {
                        setState(() => _page = p);
                        showListStart(_recipients);
                      },
                    ),
                  ),
                ],
                if (!plus)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: AutoReminderRow(flat: true),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Penerima pesan yang sedang ditampilkan, dengan tombol mengubah pesannya.
class _Receiver extends StatelessWidget {
  const _Receiver({
    required this.member,
    required this.action,
    required this.onAction,
  });

  final Member member;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      onPressed: onAction,
      child: Text(action),
    );
    final below = ybCompact(context);
    return Row(
      children: [
        YbAvatar(member.initials, size: 40, photoPath: member.photoPath),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              YbFitText(
                member.name,
                style: YbText.display(size: 16),
                minSize: 14,
                maxLines: 3,
              ),
              Text(switch (member.whatsapp) {
                final number? => displayWhatsapp(number),
                null => 'Belum ada nomor',
              }, style: YbText.body(size: 13, color: YbColors.muted)),
              if (below) button,
            ],
          ),
        ),
        if (!below) button,
      ],
    );
  }
}

/// Balon chat berisi pesan persis seperti yang diterima [member]. Nama,
/// nominal, dan batas bayarnya ditebalkan karena hanya itu yang berubah untuk
/// tiap orang.
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.template,
    required this.member,
    required this.due,
    required this.deadline,
  });

  final String template;
  final Member member;
  final Due due;
  final PayDeadline deadline;

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    template.splitMapJoin(
      _blank,
      onMatch: (m) {
        spans.add(
          TextSpan(
            text: _value(m[0]!, member, due, deadline),
            style: YbText.body(weight: FontWeight.w700, height: 1.5),
          ),
        );
        return '';
      },
      onNonMatch: (text) {
        spans.add(TextSpan(text: text));
        return '';
      },
    );
    const round = Radius.circular(16);
    return Container(
      margin: const EdgeInsets.only(left: 34),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: YbColors.surface,
        // Sudut lancip di kanan bawah: pesan ini dikirim dari sisi pengurus.
        borderRadius: const BorderRadius.only(
          topLeft: round,
          topRight: round,
          bottomLeft: round,
          bottomRight: Radius.circular(4),
        ),
      ),
      child: Text.rich(
        TextSpan(children: spans),
        style: YbText.body(size: 15, height: 1.5),
      ),
    );
  }
}

/// Satu penerima: nama dan keadaannya di kiri, tombol kirim di kanan. Tombol
/// orang berikutnya biru, yang lain abu.
class _RecipientRow extends StatelessWidget {
  const _RecipientRow({
    required this.member,
    required this.due,
    required this.now,
    required this.next,
    required this.onSend,
  });

  final Member member;
  final Due due;
  final DateTime now;

  /// Orang berikutnya yang belum dikirimi.
  final bool next;

  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final noNumber = member.whatsapp == null;
    final waiting = due.remindedRecently(now);
    final quiet = FilledButton.styleFrom(
      backgroundColor: YbColors.quiet,
      foregroundColor: YbColors.ink,
    );
    final Widget? button = noNumber
        ? FilledButton(
            style: quiet.merge(YbButtons.small),
            onPressed: () => context.push('/member/${member.id}'),
            child: Text(
              'Isi nomor',
              semanticsLabel: 'Isi nomor ${member.name}',
            ),
          )
        : waiting
        ? null
        : FilledButton(
            style: (next ? YbButtons.blue : quiet).merge(YbButtons.small),
            onPressed: onSend,
            child: Text('Kirim', semanticsLabel: 'Kirim ke ${member.name}'),
          );
    final (status, color) = noNumber
        ? ('Belum ada nomor', YbColors.muted)
        : waiting
        ? (
            'Terkirim, bisa ${remindAgainLabel(due.remindAgainAt!, now)}',
            YbColors.success,
          )
        : next
        ? ('Berikutnya', YbColors.muted)
        : ('Belum dikirim', YbColors.muted);
    final below = ybNarrow(context);
    return Padding(
      key: ValueKey('penerima-${member.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          YbAvatar(member.initials, size: 40, photoPath: member.photoPath),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                YbFitText(
                  member.name,
                  style: YbText.display(size: 16),
                  minSize: 14,
                  maxLines: 5,
                ),
                Text(status, style: YbText.body(size: 13, color: color)),
                if (below && button != null) ...[
                  const SizedBox(height: 8),
                  button,
                ],
              ],
            ),
          ),
          if (!below && button != null) ...[const SizedBox(width: 14), button],
        ],
      ),
    );
  }
}
