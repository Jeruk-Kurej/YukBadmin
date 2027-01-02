import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/delete_button.dart' show showYbUndo;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatFullDate, formatLongDate, initialsOf;
import '../../manage/pages/manage_widgets.dart' show confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/customer_models.dart';
import '../data/stats_models.dart' show StatsLevel;
import '../state/customer_providers.dart';
import 'customer_widgets.dart';
import 'shop_pages.dart' show ShopNameLine;
import 'shop_plan_page.dart' show ShopUnavailable;

enum _View { servis, ganti, tunggu }

/// Tab Pelanggan: raket yang diservis, yang waktunya ganti, dan yang menunggu
/// stok.
class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  _View _view = _View.servis;

  void _pick(_View view) {
    // Belum pernah Pro: dua tab ini dikenalkan dulu.
    if (view != _View.servis && !ref.read(shopHistoryProvider)) {
      context.push('/toko-saya/pro');
      return;
    }
    setState(() => _view = view);
  }

  void _addWait() => ref.read(shopLevelProvider) == StatsLevel.pro
      ? context.push('/toko-saya/menunggu/baru')
      : context.push('/toko-saya/pro');

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    final book = ref.watch(customerBookProvider);
    final load = ref.watch(customerBookLoadProvider);
    final tell = ref.watch(customersToTellProvider);
    final view = ref.watch(shopHistoryProvider) ? _view : _View.servis;
    final bare = book.customers.isEmpty;

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Pelanggan',
        back: false,
        flush: shop != null,
        trailing: bare || shop == null
            ? null
            : switch (view) {
                _View.servis => YbNightPill(
                  icon: Icons.add_rounded,
                  label: 'Catat raket',
                  onPressed: () => recordRacket(context, ref),
                ),
                _View.ganti => null,
                _View.tunggu => YbNightPill(
                  icon: Icons.add_rounded,
                  label: 'Catat',
                  onPressed: _addWait,
                ),
              },
        bottom: shop == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ShopNameLine(shop.name),
                  if (!bare) ...[
                    const SizedBox(height: 14),
                    _SearchButton(
                      onTap: () => context.push('/toko-saya/cari-pelanggan'),
                    ),
                  ],
                  const SizedBox(height: 6),
                  YbNightSegmented<_View>(
                    options: const [
                      (_View.servis, 'Servis'),
                      (_View.ganti, 'Waktunya ganti'),
                      (_View.tunggu, 'Tunggu stok'),
                    ],
                    badges: {
                      _View.servis: tell.services,
                      _View.tunggu: tell.waits,
                    },
                    selected: view,
                    onChanged: _pick,
                  ),
                ],
              ),
      ),
      body: SafeArea(
        bottom: false,
        child: switch (shop) {
          null => ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: const [ShopUnavailable()],
          ),
          _ when bare && load == BookLoad.loading => const Center(
            child: YbLoading(),
          ),
          _ when bare && load == BookLoad.failed => YbOffline(
            onRetry: ref.read(customerBookProvider.notifier).reload,
          ),
          _ => switch (view) {
            _View.servis => const _ServiceList(),
            _View.ganti => const _CareList(),
            _View.tunggu => _WaitList(onAdd: _addWait),
          },
        },
      ),
    );
  }
}

/// Kolom cari yang membuka halaman Cari pelanggan.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = YbPalette.light.muted;
    return Semantics(
      button: true,
      label: 'Cari nama atau nomor pelanggan',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(YbRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 21, color: muted),
                const SizedBox(width: 10),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Cari nama atau nomor pelanggan',
                      style: YbText.body(size: 15, color: muted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Judul bagian dengan keterangan kecil di kanannya.
class _Head extends StatelessWidget {
  const _Head(this.title, [this.note]);

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(child: YbSectionTitle(title)),
        if (note case final note?)
          Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
      ],
    ),
  );
}

/// Baris yang dipisah garis tipis di dalam satu kartu.
List<Widget> _divided(List<Widget> rows) => [
  for (final (i, row) in rows.indexed) ...[
    if (i > 0)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Divider(height: 1, color: YbColors.line),
      ),
    row,
  ],
];

// ---------------- Servis ----------------

