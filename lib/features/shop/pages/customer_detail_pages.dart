import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/select_mark.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/opening_hours.dart' show formatClock;
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatFullDate, formatLongDate, initialsOf;
import '../../manage/pages/manage_widgets.dart';
import '../data/customer_models.dart';
import '../data/stats_models.dart' show StatsLevel;
import '../state/customer_providers.dart';
import 'customer_widgets.dart';
import 'customers_page.dart' show shortPrice;

/// Catatannya sudah dihapus, atau belum pernah ada.
class _Gone extends StatelessWidget {
  const _Gone({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: YbNightLayout(
      header: YbNightHeader(title: title),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          YbEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Catatan tidak ditemukan',
            message: message,
            actionLabel: 'Kembali',
            onAction: () => context.pop(),
          ),
        ],
      ),
    ),
  );
}

// ---------------- Detail servis ----------------

class ServiceDetailPage extends ConsumerStatefulWidget {
  const ServiceDetailPage({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<ServiceDetailPage> createState() => _ServiceDetailPageState();
}

class _ServiceDetailPageState extends ConsumerState<ServiceDetailPage> {
  bool _busy = false;

  Future<void> _move(
    ShopService service,
    Future<void> Function(ShopService) action,
    String done,
  ) async {
    setState(() => _busy = true);
    await moveService(context, ref, service, action, done);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(ShopService service, ShopCustomer customer) async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus catatan raket ${customer.shortName}?',
      message:
          'Catatan ini hilang dari riwayat servisnya. Jatah catatan bulan ini '
          'tidak bertambah.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final done = await saveRecord(
      context,
      () => ref.read(customerBookProvider.notifier).deleteService(service.id),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(customerBookProvider);
    final s = book.services.where((s) => s.id == widget.serviceId).firstOrNull;
    final c = s == null ? null : book.customer(s.customerId);
    if (s == null || c == null) {
      return const _Gone(
        title: 'Servis raket',
        message: 'Catatan raket ini sudah dihapus.',
      );
    }
    final notifier = ref.read(customerBookProvider.notifier);
    void tell() => tellReady(context, ref, s, c);
    final rows = [
      ('Masuk', _dated(s.receivedAt)),
      if (s.doneAt case final d?)
        ('Jadi', _dated(d))
      else if (s.promisedAt case final d?)
        ('Janji jadi', _dated(d)),
      if (s.notifiedAt case final d?) ('Dikabari', _dated(d)),
      if (s.takenAt case final d?) ('Diambil', _dated(d)),
      if (s.price case final price?) ('Harga', formatRupiah(price)),
      if (s.price != null && s.takenAt == null) ('Bayar', 'Saat raket diambil'),
      if (s.note.isNotEmpty) ('Catatan', s.note),
    ];

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Servis raket',
          trailing: YbNightIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Ubah catatan',
            onPressed: () => context.push('/toko-saya/servis/${s.id}/ubah'),
          ),
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Semantics(
                      label: 'Tarikan ${s.tensionText} lbs',
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomLeft,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              s.tensionText,
                              style: YbText.score(
                                size: 76,
                                color: YbColors.accent,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'lbs',
                              style: YbText.body(
                                size: 18,
                                weight: FontWeight.w600,
                                color: YbColors.onNight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            s.item,
                            textAlign: TextAlign.end,
                            style: YbText.display(
                              size: 20,
                              color: YbColors.onNight,
                            ),
                          ),
                          if (s.racket.isNotEmpty)
                            Text(
                              s.racket,
                              textAlign: TextAlign.end,
                              style: YbText.body(
                                size: 13,
                                color: YbBrand.nightMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              StageBar(s.stage, onNight: true, thick: 6),
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                ybScrollBottom(context, 20),
              ),
              children: [
                YbGroup(
                  children: [
                    YbListRow(
                      leading: YbAvatar(initialsOf(c.name), size: 40),
                      title: c.name,
                      subtitle: displayWhatsapp(c.phone),
                      onTap: () => context.push('/toko-saya/pelanggan/${c.id}'),
                    ),
                    for (final (label, value) in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 104,
                              child: Text(
                                label,
                                style: YbText.body(
                                  size: 15,
                                  color: YbColors.muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                value,
                                style: YbText.body(
                                  size: 15,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Center(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: YbColors.error,
                    ),
                    onPressed: _busy ? null : () => _delete(s, c),
                    child: const Text('Hapus catatan'),
                  ),
                ),
              ],
            ),
          ),
          bar: BottomActionBar(
            children: switch (s.stage) {
              ServiceStage.dikerjakan => [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _move(
                            s,
                            notifier.markDone,
                            'Raket ${c.shortName} sudah jadi',
                          ),
                    icon: const Icon(Icons.check_rounded, size: 19),
                    label: const Text('Tandai sudah jadi'),
                  ),
                ),
              ],
              ServiceStage.jadi => [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: tell,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 19,
                    ),
                    label: const YbFitLabel('Kabari lewat WhatsApp'),
                  ),
                ),
              ],
              ServiceStage.dikabari => [
                Expanded(
                  child: OutlinedButton(
                    onPressed: tell,
                    child: const YbFitLabel('Kabari lagi'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _move(
                            s,
                            notifier.markTaken,
                            'Raket ${c.shortName} sudah diambil',
                          ),
                    child: const YbFitLabel('Sudah diambil'),
                  ),
                ),
              ],
              ServiceStage.diambil => [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        recordRacket(context, ref, customerId: c.id),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Catat raket lagi'),
                  ),
                ),
              ],
            },
          ),
        ),
      ),
    );
  }
}

