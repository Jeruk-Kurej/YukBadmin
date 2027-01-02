import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/data/supabase_config.dart';
import '../../core/widgets/court_scene.dart' show YbNetStrip;
import '../../core/widgets/money.dart';
import '../../core/widgets/offline.dart';
import '../../core/widgets/plan_table.dart';
import '../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightBar, YbSheetHeader;
import '../../core/widgets/yb_widgets.dart';
import '../competition/data/competition_models.dart' show shortDate;
import '../manage/data/manage_models.dart' show formatLongDate;
import '../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout;
import '../manage/state/manage_providers.dart';
import '../payment/payment.dart';
import '../payment/payment_log.dart';
import '../payment/pending_payments.dart';
import '../payment/purchase_channel.dart';
import 'pb_plus_models.dart';
import 'pb_plus_providers.dart';

/// Gerbang bayar PB Plus: Midtrans kalau memakai Supabase, pembayaran demo di
/// mode lokal (dicatat sebesar harga paket supaya Ringkasan admin memakai
/// angka sungguhan dari app).
final pbPlusPaymentGatewayProvider = Provider<PaymentGateway>((ref) {
  if (ref.watch(supabaseClientProvider) != null) {
    return ref.watch(paymentGatewayProvider);
  }
  return DemoPaymentGateway(
    onPaid: (kind, refId) {
      final config =
          ref.read(pbPlusConfigProvider).value ?? PbPlusConfig.fallback;
      final period = PbPlusPeriod.values.firstWhere((p) => p.kind == kind);
      return ref
          .read(paymentLogProvider.notifier)
          .recordDemo(kind, refId, amount: period.price(config));
    },
  );
});

/// Halaman Paket PB: paket yang berlaku di kepala biru malam, harganya paling
/// atas, lalu tabel beda Gratis dan Plus. Tombol bayarnya di bawah layar.
class PbPlusPage extends ConsumerStatefulWidget {
  const PbPlusPage({super.key});

  @override
  ConsumerState<PbPlusPage> createState() => _PbPlusPageState();
}