class _ServiceList extends ConsumerWidget {
  const _ServiceList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(customerBookProvider);
    final level = ref.watch(shopLevelProvider);
    final now = ref.watch(nowProvider)();
    List<(ShopService, ShopCustomer)> at(ServiceStage stage) => [
      for (final s in book.at(stage))
        if (book.customer(s.customerId) case final c?) (s, c),
    ];
    final ready = at(ServiceStage.jadi);
    final working = at(ServiceStage.dikerjakan);
    final told = at(ServiceStage.dikabari);

    if (ready.isEmpty && working.isEmpty && told.isEmpty) {
      final first = book.services.isEmpty;
      return ListView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        children: [
          if (level == StatsLevel.basic || level == StatsLevel.plus)
            if (!first) _quota(context, book.usedIn(now), now),
          YbCourtEmpty(
            title: first
                ? 'Belum ada raket masuk'
                : 'Semua raket sudah diambil',
            message: level == null
                ? 'Catatan servis ikut paket toko yang aktif.'
                : 'Catat raketnya, kabari pemiliknya saat jadi.',
            actionLabel: level == null ? 'Lihat paket' : 'Catat raket',
            actionIcon: level == null ? null : Icons.add_rounded,
            onAction: () => recordRacket(context, ref),
          ),
        ],
      );
    }

    Widget card(List<(ShopService, ShopCustomer)> rows, {bool act = false}) {
      final list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _divided([
          for (final (s, c) in rows)
            _ServiceRow(key: ValueKey(s.id), service: s, customer: c, now: now),
        ]),
      );
      return act
          ? YbCard(highlight: true, child: list)
          : Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: YbColors.surface,
                borderRadius: BorderRadius.circular(YbRadius.lg),
              ),
              child: list,
            );
    }

    return ListView(
      padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
      children: [
        if (level == StatsLevel.basic || level == StatsLevel.plus) ...[
          _quota(context, book.usedIn(now), now),
        ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ready.isNotEmpty) ...[
                const _Head('Sudah jadi', 'Belum dikabari'),
                card(ready, act: true),
                const SizedBox(height: 24),
              ],
              if (working.isNotEmpty) ...[
                _Head('Dikerjakan', '${working.length} raket'),
                card(working),
                const SizedBox(height: 24),
              ],
              if (told.isNotEmpty) ...[
                _Head('Sudah dikabari', '${told.length} raket'),
                card(told),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _quota(BuildContext context, int used, DateTime now) => QuotaBand(
    used: used,
    now: now,
    onPro: () => context.push('/toko-saya/paket'),
  );
}

/// "Jadi hari ini, 14.00" dan sejenisnya. Janji yang jatuh hari ini atau
/// sudah lewat ditandai kuning.
({String text, bool late}) serviceWhen(ShopService s, DateTime now) {
  final promised = s.promisedAt;
  return switch (s.stage) {
    ServiceStage.diambil => (
      text: 'Diambil ${dayAndTime(s.takenAt!, now)}',
      late: false,
    ),
    ServiceStage.dikabari => (
      text: switch (daysBetween(s.notifiedAt!, now)) {
        0 || 1 => 'Dikabari ${dayAndTime(s.notifiedAt!, now)}',
        _ => 'Dikabari ${formatFullDate(s.notifiedAt!)}',
      },
      late: false,
    ),
    ServiceStage.jadi => (
      text: 'Jadi ${dayAndTime(s.doneAt!, now)}',
      late: false,
    ),
    ServiceStage.dikerjakan when promised == null => (
      text: 'Masuk ${dayAndTime(s.receivedAt, now)}',
      late: false,
    ),
    ServiceStage.dikerjakan => (
      text: 'Janji ${dayAndTime(promised!, now)}',
      late: daysBetween(now, promised) <= 0,
    ),
  };
}

class _ServiceRow extends ConsumerStatefulWidget {
  const _ServiceRow({
    super.key,
    required this.service,
    required this.customer,
    required this.now,
  });

  final ShopService service;
  final ShopCustomer customer;
  final DateTime now;

  @override
  ConsumerState<_ServiceRow> createState() => _ServiceRowState();
}

class _ServiceRowState extends ConsumerState<_ServiceRow> {
  bool _busy = false;

  Future<void> _move(
    Future<void> Function(ShopService) action,
    String done,
  ) async {
    setState(() => _busy = true);
    await moveService(context, ref, widget.service, action, done);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final c = widget.customer;
    final stage = s.stage;
    final ready = stage == ServiceStage.jadi;
    final notifier = ref.read(customerBookProvider.notifier);
    final when = serviceWhen(s, widget.now);
    final small = YbButtons.small;
    void tell() => tellReady(context, ref, s, c);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => context.push('/toko-saya/servis/${s.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TensionBox(s.tensionText, dark: ready),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: YbFitText(
                                c.name,
                                maxLines: 3,
                                minSize: 12,
                                style: YbText.display(size: 17),
                              ),
                            ),
                            if (s.price case final price?) ...[
                              const SizedBox(width: 8),
                              Text(
                                shortPrice(price),
                                semanticsLabel: formatRupiah(price),
                                style: YbText.score(size: 24),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          [
                            if (s.racket.isNotEmpty) s.racket,
                            s.item,
                          ].join(' · '),
                          style: YbText.body(size: 14),
                        ),
                        const SizedBox(height: 2),
                        if (when.late)
                          YbStatusText(when.text, tone: YbTagTone.warning)
                        else
                          Text(
                            when.text,
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              StageBar(stage, thick: ready ? 6 : 4),
            ],
          ),
        ),
        const SizedBox(height: 14),
        switch (stage) {
          ServiceStage.dikerjakan => FilledButton.icon(
            style: _grey.merge(small),
            onPressed: _busy
                ? null
                : () => _move(
                    notifier.markDone,
                    'Raket ${c.shortName} sudah jadi',
                  ),
            icon: const Icon(Icons.check_rounded, size: 19),
            label: const Text('Tandai sudah jadi'),
          ),
          ServiceStage.jadi => FilledButton.icon(
            style: YbButtons.blue.merge(small),
            onPressed: tell,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
            label: const YbFitLabel('Kabari lewat WhatsApp'),
          ),
          _ => Row(
            spacing: 10,
            children: [
              Expanded(
                child: FilledButton(
                  style: _grey.merge(small),
                  onPressed: tell,
                  child: const YbFitLabel('Kabari lagi'),
                ),
              ),
              Expanded(
                child: FilledButton.icon(
                  style: _grey.merge(small),
                  onPressed: _busy
                      ? null
                      : () => _move(
                          notifier.markTaken,
                          'Raket ${c.shortName} sudah diambil',
                        ),
                  icon: const Icon(Icons.check_rounded, size: 19),
                  label: const YbFitLabel('Sudah diambil'),
                ),
              ),
            ],
          ),
        },
      ],
    );
  }

  static ButtonStyle get _grey => FilledButton.styleFrom(
    backgroundColor: YbColors.quiet,
    foregroundColor: YbColors.ink,
  );
}

