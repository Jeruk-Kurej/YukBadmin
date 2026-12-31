import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/data/supabase_config.dart';
import '../../core/widgets/fit_text.dart' show YbFitLabel, YbFitText;
import '../../core/widgets/select_mark.dart';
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
        look: YbCardLook.edged,
        icon: Icons.groups_outlined,
        title: 'PB belum terdaftar',
        message: 'Paket PB muncul setelah PB-mu terdaftar.',
      );
    } else if (async.isLoading && !async.hasValue) {
      body = const YbLoading();
    } else if (async.hasError && !async.hasValue) {
      body = YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Paket belum bisa dimuat',
        message: 'Periksa koneksimu, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(pbPlusStatusProvider),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status!.plus) ...[
            const _PlusShortcuts(),
            const SizedBox(height: 28),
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
            const SizedBox(height: 28),
          ],
          const YbSectionTitle('Beda Gratis dan Plus'),
          const SizedBox(height: 10),
          _PlanTable(status),
          const SizedBox(height: 14),
          _PlanNotes(status),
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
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
            const SizedBox(height: 14),
            Text(
              s.plus ? 'PB Plus' : 'PB Gratis',
              style: YbText.hero(size: 32, color: YbColors.onNight),
            ),
            const SizedBox(height: 4),
            Text(
              s.plus
                  ? s.planUntil == null
                        ? 'Aktif'
                        : 'Berlaku sampai ${formatLongDate(s.planUntil!)}'
                              '${left == null ? '' : ' · $left hari lagi'}'
                  : 'Member aktif ${s.activeMembers} dari ${s.memberLimit}',
              style: YbText.body(
                size: 15,
                color: YbColors.onNight.withValues(alpha: 0.82),
              ),
            ),
            if (!s.plus) ...[
              const SizedBox(height: 12),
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
    final empty = YbColors.onNight.withValues(alpha: 0.2);
    for (var i = 0; i < n; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (width + gap), 0, width, size.height),
          const Radius.circular(2),
        ),
        Paint()..color = i < on ? color : empty,
      );
    }
  }

  @override
  bool shouldRepaint(_SlotPainter old) =>
      old.filled != filled || old.total != total || old.full != full;
}

/// Isi satu baris tabel: null berarti tidak termasuk, [_yes] berarti
/// termasuk, sisanya ditulis apa adanya.
typedef _PlanRow = ({String label, String? free, String? plus});

const _yes = 'ada';

/// Tabel beda Gratis dan Plus, hanya yang memang berbeda. Lajur Plus satu
/// warna dari atas ke bawah supaya isinya mudah diikuti.
class _PlanTable extends StatelessWidget {
  const _PlanTable(this.status);

  final PbPlusStatus status;