class _PbPlusPageState extends ConsumerState<PbPlusPage> {
  bool _busy = false;
  PbPlusPeriod _period = PbPlusPeriod.bulan;

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pay(PbPlusPeriod period, String pbId) async {
    setState(() => _busy = true);
    final status = ref.read(pbPlusStatusProvider).value;
    // Pembayaran sebelumnya sudah masuk, jadi yang ini ditunggu dari awal.
    if (_extended(period, pbId, status)) {
      ref.read(pendingPaymentsProvider.notifier).done(period.kind, pbId);
    }
    try {
      final outcome = await ref
          .read(pbPlusPaymentGatewayProvider)
          .start(period.kind, pbId);
      if (!mounted) return;
      switch (outcome) {
        case PaymentPaid():
          ref
              .read(manageProvider.notifier)
              .extendPlusLocal(period.months, ref.read(nowProvider)());
          ref.invalidate(pbPlusStatusProvider);
          _say('Pembayaran berhasil. PB Plus aktif.');
        case PaymentPending():
          ref
              .read(pendingPaymentsProvider.notifier)
              .start(period.kind, pbId, until: status?.planUntil);
        case PaymentFailed(:final message):
          _say(message);
      }
    } on Object {
      if (mounted) _say('Pembayaran gagal dimulai. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pembayarannya sudah masuk: PB Plus berlaku lebih lama dari sebelum
  /// membayar. Yang memperpanjang sudah Plus sejak awal, jadi status Plus
  /// saja belum berarti lunas.
  bool _extended(PbPlusPeriod period, String pbId, PbPlusStatus? status) {
    final until = status?.planUntil;
    if (status?.plus != true || until == null) return false;
    final before = ref
        .read(pendingPaymentsProvider.notifier)
        .of(period.kind, pbId)
        ?.until;
    return before == null || until.isAfter(before);
  }

  Future<void> _check(PbPlusPeriod period, String pbId) async {
    setState(() => _busy = true);
    try {
      await ref.read(pbPlusPaymentGatewayProvider).check(period.kind, pbId);
      await ref.read(manageProvider.notifier).reloadFromServer();
      ref.invalidate(pbPlusStatusProvider);
      final status = await ref.read(pbPlusStatusProvider.future);
      if (!mounted) return;
      if (_extended(period, pbId, status)) {
        ref.read(pendingPaymentsProvider.notifier).done(period.kind, pbId);
        _say('Pembayaran diterima. PB Plus aktif.');
      } else {
        _say(
          'Pembayaran belum kami terima. Selesaikan di halaman Midtrans, '
          'lalu cek lagi.',
        );
      }
    } on Object {
      if (mounted) _say('Gagal memeriksa. Periksa koneksi, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pb = ref.watch(manageProvider.select((s) => s.pb));
    final async = ref.watch(pbPlusStatusProvider);
    final now = ref.watch(nowProvider)();
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.pbPlusBulan)) ==
        PurchaseChannel.inApp;
    final demo = ref.watch(pbPlusPaymentGatewayProvider).isDemo;

    final status = pb == null ? null : async.value;
    final pending = ref.watch(pendingPaymentsProvider);
    final waiting = pb == null || pending.isEmpty
        ? null
        : PbPlusPeriod.values
              .where(
                (p) =>
                    ref
                        .read(pendingPaymentsProvider.notifier)
                        .has(p.kind, pb.id) &&
                    !_extended(p, pb.id, status),
              )
              .firstOrNull;
    final Widget body;
    if (pb == null) {
      body = const YbEmptyState(
        icon: Icons.groups_outlined,
        title: 'PB belum terdaftar',
        message: 'Paket PB muncul setelah PB-mu terdaftar.',
      );
    } else if (async.isLoading && !async.hasValue) {
      body = const YbLoading();
    } else if (async.hasError && !async.hasValue) {
      body = YbOffline(onRetry: () => ref.invalidate(pbPlusStatusProvider));
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status!.plus) ...[
            const _PlusShortcuts(),
            const SizedBox(height: 22),
          ],
          if (canBuy) ...[
            YbSectionTitle(status.plus ? 'Perpanjang' : 'Naik ke PB Plus'),
            const SizedBox(height: 10),
            if (waiting != null)
              _WaitingPayment(
                onReopen: _busy ? null : () => _pay(waiting, pb.id),
                onChooseAgain: _busy
                    ? null
                    : () => ref
                          .read(pendingPaymentsProvider.notifier)
                          .done(waiting.kind, pb.id),
              )
            else
              _PeriodPicker(
                config: status.config,
                selected: _period,
                onChanged: _busy ? null : (p) => setState(() => _period = p),
              ),
            if (demo) ...[
              const SizedBox(height: 10),
              Text(
                'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
            const SizedBox(height: 24),
          ],
          if (!status.plus) ...[
            const YbSectionTitle('Beda Gratis dan Plus'),
            const SizedBox(height: 10),
            _planTable(status.config),
            const SizedBox(height: 14),
            Text(
              'Kehadiran, iuran, dan tampil di Cari PB ada di keduanya.',
              style: YbText.label(),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Paket PB',
        back: true,
        child: YbGlassBottomLayout(
          bar: pb == null || status == null || !canBuy
              ? null
              : BottomActionBar(
                  children: [
                    Expanded(
                      child: switch (waiting) {
                        final waiting? => FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _check(waiting, pb.id),
                          child: const Text('Cek status'),
                        ),
                        null => FilledButton(
                          onPressed: _busy ? null : () => _pay(_period, pb.id),
                          child: Text(
                            '${status.plus ? 'Perpanjang' : 'Bayar'} '
                            '${formatRupiah(_period.price(status.config))}',
                          ),
                        ),
                      },
                    ),
                  ],
                ),
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: [
                _PlanHeader(status: status, now: now),
                const YbNetStrip(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: body,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kepala: paket yang sedang berlaku. PB Gratis melihat berapa tempat member
/// aktif yang sudah terisi, PB Plus melihat sampai kapan paketnya.
class _PlanHeader extends StatelessWidget {
  const _PlanHeader({required this.status, required this.now});

  final PbPlusStatus? status;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final left = s?.daysLeft(now);
    final until = s?.graceUntil;
    return YbSheetHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbNightBar(title: 'Paket PB'),
          if (s != null) ...[
            Text(
              s.plus
                  ? s.planUntil == null
                        ? 'PB Plus'
                        : 'PB Plus, berlaku sampai '
                              '${formatLongDate(s.planUntil!)}'
                  : 'PB Gratis, member aktif',
              style: YbText.body(color: YbBrand.nightMuted),
            ),
            const SizedBox(height: 4),
            if (s.plus)
              left == null
                  ? Text(
                      'Aktif',
                      style: YbText.score(size: 64, color: YbColors.accent),
                    )
                  : YbBigCount(left, 'hari lagi', color: YbColors.accent)
            else ...[
              YbBigCount(
                s.activeMembers,
                'dari ${s.memberLimit}',
                unitColor: YbBrand.nightMuted,
              ),
              const SizedBox(height: 10),
              CustomPaint(
                size: const Size(double.infinity, 14),
                painter: _SlotPainter(
                  filled: s.activeMembers,
                  total: s.memberLimit,
                  full: s.atLimit,
                ),
              ),
            ],
            if (s.blocked || s.atLimit && until != null) ...[
              const SizedBox(height: 12),
              Text(
                s.blocked
                    ? 'Penerimaan member baru ditahan. Naik ke PB Plus untuk '
                          'menerimanya lagi.'
                    : 'Batas tercapai. Member baru masih diterima sampai '
                          '${shortDate(until!)}.',
                style: YbText.body(
                  size: 14,
                  weight: FontWeight.w600,
                  color: s.blocked
                      ? YbPalette.dark.error
                      : YbPalette.dark.warning,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Satu kotak kecil untuk tiap tempat member aktif, supaya sisa tempatnya
/// kelihatan. Batas yang besar diringkas jadi paling banyak 60 kotak.
class _SlotPainter extends CustomPainter {
  const _SlotPainter({
    required this.filled,
    required this.total,
    required this.full,
  });

  final int filled;
  final int total;
  final bool full;

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) return;
    final n = math.min(total, 60);
    final on = (filled / total * n).ceil().clamp(0, n);
    const gap = 3.0;
    final width = (size.width - gap * (n - 1)) / n;
    final color = full ? YbPalette.dark.warning : YbColors.accent;
    const empty = YbBrand.nightRaised;
    for (var i = 0; i < n; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (width + gap), 0, width, size.height),
          const Radius.circular(1),
        ),
        Paint()..color = i < on ? color : empty,
      );
    }
  }

  @override
  bool shouldRepaint(_SlotPainter old) =>
      old.filled != filled || old.total != total || old.full != full;
}

/// Tabel beda Gratis dan Plus.
Widget _planTable(PbPlusConfig c) => PlanTable(
  columns: const [(name: 'Gratis', price: null), (name: 'Plus', price: null)],
  rows: [
    (label: 'Member aktif', values: ['${c.memberLimit}', 'Tanpa batas']),
    (label: 'Pengurus', values: ['${c.managersFree}', '${c.managersPlus}']),
    for (final label in const [
      'Laporan kas dan grafik',
      'Rekap kehadiran 90 hari',
      'Ekspor laporan ke Excel',
    ])
      (label: label, values: const [null, planYes]),
    (
      label: 'Pengingat iuran ke member',
      values: const ['WhatsApp', 'Otomatis'],
    ),
    for (final label in const [
      'Ikon app ikut berubah',
      'Kabar iuran ke pengurus',
      'Label PB Plus',
    ])
      (label: label, values: const [null, planYes]),
  ],
);

/// Jalan pintas ke halaman yang hanya dimiliki PB Plus.
class _PlusShortcuts extends StatelessWidget {
  const _PlusShortcuts();

  @override
  Widget build(BuildContext context) => YbGroup(
    children: [
      YbListRow(
        icon: Icons.insights_rounded,
        title: 'Laporan kas',
        subtitle: 'Masuk, keluar, dan perkiraan',
        onTap: () => context.push('/kelola/laporan-kas'),
      ),
      YbListRow(
        icon: Icons.fact_check_outlined,
        title: 'Rekap kehadiran',
        subtitle: 'Siapa yang rajin dan jarang datang',
        onTap: () => context.push('/kelola/rekap-kehadiran'),
      ),
    ],
  );
}

/// Dua pilihan masa berlaku berdampingan. Tombol bayarnya ada di bilah bawah.
class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({
    required this.config,
    required this.selected,
    required this.onChanged,
  });

  final PbPlusConfig config;
  final PbPlusPeriod selected;
  final ValueChanged<PbPlusPeriod>? onChanged;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final p in PbPlusPeriod.values) Expanded(child: _tile(p)),
      ],
    ),
  );

  Widget _tile(PbPlusPeriod p) {
    final on = p == selected;
    final name = p == PbPlusPeriod.bulan ? '1 bulan' : '1 tahun';
    final price = formatRupiah(p.price(config));
    final free = p == PbPlusPeriod.tahun ? config.yearFreeMonths : 0;
    final extra = free > 0 ? 'Gratis $free bulan' : null;
    final tap = onChanged == null ? null : () => onChanged!(p);
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: on,
      label: [name, price, ?extra].join(', '),
      excludeSemantics: true,
      onTap: tap,
      child: Material(
        color: YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.md),
          side: BorderSide(
            color: on ? YbColors.primary : YbColors.line,
            width: on ? 2.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    price,
                    softWrap: false,
                    style: YbText.score(size: 33),
                  ),
                ),
                if (extra != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    extra,
                    style: YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: YbColors.success,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Halaman Midtrans sudah dibuka dan belum dipastikan lunas.
class _WaitingPayment extends StatelessWidget {
  const _WaitingPayment({required this.onReopen, required this.onChooseAgain});

  final VoidCallback? onReopen;

  /// Kembali memilih lama langganan.
  final VoidCallback? onChooseAgain;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Selesaikan pembayaran di halaman Midtrans, lalu tekan Cek status.',
          style: YbText.body(size: 15),
        ),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onReopen,
          child: const Text('Buka lagi halaman bayar'),
        ),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onChooseAgain,
          child: const Text('Pilih ulang'),
        ),
      ],
    ),
  );
}