/// "45rb", "1,2jt": tanpa "Rp", untuk ujung baris.
String shortPrice(int price) =>
    formatRupiahShort(price)
        .replaceFirst(RegExp(r'^Rp\s*'), '')
        .replaceAll(' ', '');

// ---------------- Waktunya ganti ----------------

class _CareList extends ConsumerWidget {
  const _CareList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(careDueProvider);
    final due = [
      for (final d in all)
        if (d.isDue) d,
    ];
    final soon = [
      for (final d in all.reversed)
        if (!d.isDue) d,
    ];
    if (all.isEmpty) {
      return ListView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        children: const [
          YbCourtEmpty(
            title: 'Belum ada yang waktunya ganti',
            message:
                'Yang mau menerima promosi muncul di sini dua minggu sebelum '
                'waktunya.',
          ),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, ybScrollBottom(context)),
      children: [
        if (due.isNotEmpty) ...[
          _Head('Bisa ditawari sekarang', '${due.length} orang'),
          YbCard(
            highlight: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _divided([
                for (final d in due)
                  _CareRow(key: ValueKey(d.service.id), due: d),
              ]),
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (soon.isNotEmpty) ...[
          const _Head('Sebentar lagi'),
          ..._divided([
            for (final d in soon) _CareRow(key: ValueKey(d.service.id), due: d),
          ]),
        ],
      ],
    );
  }
}

class _CareRow extends ConsumerWidget {
  const _CareRow({super.key, required this.due});

  final CareDue due;