  @override
  Widget build(BuildContext context) {
    final c = status.config;
    final rows = <_PlanRow>[
      (label: 'Member aktif', free: '${c.memberLimit}', plus: 'Tanpa batas'),
      (label: 'Pengurus', free: '${c.managersFree}', plus: '${c.managersPlus}'),
      (
        label: 'Foto catatan dibaca AI',
        free: '${c.notesFree} foto',
        plus: 'Bebas',
      ),
      (label: 'Laporan kas dan grafik', free: null, plus: _yes),
      (label: 'Rekap kehadiran 90 hari', free: null, plus: _yes),
      (label: 'Ekspor laporan ke Excel', free: null, plus: _yes),
      (
        label: 'Pengingat iuran ke member',
        free: 'WhatsApp',
        plus: 'Otomatis di app',
      ),
      (label: 'Ikon app ikut berubah', free: null, plus: _yes),
      (label: 'Kabar iuran ke pengurus', free: null, plus: _yes),
      (label: 'Label PB Plus di samping nama', free: null, plus: _yes),
    ];
    final onLane = YbColors.onNight.withValues(alpha: 0.18);
    return YbCard(
      look: YbCardLook.edged,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, box) {
          final free = box.maxWidth * 0.23;
          final plus = box.maxWidth * 0.29;
          return Stack(
            children: [
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: plus,
                child: ColoredBox(
                  color: YbColors.isDark ? YbBrand.nightGlow : YbColors.night,
                ),
              ),
              Column(
                children: [
                  Row(
                    children: [
                      const Spacer(),
                      _planName('Gratis', free, current: !status.plus),
                      _planName(
                        'Plus',
                        plus,
                        current: status.plus,
                        onNight: true,
                      ),
                    ],
                  ),
                  for (final r in rows) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Container(height: 1, color: YbColors.line),
                        ),
                        Container(width: plus, height: 1, color: onLane),
                      ],
                    ),
                    Semantics(
                      container: true,
                      label:
                          '${r.label}. Gratis: ${r.free ?? 'tidak ada'}. '
                          'Plus: ${r.plus ?? 'tidak ada'}.',
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 11, 4, 11),
                              child: Text(
                                r.label,
                                style: YbText.body(size: 14),
                              ),
                            ),
                          ),
                          _planValue(r.free, free),
                          _planValue(r.plus, plus, onNight: true),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _planName(
    String name,
    double width, {
    required bool current,
    bool onNight = false,
  }) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              softWrap: false,
              style: YbText.display(
                size: 18,
                color: onNight ? YbColors.accent : YbColors.ink,
              ),
            ),
          ),
          // Baris kosong menjaga kedua nama tetap sejajar.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              current ? 'Paketmu' : ' ',
              style: YbText.body(
                size: 13,
                weight: FontWeight.w600,
                color: onNight ? YbColors.onNight : YbColors.muted,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  // Kata yang tidak muat mengecil, tidak patah, saat huruf HP dibesarkan.
  Widget _planText(String text, bool onNight) {
    final style = YbText.body(
      size: 14,
      weight: FontWeight.w700,
      color: onNight ? YbColors.onNight : YbColors.ink,
    );
    return text.contains(' ')
        ? YbFitText(
            text,
            maxLines: 3,
            minSize: 11,
            textAlign: TextAlign.center,
            style: style,
          )
        : YbFitLabel(text, style: style);
  }

  Widget _planValue(String? value, double width, {bool onNight = false}) =>
      SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(
            child: switch (value) {
              null => Icon(
                Icons.remove_rounded,
                size: 18,
                color: onNight ? YbColors.onNight : YbColors.control,
              ),
              _yes => Icon(
                Icons.check_rounded,
                size: 22,
                color: onNight ? YbColors.accent : YbColors.ink,
              ),
              final text => _planText(text, onNight),
            },
          ),
        ),
      );
}

/// Yang didapat kedua paket, dan cara member aktif dihitung.
class _PlanNotes extends StatelessWidget {
  const _PlanNotes(this.status);

  final PbPlusStatus status;

  @override
  Widget build(BuildContext context) {
    final c = status.config;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Dua-duanya bisa mencatat kehadiran dan iuran, melihat siapa yang '
          'belum bayar, dan tampil di Cari PB.',
          style: YbText.body(size: 14),
        ),
        const SizedBox(height: 8),
        Text(
          'Pengingat otomatis masuk ke HP member sampai lunas. Di Android, '
          'ikon app-nya ikut berubah kalau telat.',
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        const SizedBox(height: 8),
        Text(
          status.plus
              ? 'Foto AI dijaga sampai ${c.notesPlus} foto per bulan supaya '
                    'tidak disalahgunakan.'
              : '${c.notesFree} foto AI di PB Gratis untuk mencoba, sekali '
                    'saja. Di PB Plus sampai ${c.notesPlus} foto per bulan.',
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        if (!status.plus) ...[
          const SizedBox(height: 8),
          Text(
            'Member aktif adalah yang hadir minimal sekali dalam 30 hari '
            'terakhir. Kalau sudah ${c.memberLimit}, member baru masih '
            'diterima selama ${c.graceDays} hari. Member lama selalu bisa '
            'dicatat hadir.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        ],
      ],
    );
  }
}

/// Jalan pintas ke halaman yang hanya dimiliki PB Plus.
class _PlusShortcuts extends StatelessWidget {
  const _PlusShortcuts();

  @override
  Widget build(BuildContext context) => YbGroup(
    look: YbCardLook.edged,
    children: [
      YbListRow(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Laporan kas',
        subtitle: 'Masuk, keluar, dan perkiraannya per bulan',
        onTap: () => context.push('/kelola/laporan-kas'),
      ),
      YbListRow(
        icon: Icons.fact_check_outlined,
        title: 'Rekap kehadiran',
        subtitle: 'Ramainya tiap sesi dan siapa yang jarang datang',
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
        color: on ? YbColors.accentSoft : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          side: BorderSide(
            color: on ? YbDepth.popEdge : YbColors.line,
            width: on ? 2 : 1,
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: YbText.body(size: 15, weight: FontWeight.w600),
                      ),
                    ),
                    SelectMark(selected: on, single: true, size: 22),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    price,
                    softWrap: false,
                    style: YbText.score(size: 34),
                  ),
                ),
                if (extra != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    extra,
                    style: YbText.body(
                      size: 14,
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
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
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