String _dated(DateTime d) =>
    '${formatFullDate(d)}, ${formatClock(d.hour * 60 + d.minute)}';

// ---------------- Data pelanggan ----------------

class CustomerPage extends ConsumerStatefulWidget {
  const CustomerPage({super.key, required this.customerId});

  final String customerId;

  @override
  ConsumerState<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends ConsumerState<CustomerPage> {
  static const _first = 10;
  bool _all = false;

  Future<void> _chat(ShopCustomer c) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await openWhatsApp(c.phone, 'Halo ${c.shortName}, ')) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'WhatsApp tidak bisa dibuka. Nomornya ${displayWhatsapp(c.phone)}.',
          ),
        ),
      );
  }

  /// Barang yang dibeli tidak punya halaman sendiri: cukup bisa dihapus.
  Future<void> _purchase(ShopService s) async {
    final choice = await showYbActionSheet<String>(
      context,
      title: s.item,
      message: 'Dibeli ${formatLongDate(s.receivedAt)}',
      actions: [
        (label: 'Hapus catatan', icon: YbDeleteButton.icon, value: 'hapus'),
      ],
      destructiveValue: 'hapus',
    );
    if (choice != 'hapus' || !mounted) return;
    final ok = await confirmDestructive(
      context,
      title: 'Hapus catatan ${s.item}?',
      message: 'Catatan pembelian ini hilang dari riwayatnya.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    await saveRecord(
      context,
      () => ref.read(customerBookProvider.notifier).deleteService(s.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(customerBookProvider);
    final c = book.customer(widget.customerId);
    if (c == null) {
      return const _Gone(
        title: 'Data pelanggan',
        message: 'Pelanggan ini sudah dihapus.',
      );
    }
    final open = ref.watch(shopHistoryProvider);
    final history = book.historyOf(c.id);
    final strings = history.where((s) => s.kind == CareKind.senar).length;
    final spent = history.fold(0, (sum, s) => sum + (s.price ?? 0));
    final last = book.lastString(c.id);

    Widget fact(Widget number, String label) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        number,
        Text(label, style: YbText.body(size: 13, color: YbBrand.nightMuted)),
      ],
    );

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Data pelanggan',
          trailing: YbNightIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Ubah pelanggan',
            onPressed: () => context.push('/toko-saya/pelanggan/${c.id}/ubah'),
          ),
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  YbAvatar(initialsOf(c.name), size: 64, accent: true),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        YbFitText(
                          c.name,
                          textAlign: TextAlign.start,
                          minSize: 15,
                          maxLines: 4,
                          style: YbText.display(
                            size: 24,
                            color: YbColors.onNight,
                          ),
                        ),
                        Text(
                          displayWhatsapp(c.phone),
                          style: YbText.body(
                            size: 15,
                            color: YbBrand.nightMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (open) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 34,
                  runSpacing: 8,
                  children: [
                    fact(
                      Text(
                        '$strings',
                        style: YbText.score(size: 36, color: YbColors.accent),
                      ),
                      'kali servis',
                    ),
                    if (spent > 0)
                      fact(
                        YbBigMoney(spent, size: 36, color: YbColors.accent),
                        'total belanja',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                ybScrollBottom(context, 20),
              ),
              children: open
                  ? _record(c, history, last)
                  : [
                      const YbSectionTitle('Riwayat dan setelan senar'),
                      const SizedBox(height: 6),
                      Text(
                        'Dengan paket Pro, senar dan tarikan yang biasa '
                        'dipakai ${c.shortName} tersimpan di sini.',
                        style: YbText.body(size: 15, color: YbColors.muted),
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton(
                          style: YbButtons.blue.merge(YbButtons.small),
                          onPressed: () => context.push('/toko-saya/paket'),
                          child: const Text('Lihat paket Pro'),
                        ),
                      ),
                    ],
            ),
          ),
          bar: BottomActionBar(
            children: [
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: () => _chat(c),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                  label: const YbFitLabel('Chat'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: () => recordRacket(context, ref, customerId: c.id),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const YbFitLabel('Catat raket'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _record(
    ShopCustomer c,
    List<ShopService> history,
    ShopService? last,
  ) {
    final muted = YbText.body(size: 13, color: YbColors.muted);
    // Pengingat hanya dari catatan terakhir tiap jenis, seperti di Waktunya
    // ganti.
    final reminders = [
      for (final kind in CareKind.values)
        ?history.where((s) => s.kind == kind).firstOrNull,
    ];
    final shown = _all ? history : history.take(_first).toList();
    return [
      if (last != null) ...[
        const YbSectionTitle('Yang biasa dipakai'),
        const SizedBox(height: 12),
        Row(
          children: [
            TensionBox(last.tensionText, dark: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Senar ${last.item}', style: YbText.display(size: 17)),
                  if (last.racket.isNotEmpty) Text(last.racket, style: muted),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
      YbSectionTitle(
        'Riwayat servis',
        size: 20,
        action: 'Catat pembelian',
        onAction: () => ref.read(shopLevelProvider) == StatsLevel.pro
            ? context.push('/toko-saya/pelanggan/${c.id}/pembelian')
            : context.push('/toko-saya/pro'),
      ),
      const SizedBox(height: 10),
      if (history.isEmpty)
        Text('Belum ada catatan servis.', style: muted)
      else ...[
        for (final s in reminders)
          _Event(
            bell: true,
            title: switch (s.due) {
              null => 'Tidak diingatkan',
              final due => formatLongDate(due),
            },
            detail: s.remindMonths == 0
                ? '${s.kind.label} tidak muncul di Waktunya ganti'
                : 'Waktunya ${s.kind.action}, tiap ${s.remindMonths} bulan',
            trailing: TextButton(
              onPressed: () => showReminderSheet(context, c, s, history),
              child: Text(
                'Ubah',
                semanticsLabel: 'Ubah pengingat ${s.kind.action}',
              ),
            ),
          ),
        if (reminders.isNotEmpty && !c.promoOk)
          Padding(
            padding: const EdgeInsets.only(left: 36, bottom: 14),
            child: Text(
              '${c.shortName} belum mau menerima promosi, jadi tidak muncul di '
              'Waktunya ganti.',
              style: muted,
            ),
          ),
        for (final (i, s) in shown.indexed)
          _Event(
            filled: i == 0,
            last: i == shown.length - 1,
            title: formatLongDate(s.receivedAt),
            detail: [
              if (s.kind == CareKind.senar)
                '${s.item}, ${s.tensionText} lbs'
              else
                s.item,
              if (s.note.isNotEmpty) s.note,
            ].join(', '),
            trailing: s.price == null
                ? null
                : Text(
                    shortPrice(s.price!),
                    semanticsLabel: formatRupiah(s.price!),
                    style: YbText.score(size: 22),
                  ),
            onTap: () => s.kind == CareKind.senar
                ? context.push('/toko-saya/servis/${s.id}')
                : _purchase(s),
          ),
        if (history.length > shown.length)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text('Tampilkan semua (${history.length})'),
            ),
          ),
      ],
    ];
  }
}

/// Satu titik di garis waktu riwayat.
class _Event extends StatelessWidget {
  const _Event({
    this.bell = false,
    this.filled = false,
    this.last = false,
    required this.title,
    required this.detail,
    this.trailing,
    this.onTap,
  });

  final bool bell;
  final bool filled;

  /// Titik terakhir tidak punya garis ke bawah.
  final bool last;
  final String title;
  final String detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dot = bell ? 22.0 : 14.0;
    final top = bell ? 0.0 : 4.0;
    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          if (!last)
            Positioned(
              left: 10,
              top: top + dot + 3,
              bottom: 0,
              width: 2,
              child: CustomPaint(
                painter: _Thread(
                  bell
                      ? YbBrand.dueLateDot
                      : YbColors.success.withValues(alpha: 0.4),
                  dashed: bell,
                ),
              ),
            ),
          Positioned(
            left: (22 - dot) / 2,
            top: top,
            child: bell
                ? Container(
                    width: dot,
                    height: dot,
                    decoration: const BoxDecoration(
                      color: YbBrand.dueLate,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      size: 14,
                      color: YbColors.onAccent,
                    ),
                  )
                : Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: filled ? YbColors.success : YbColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: YbColors.success, width: 3),
                    ),
                  ),
          ),
          Padding(
            padding: EdgeInsets.only(left: 36, bottom: last ? 4 : 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: onTap == null ? 0 : 44,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: YbText.display(size: 15.5)),
                        Text(
                          detail,
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                if (trailing case final trailing?) ...[
                  const SizedBox(width: 10),
                  trailing,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Thread extends CustomPainter {
  const _Thread(this.color, {required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    final x = size.width / 2;
    if (!dashed) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      return;
    }
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, (y + 5).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Thread old) => old.color != color || old.dashed != dashed;
}

// ---------------- Pengingat ----------------

/// Jarak rata-rata antarganti senar, dalam bulan. Null kalau baru sekali.
int? usualMonths(List<ShopService> history, CareKind kind) {
  final dates = [
    for (final s in history)
      if (s.kind == kind) s.receivedAt,
  ]..sort();
  if (dates.length < 2) return null;
  final days = daysBetween(dates.first, dates.last) / (dates.length - 1);
  return (days / 30.4).round().clamp(1, 3);
}

Future<void> showReminderSheet(
  BuildContext context,
  ShopCustomer customer,
  ShopService service,
  List<ShopService> history,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  builder: (_) =>
      _ReminderSheet(customer: customer, service: service, history: history),
);

class _ReminderSheet extends ConsumerStatefulWidget {
  const _ReminderSheet({
    required this.customer,
    required this.service,
    required this.history,
  });

  final ShopCustomer customer;
  final ShopService service;
  final List<ShopService> history;

  @override
  ConsumerState<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends ConsumerState<_ReminderSheet> {
  late int _months = widget.service.remindMonths;
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await saveRecord(
      context,
      () => ref
          .read(customerBookProvider.notifier)
          .setReminder(widget.service, _months),
    );
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.service.kind;
    final usual = usualMonths(widget.history, kind);
    String? why(int months) => months == usual
        ? 'Sesuai riwayatnya'
        : kind == CareKind.shuttlecock
        ? null
        : switch (months) {
            1 => 'Main hampir tiap hari',
            2 => 'Main 3 sampai 4 kali seminggu',
            3 => 'Main 1 sampai 2 kali seminggu',
            _ => null,
          };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSheetHandle(),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YbSheetTitle(
                  'Ingatkan ${kind.action}',
                  subtitle: widget.customer.name,
                ),
                const SizedBox(height: 10),
                YbGroup(
                  children: [
                    for (final months in const [1, 2, 3, 0])
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: _months == months,
                        child: YbListRow(
                          leading: SelectMark(
                            selected: _months == months,
                            single: true,
                          ),
                          title: months == 0
                              ? 'Jangan ingatkan'
                              : '$months bulan',
                          subtitle: months == 0
                              ? '${widget.customer.shortName} tidak akan muncul '
                                    'di Waktunya ganti'
                              : why(months),
                          subtitleMaxLines: 2,
                          chevron: false,
                          onTap: () => setState(() => _months = months),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Waktunya perkiraan. Tanyakan dulu ke pelanggan.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
              ],
            ),
          ),
        ),
        BottomActionBar(
          form: true,
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