  Future<void> _later(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(customerBookProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await saveRecord(context, () => notifier.snooze(due.service, 7));
    if (!ok) return;
    showYbUndo(
      messenger,
      '${due.customer.shortName} muncul lagi seminggu lagi',
      () => notifier.saveService(due.service).ignore(),
    );
  }

  void _offer(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(customerBookProvider.notifier);
    showTellSheet(
      context,
      customer: due.customer,
      message: offerMessage(due, ref.read(ownShopProvider).shop!),
      after:
          'Setelah ini ${due.customer.shortName} tidak ditawari lagi selama '
          'dua minggu.',
      onSent: () => notifier.snooze(due.service, 14),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = due.service;
    final c = due.customer;
    final bought = s.kind != CareKind.senar;
    final began = '${bought ? 'Dibeli' : 'Dipasang'} ${_short(s.since)}';
    final ends = due.isDue
        ? 'Waktunya ${_short(due.due)}'
        : formatFullDate(due.due);
    final small = YbText.body(size: 13, color: YbColors.muted);
    final narrow = ybNarrow(context);
    final count = Column(
      crossAxisAlignment: narrow
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          due.days == 0 ? 'Hari ini' : '${due.days.abs()} hari',
          style: YbText.score(
            size: 32,
            color: due.isDue ? YbColors.warning : null,
          ),
        ),
        if (due.days > 0)
          const YbStatusText('lewat', tone: YbTagTone.warning)
        else if (due.days < 0)
          Text('lagi', style: small),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => context.push('/toko-saya/pelanggan/${c.id}'),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CareImage(service: s, size: narrow ? 60 : 76),
                    Positioned(
                      right: -8,
                      bottom: -8,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: due.isDue ? YbColors.surface : YbColors.bg,
                            width: 3,
                          ),
                        ),
                        child: YbAvatar(initialsOf(c.name), size: 32),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    YbFitText(
                      c.name,
                      maxLines: 3,
                      minSize: 12,
                      style: YbText.display(size: 17),
                    ),
                    Text(s.summary, style: YbText.body(size: 14)),
                    if (narrow) count,
                  ],
                ),
              ),
              if (!narrow) ...[const SizedBox(width: 10), count],
            ],
          ),
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: SizedBox(
            height: 18,
            child: CustomPaint(
              painter: _CarePainter(
                mark: due.markAt,
                used: due.usedTo,
                over: due.days > 0,
                good: YbColors.success,
                late: YbBrand.dueBar,
                rest: YbColors.line,
                tick: YbColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(began, style: small),
            Text(ends, style: small),
          ],
        ),
        if (due.isDue) ...[
          const SizedBox(height: 14),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: YbButtons.blue.merge(YbButtons.small),
                  onPressed: () => _offer(context, ref),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: YbFitLabel(
                    s.kind == CareKind.shuttlecock
                        ? 'Tawarkan lagi'
                        : 'Tawarkan ganti',
                  ),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  style: YbButtons.small,
                  onPressed: () => _later(context, ref),
                  child: const YbFitLabel('Nanti dulu'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "26 Sep 2026".
String _short(DateTime d) => '${shortDate(d)} ${d.year}';

/// Batang umur pakai: hijau sampai waktunya, kuning setelah lewat, dan garis
/// tegak di waktunya.
class _CarePainter extends CustomPainter {
  const _CarePainter({
    required this.mark,
    required this.used,
    required this.over,
    required this.good,
    required this.late,
    required this.rest,
    required this.tick,
  });

  final double mark;
  final double used;
  final bool over;
  final Color good;
  final Color late;
  final Color rest;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    const h = 10.0;
    final top = (size.height - h) / 2;
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, top, size.width, h),
      const Radius.circular(h / 2),
    );
    canvas
      ..save()
      ..clipRRect(bar)
      ..drawRect(
        Offset(0, top) & Size(size.width, h),
        Paint()..color = over ? late : rest,
      )
      ..drawRect(
        Offset(0, top) & Size(size.width * (over ? mark : used), h),
        Paint()..color = good,
      )
      ..restore();
    final x = (size.width * mark).clamp(1.5, size.width - 1.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, size.height / 2),
          width: 3,
          height: size.height,
        ),
        const Radius.circular(1.5),
      ),
      Paint()..color = tick,
    );
  }

  @override
  bool shouldRepaint(_CarePainter old) =>
      old.mark != mark || old.used != used || old.good != good;
}

// ---------------- Tunggu stok ----------------

