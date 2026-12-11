import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/data/supabase_config.dart';
import '../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../core/widgets/yb_widgets.dart';
import '../competition/data/competition_models.dart' show shortDate;
import '../manage/pages/manage_widgets.dart' show PageHeader;
import '../manage/state/manage_providers.dart';
import '../payment/payment.dart';
import '../payment/payment_log.dart';
import '../payment/purchase_channel.dart';
import 'pb_plus_models.dart';
import 'pb_plus_providers.dart';
import 'pb_plus_widgets.dart';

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

/// Halaman Paket PB: status paket, member aktif dibanding batas,
/// perbandingan Gratis dan Plus, dan tombol bayar.
class PbPlusPage extends ConsumerStatefulWidget {
  const PbPlusPage({super.key});

  @override
  ConsumerState<PbPlusPage> createState() => _PbPlusPageState();
}

class _PbPlusPageState extends ConsumerState<PbPlusPage> {
  bool _busy = false;

  /// Halaman Midtrans sudah dibuka dan belum dipastikan lunas.
  PbPlusPeriod? _waiting;

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pay(PbPlusPeriod period, String pbId) async {
    setState(() => _busy = true);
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
          setState(() => _waiting = period);
        case PaymentFailed(:final message):
          _say(message);
      }
    } on Object {
      if (mounted) _say('Pembayaran gagal dimulai. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check(PbPlusPeriod period, String pbId) async {
    setState(() => _busy = true);
    try {
      await ref.read(pbPlusPaymentGatewayProvider).check(period.kind, pbId);
      await ref.read(manageProvider.notifier).reloadFromServer();
      ref.invalidate(pbPlusStatusProvider);
      final status = await ref.read(pbPlusStatusProvider.future);
      if (!mounted) return;
      if (status?.plus == true) {
        setState(() => _waiting = null);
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

    Widget body;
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
      final status = async.value!;
      body = _Content(
        status: status,
        now: now,
        busy: _busy,
        canBuy: canBuy,
        demo: demo,
        waiting: _waiting,
        onPay: (p) => _pay(p, pb.id),
        onCheck: (p) => _check(p, pb.id),
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Paket PB',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context)),
            children: [
              const PageHeader(title: 'Paket PB'),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.status,
    required this.now,
    required this.busy,
    required this.canBuy,
    required this.demo,
    required this.waiting,
    required this.onPay,
    required this.onCheck,
  });

  final PbPlusStatus status;
  final DateTime now;
  final bool busy;
  final bool canBuy;
  final bool demo;
  final PbPlusPeriod? waiting;
  final void Function(PbPlusPeriod) onPay;
  final void Function(PbPlusPeriod) onCheck;

  @override
  Widget build(BuildContext context) {
    final c = status.config;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusCard(status: status, now: now),
        const SizedBox(height: 20),
        const YbSectionTitle('Gratis dan Plus'),
        const SizedBox(height: 8),
        YbCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Compare(
                'Member aktif',
                'Sampai ${c.memberLimit}',
                'Tanpa batas',
              ),
              _Compare(
                'Pengurus',
                '${c.managersFree} orang',
                'Sampai ${c.managersPlus} orang',
              ),
              const _Compare(
                'Kehadiran',
                'Catat manual',
                'Plus rekap per member',
              ),
              const _Compare(
                'Iuran',
                'Catat siapa sudah bayar',
                'Pengingat otomatis, laporan kas, ekspor',
              ),
              const _Compare(
                'Cari PB, jadwal, kuota',
                'Ya',
                'Ya, dengan label PB Plus',
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Member aktif adalah member yang hadir minimal sekali dalam 30 hari '
          'terakhir. Kalau PB Gratis mencapai batas, member baru masih '
          'diterima selama ${c.graceDays} hari. Kehadiran member yang sudah '
          'ada tidak pernah diblokir.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        const SizedBox(height: 20),
        if (canBuy) ...[
          YbSectionTitle(status.plus ? 'Perpanjang' : 'Naik ke PB Plus'),
          const SizedBox(height: 8),
          if (demo)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
                style: YbText.body(size: 12, color: YbColors.muted),
              ),
            ),
          if (waiting != null) ...[
            Text(
              'Selesaikan pembayaran di halaman Midtrans, lalu tekan Cek '
              'status.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : () => onCheck(waiting!),
              child: const Text('Cek status'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : () => onPay(waiting!),
              child: const Text('Buka lagi halaman bayar'),
            ),
          ] else ...[
            FilledButton(
              onPressed: busy ? null : () => onPay(PbPlusPeriod.bulan),
              child: Text(
                '${status.plus ? 'Perpanjang' : 'Bayar'} '
                '${formatRupiah(c.priceMonth)} untuk 1 bulan',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : () => onPay(PbPlusPeriod.tahun),
              child: Text(
                '${formatRupiah(c.priceYear)} untuk 1 tahun'
                '${c.yearFreeMonths > 0 ? ' (gratis ${c.yearFreeMonths} bulan)' : ''}',
              ),
            ),
          ],
        ],
        if (status.plus) ...[
          const SizedBox(height: 20),
          const YbSectionTitle('Fitur PB Plus'),
          const SizedBox(height: 8),
          YbGroup(
            children: [
              YbListRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Laporan kas bulanan',
                subtitle: 'Tagihan, lunas, dan belum lunas per bulan',
                onTap: () => context.push('/kelola/laporan-kas'),
              ),
              YbListRow(
                icon: Icons.fact_check_outlined,
                title: 'Rekap kehadiran',
                subtitle: 'Berapa kali tiap member hadir',
                onTap: () => context.push('/kelola/rekap-kehadiran'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.now});

  final PbPlusStatus status;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final left = status.daysLeft(now);
    final progress = status.memberLimit == 0
        ? 0.0
        : (status.activeMembers / status.memberLimit).clamp(0.0, 1.0);
    final until = status.graceUntil;
    return YbCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  status.plus ? 'PB Plus' : 'PB Gratis',
                  style: YbText.display(size: 22),
                ),
              ),
              if (status.plus) const PlusBadge(),
            ],
          ),
          const SizedBox(height: 4),
          if (status.plus && status.planUntil != null)
            Text(
              'Berlaku sampai ${shortDate(status.planUntil!)}'
              '${left == null ? '' : ' · $left hari lagi'}',
              style: YbText.body(size: 14, color: YbColors.muted),
            )
          else
            Text(
              'Member aktif ${status.activeMembers} dari ${status.memberLimit}',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
          if (!status.plus) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.pill),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                color: status.atLimit ? YbColors.warning : YbColors.primary,
                backgroundColor: YbColors.line,
              ),
            ),
          ],
          if (status.blocked) ...[
            const SizedBox(height: 12),
            Text(
              'Penerimaan member baru ditahan. Naik ke PB Plus untuk '
              'menerimanya lagi.',
              style: YbText.body(
                size: 13,
                color: YbColors.error,
                weight: FontWeight.w600,
              ),
            ),
          ] else if (status.atLimit && until != null) ...[
            const SizedBox(height: 12),
            Text(
              'Batas tercapai. Member baru masih diterima sampai '
              '${shortDate(until)}.',
              style: YbText.body(
                size: 13,
                color: YbColors.warning,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare(this.label, this.free, this.plus, {this.last = false});

  final String label;
  final String free;
  final String plus;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: YbText.body(size: 14, weight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(
            'Gratis: $free',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          Text(
            'Plus: $plus',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      ),
    );
  }
}
