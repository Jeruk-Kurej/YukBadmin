import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb_plus/pb_plus_providers.dart' show managedPlusProvider;
import '../../pb_plus/pb_plus_widgets.dart' show AutoReminderRow;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart';
import 'reminder_sheet.dart';
import 'sessions_page.dart' show MissingSession;

/// Isi pesan pengingat bawaan. {nama}, {nominal}, dan {batas} diganti per
/// penerima.
String reminderTemplate(String pbName, SessionEvent event) =>
    'Halo {nama}, iuran $pbName untuk sesi ${formatFullDate(event.start)} '
    'sebesar {nominal} belum kami terima. Batas bayarnya {batas}. '
    'Mohon dibayar ya. Terima kasih.';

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
        const SnackBar(
          content: Text(
            'WhatsApp tidak bisa dibuka. Salin pesannya lalu kirim manual.',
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

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Kirim pengingat'),
        // Bukan ListView: judul penerima harus tetap ada supaya pindah halaman
        // bisa kembali ke awal daftarnya.
        body: Builder(
          builder: (context) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (unpaid.isEmpty)
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.check_circle_outline_rounded,
                    title: plus
                        ? 'Tidak ada yang perlu lewat WhatsApp'
                        : 'Tidak ada yang perlu diingatkan',
                    message: plus
                        ? 'Member yang punya akun diingatkan lewat app. Yang tanpa akun dan belum bayar akan muncul di sini.'
                        : 'Iuran sesi ini sudah lunas, dibatalkan, atau buktinya sedang menunggu dicek.',
                    actionLabel: 'Kembali',
                    onAction: () => context.pop(),
                  )
                else ...[
                  _MessageHeading(
                    title: _editing
                        ? 'Isi pesan'
                        : 'Pesan untuk ${(next ?? unpaid.first).$1.name.split(' ').first}',
                    action: _editing ? 'Selesai' : 'Ubah pesan',
                    onAction: () => setState(() => _editing = !_editing),
                  ),
                  const SizedBox(height: 4),
                  if (_editing) ...[
                    Semantics(
                      label: 'Isi pesan',
                      child: TextField(
                        controller: _message,
                        autofocus: true,
                        minLines: 3,
                        maxLines: 8,
                        style: YbText.body(height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '{nama}, {nominal}, dan {batas} diganti otomatis untuk tiap penerima.',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ] else ...[
                    _MessageBubble(
                      template: _message.text,
                      member: (next ?? unpaid.first).$1,
                      due: (next ?? unpaid.first).$2,
                      deadline: deadline((next ?? unpaid.first).$2),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Nama, nominal, dan batas bayarnya menyesuaikan tiap orang.',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                  const SizedBox(height: 28),
                  YbSectionTitle('${unpaid.length} penerima', key: _recipients),
                  const SizedBox(height: 4),
                  Text(
                    plus
                        ? 'Belum punya akun, jadi lewat WhatsApp. Yang punya '
                              'akun diingatkan lewat app.'
                        : 'Dikirim satu per satu lewat WhatsApp.',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                  const SizedBox(height: 12),
                  YbGroup(
                    look: YbCardLook.edged,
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
                          onCopy: () => _copy(member, due, deadline(due)),
                        ),
                    ],
                  ),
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
                  if (!plus) ...[
                    const SizedBox(height: 20),
                    const YbGroup(
                      look: YbCardLook.edged,
                      children: [AutoReminderRow()],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageHeading extends StatelessWidget {
  const _MessageHeading({
    required this.title,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => OverflowBar(
    alignment: MainAxisAlignment.spaceBetween,
    children: [
      YbSectionTitle(title),
      TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        onPressed: onAction,
        child: Text(action),
      ),
    ],
  );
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
    const round = Radius.circular(20);
    return Container(
      margin: const EdgeInsets.only(left: 28),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: YbColors.accentSoft,
        border: Border.all(color: YbDepth.popEdge, width: 1.5),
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

/// Satu penerima: nama, nominal, dan nomornya di kiri, lalu salin dan kirim.
/// Di layar sempit atau teks besar tombolnya turun ke bawah nama.
class _RecipientRow extends StatelessWidget {
  const _RecipientRow({
    required this.member,
    required this.due,
    required this.now,
    required this.next,
    required this.onSend,
    required this.onCopy,
  });

  final Member member;
  final Due due;
  final DateTime now;

  /// Orang berikutnya yang belum dikirimi: tombolnya terisi, yang lain garis.
  final bool next;

  final VoidCallback onSend;
  final VoidCallback onCopy;

  static final _small = ButtonStyle(
    minimumSize: WidgetStateProperty.all(const Size(0, 44)),
    padding: WidgetStateProperty.all(
      const EdgeInsets.symmetric(horizontal: 18),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final whatsapp = member.whatsapp;
    final waiting = due.remindedRecently(now);
    final actions = [
      IconButton(
        tooltip: 'Salin pesan untuk ${member.name}',
        onPressed: onCopy,
        icon: Icon(Icons.copy_rounded, size: 20, color: YbColors.primary),
      ),
      if (whatsapp == null)
        OutlinedButton(
          style: _small,
          onPressed: () => context.push('/member/${member.id}'),
          child: const Text('Isi nomor'),
        )
      else if (!waiting && next)
        FilledButton(
          style: _small,
          onPressed: onSend,
          child: const Text('Kirim'),
        )
      else if (!waiting)
        OutlinedButton(
          style: _small,
          onPressed: onSend,
          child: const Text('Kirim'),
        ),
    ];
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        YbFitText(
          member.name,
          style: YbText.body(size: 16, weight: FontWeight.w600),
          minSize: 16,
          maxLines: 5,
        ),
        Text(formatRupiah(due.remaining), style: YbText.body(size: 14)),
        Text(
          whatsapp == null ? 'Belum ada nomor' : displayWhatsapp(whatsapp),
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        if (waiting) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.check_rounded,
                size: 18,
                color: YbColors.success,
                semanticLabel: 'Sudah diingatkan',
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Bisa ${remindAgainLabel(due.remindAgainAt!, now)}',
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w600,
                    color: YbColors.success,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: LayoutBuilder(
        builder: (context, box) {
          final roomy =
              box.maxWidth / MediaQuery.textScalerOf(context).scale(1) > 290;
          return Row(
            children: [
              YbAvatar(member.initials, size: 44, photoPath: member.photoPath),
              const SizedBox(width: 12),
              if (roomy) ...[
                Expanded(child: text),
                const SizedBox(width: 8),
                ...actions,
              ] else
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      text,
                      const SizedBox(height: 8),
                      Wrap(children: actions.reversed.toList()),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