class _WaitList extends ConsumerWidget {
  const _WaitList({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(waitGroupsProvider);
    final book = ref.watch(customerBookProvider);
    final here = [
      for (final g in groups)
        if (g.available) g,
    ];
    final gone = [
      for (final g in groups)
        if (!g.available) g,
    ];
    if (groups.isEmpty) {
      return ListView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        children: [
          YbCourtEmpty(
            title: 'Belum ada yang menunggu',
            message: 'Catat orangnya, kabari saat stoknya ada.',
            actionLabel: 'Catat yang menunggu',
            actionIcon: Icons.add_rounded,
            onAction: onAdd,
          ),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, ybScrollBottom(context)),
      children: [
        if (here.isNotEmpty) ...[
          const _Head('Stoknya sudah ada'),
          for (final g in here)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _ReadyGroup(group: g, book: book),
            ),
          const SizedBox(height: 10),
        ],
        if (gone.isNotEmpty) ...[
          const _Head('Masih habis'),
          YbGroup(
            look: YbCardLook.edged,
            children: [
              for (final g in gone)
                YbListRow(
                  leading: WaitImage(product: g.product, size: 64),
                  title: g.item,
                  subtitle: [
                    if (g.variant.isNotEmpty) g.variantText,
                    '${g.waits.length} orang menunggu',
                  ].join(', '),
                  subtitleMaxLines: 2,
                  trailing: ybNarrow(context)
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            YbFaces(
                              initials: [
                                for (final w in g.waits)
                                  if (book.customer(w.customerId) case final c?)
                                    initialsOf(c.name),
                              ],
                              max: 2,
                              size: 32,
                              ring: YbColors.surface,
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: YbColors.muted,
                              size: 22,
                            ),
                          ],
                        ),
                  onTap: () => _showWaiting(context, g),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Pindah ke atas begitu stoknya tersedia.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      ],
    );
  }
}

class _ReadyGroup extends ConsumerWidget {
  const _ReadyGroup({required this.group, required this.book});

  final WaitGroup group;
  final CustomerBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = group;
    final left = g.unnotified.length;
    final narrow = ybNarrow(context);
    final count = Column(
      crossAxisAlignment: narrow
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text('$left', style: YbText.score(size: 32)),
        Text(
          'belum dikabari',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
    return YbCard(
      highlight: left > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              WaitImage(product: g.product, size: narrow ? 60 : 80),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.item, style: YbText.display(size: 17)),
                    Text(
                      g.variant.isEmpty
                          ? 'Tersedia'
                          : '${g.variantText}, tersedia',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (narrow && left > 0) count,
                  ],
                ),
              ),
              if (!narrow && left > 0) ...[const SizedBox(width: 10), count],
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: YbColors.line),
          for (final (i, w) in g.waits.indexed)
            if (book.customer(w.customerId) case final c?) ...[
              if (i > 0) Divider(height: 1, color: YbColors.line),
              _WaitPerson(group: g, wait: w, customer: c),
            ],
        ],
      ),
    );
  }
}

class _WaitPerson extends ConsumerWidget {
  const _WaitPerson({
    required this.group,
    required this.wait,
    required this.customer,
  });

  final WaitGroup group;
  final StockWait wait;
  final ShopCustomer customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        YbAvatar(initialsOf(customer.name), size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              YbFitText(
                customer.name,
                maxLines: 3,
                minSize: 12,
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
              Text(
                'Sejak ${formatLongDate(wait.createdAt)}',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              if (wait.notifiedAt != null && ybNarrow(context)) _told,
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (wait.notifiedAt == null)
          FilledButton(
            style: YbButtons.blue.merge(YbButtons.small),
            onPressed: () {
              final notifier = ref.read(customerBookProvider.notifier);
              showTellSheet(
                context,
                customer: customer,
                message: stockMessage(
                  group,
                  customer,
                  ref.read(ownShopProvider).shop!,
                ),
                after: 'Setelah ini ditandai sudah dikabari.',
                onSent: () => notifier.markWaitNotified(wait),
              );
            },
            child: Text('Kabari', semanticsLabel: 'Kabari ${customer.name}'),
          )
        else if (!ybNarrow(context))
          _told,
      ],
    ),
  );

  static const _told = YbStatusText('Sudah dikabari', tone: YbTagTone.success);
}

/// Orang yang menunggu satu barang: menghapus yang batal, dan menandai
/// barangnya sudah ada.
Future<void> _showWaiting(BuildContext context, WaitGroup group) =>
    showYbHalfSheet<void>(
      context,
      builder: (sheet, controller) => Consumer(
        builder: (_, ref, _) {
          final book = ref.watch(customerBookProvider);
          final notifier = ref.read(customerBookProvider.notifier);
          // Daftarnya ikut berkurang saat ada yang dihapus.
          final ids = {for (final w in group.waits) w.id};
          final waits = [
            for (final w in book.waits)
              if (ids.contains(w.id)) w,
          ];
          final product = group.product;
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              YbSheetTitle(
                group.item,
                subtitle: [
                  if (group.variant.isNotEmpty) group.variantText,
                  '${waits.length} orang menunggu',
                ].join(', '),
              ),
              const SizedBox(height: 8),
              for (final w in waits)
                if (book.customer(w.customerId) case final c?)
                  YbListRow(
                    flat: true,
                    leading: YbAvatar(initialsOf(c.name), size: 40),
                    title: c.name,
                    subtitle: 'Sejak ${formatLongDate(w.createdAt)}',
                    trailing: IconButton(
                      tooltip: 'Hapus ${c.name} dari daftar tunggu',
                      icon: Icon(Icons.close_rounded, color: YbColors.muted),
                      onPressed: () async {
                        final ok = await confirmDestructive(
                          sheet,
                          title: 'Hapus ${c.shortName} dari daftar tunggu?',
                          message:
                              '${c.shortName} tidak akan dikabari soal '
                              'barang ini.',
                          confirmLabel: 'Hapus',
                        );
                        if (!ok || !sheet.mounted) return;
                        final done = await saveRecord(
                          sheet,
                          () => notifier.deleteWait(w.id),
                        );
                        if (done && waits.length == 1 && sheet.mounted) {
                          Navigator.of(sheet).pop();
                        }
                      },
                    ),
                  ),
              const SizedBox(height: 16),
              if (product != null)
                FilledButton(
                  style: YbButtons.blue,
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    context.push('/toko-saya/produk/${product.id}');
                  },
                  child: const Text('Ubah stok produk'),
                )
              else
                FilledButton(
                  style: YbButtons.blue,
                  onPressed: () async {
                    final done = await saveRecord(
                      sheet,
                      () => notifier.markAvailable(group),
                    );
                    if (done && sheet.mounted) Navigator.of(sheet).pop();
                  },
                  child: const Text('Tandai sudah ada'),
                ),
            ],
          );
        },
      ),
    );

// ---------------- Cari pelanggan ----------------

class CustomerSearchPage extends ConsumerStatefulWidget {
  const CustomerSearchPage({super.key});

  @override
  ConsumerState<CustomerSearchPage> createState() => _CustomerSearchPageState();
}

class _CustomerSearchPageState extends ConsumerState<CustomerSearchPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(customerBookProvider);
    final found = [...book.search(_query.text)]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
        child: Column(
          children: [
            Container(
              color: YbColors.night,
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + 10,
                20,
                12,
              ),
              child: Row(
                children: [
                  YbNightIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: YbNightSearch(
                      controller: _query,
                      hint: 'Nama atau nomor',
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  ybScrollBottom(context),
                ),
                children: [
                  if (found.isEmpty)
                    YbEmptyState(
                      icon: Icons.person_search_outlined,
                      title: 'Pelanggan tidak ditemukan',
                      message: book.customers.isEmpty
                          ? 'Belum ada pelanggan yang dicatat.'
                          : 'Coba nama lain atau nomor WhatsApp-nya.',
                    )
                  else ...[
                    Text(
                      '${found.length} pelanggan',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    const SizedBox(height: 10),
                    YbPagedGroup(
                      key: ValueKey(_query.text),
                      items: found,
                      itemBuilder: (c) {
                        final last = book.lastString(c.id);
                        return YbListRow(
                          leading: YbAvatar(initialsOf(c.name), size: 40),
                          title: c.name,
                          subtitle: [
                            if (last != null)
                              '${last.item}, ${last.tensionText} lbs',
                            displayWhatsapp(c.phone),
                          ].join(' · '),
                          onTap: () =>
                              context.push('/toko-saya/pelanggan/${c.id}'),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
