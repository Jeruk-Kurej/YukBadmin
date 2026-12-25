import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/fit_text.dart' show ybStacked;
import '../../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart';
import '../../competition/state/competition_providers.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show monthNames;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/payment_log.dart';

/// Angka Ringkasan admin untuk bulan berjalan.
class AdminSummary {
  const AdminSummary({
    required this.promoIncome,
    required this.shopIncome,
    required this.listedShops,
    required this.liveCompetitions,
    required this.waitingCompetitions,
    this.pbPlusIncome = 0,
  });

  final int promoIncome;
  final int shopIncome;
  final int listedShops;
  final int liveCompetitions;
  final int waitingCompetitions;

  /// Pemasukan PB Plus bulan ini.
  final int pbPlusIncome;

  int get monthIncome => promoIncome + shopIncome + pbPlusIncome;
}

final adminSummaryProvider = Provider<AsyncValue<AdminSummary>>((ref) {
  final payments = ref.watch(paymentLogProvider);
  final shops = ref.watch(allShopsProvider);
  final competitions = ref.watch(competitionsProvider);
  for (final a in [payments, shops, competitions]) {
    if (a.hasError && !a.hasValue) return AsyncError(a.error!, a.stackTrace!);
  }
  if (!payments.hasValue || !shops.hasValue || !competitions.hasValue) {
    return const AsyncLoading();
  }
  final now = ref.watch(nowProvider)();
  bool thisMonth(PaymentRecord p) {
    final at = p.paidAt;
    return p.status == PaymentStatus.lunas &&
        at != null &&
        at.year == now.year &&
        at.month == now.month;
  }

  int income(PaymentKind kind) => payments.value!
      .where((p) => p.kind == kind && thisMonth(p))
      .fold(0, (sum, p) => sum + p.amount);

  final comps = competitions.value!;
  return AsyncData(
    AdminSummary(
      promoIncome: income(PaymentKind.promosiLomba),
      shopIncome:
          income(PaymentKind.langgananToko) + income(PaymentKind.penawaranToko),
      pbPlusIncome:
          income(PaymentKind.pbPlusBulan) + income(PaymentKind.pbPlusTahun),
      listedShops: shops.value!.where((s) => s.isListed(now)).length,
      liveCompetitions: comps.where((c) => c.isPublic(now)).length,
      waitingCompetitions: comps
          .where(
            (c) =>
                c.status == CompetitionStatus.menungguBayar &&
                !c.isFinished(now),
          )
          .length,
    ),
  );
});

/// Kartu Ringkasan bulan ini di Akun mode Admin.
class AdminSummaryCard extends ConsumerWidget {
  const AdminSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminSummaryProvider);
    final now = ref.watch(nowProvider)();
    final local = ref.watch(supabaseClientProvider) == null;
    final month = '${monthNames[now.month - 1]} ${now.year}';

    Widget stat(String value, String label) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: YbText.score(size: 22, color: YbColors.onNight)),
        Text(
          label,
          style: YbText.body(
            size: 12,
            color: YbColors.onNight.withValues(alpha: 0.75),
          ),
        ),
      ],
    );

    final Widget body;
    if (async.hasError) {
      body = Text(
        'Ringkasan gagal dimuat. Periksa koneksi, lalu buka lagi tab ini.',
        style: YbText.body(
          size: 14,
          color: YbColors.onNight.withValues(alpha: 0.75),
        ),
      );
    } else if (!async.hasValue) {
      body = Center(child: YbLoading(color: YbColors.onNight));
    } else {
      final s = async.value!;
      final stats = [
        stat('${s.listedShops}', 'Toko tampil'),
        stat('${s.liveCompetitions}', 'Lomba tayang'),
        stat('${s.waitingCompetitions}', 'Menunggu bayar'),
      ];
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatRupiah(s.monthIncome),
            style: YbText.score(size: 30, color: YbColors.accent),
          ),
          const SizedBox(height: 2),
          Text(
            s.monthIncome == 0
                ? 'Belum ada pemasukan bulan ini.'
                : 'Promosi lomba ${formatRupiah(s.promoIncome)} · '
                      'Langganan toko ${formatRupiah(s.shopIncome)}'
                      '${s.pbPlusIncome > 0 ? ' · PB Plus ${formatRupiah(s.pbPlusIncome)}' : ''}',
            style: YbText.body(
              size: 13,
              color: YbColors.onNight.withValues(alpha: 0.75),
            ),
          ),
          if (local) ...[
            const SizedBox(height: 2),
            Text(
              'Mode demo: dari pembayaran simulasi di perangkat ini.',
              style: YbText.body(
                size: 12,
                color: YbColors.onNight.withValues(alpha: 0.75),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: YbBrand.nightRaised),
          const SizedBox(height: 14),
          if (ybStacked(context))
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: stats,
            )
          else
            Row(children: [for (final s in stats) Expanded(child: s)]),
        ],
      );
    }

    return YbCard(
      look: YbCardLook.board,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Ringkasan $month',
              style: YbText.body(
                size: 13,
                weight: FontWeight.w600,
                color: YbColors.onNight.withValues(alpha: 0.75),
              ),
            ),
          ),
          const SizedBox(height: 6),
          body,
        ],
      ),
    );
  }
}

/// Semua pembayaran ke YukBadmin, terbaru dulu.
class PaymentHistoryPage extends ConsumerWidget {
  const PaymentHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(paymentLogProvider);
    final competitions = ref.watch(competitionsProvider).value ?? const [];
    final shops = ref.watch(allShopsProvider).value ?? const [];
    final list = async.value ?? const <PaymentRecord>[];

    String nameOf(PaymentRecord p) =>
        switch (p.kind) {
          PaymentKind.promosiLomba =>
            competitions.where((c) => c.id == p.refId).firstOrNull?.title,
          PaymentKind.langgananToko =>
            shops.where((s) => s.id == p.refId).firstOrNull?.name,
          PaymentKind.penawaranToko => null,
          PaymentKind.pbPlusBulan || PaymentKind.pbPlusTahun => null,
        } ??
        p.kind.label;

    YbTagTone tone(PaymentStatus s) => switch (s) {
      PaymentStatus.lunas => YbTagTone.success,
      PaymentStatus.menunggu => YbTagTone.pending,
      PaymentStatus.gagal => YbTagTone.error,
      PaymentStatus.kedaluwarsa => YbTagTone.neutral,
    };

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Riwayat pembayaran',
          bottom: Text('Promosi lomba, paket toko, dan PB Plus.'),
        ),
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator.adaptive(
            onRefresh: () async => ref.invalidate(paymentLogProvider),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 20, 16, ybScrollBottom(context)),
              children: [
                if (async.isLoading && !async.hasValue)
                  const YbListSkeleton(itemHeight: 88)
                else if (async.hasError && !async.hasValue)
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.cloud_off_outlined,
                    title: 'Riwayat gagal dimuat',
                    message: 'Periksa koneksi internet, lalu coba lagi.',
                    actionLabel: 'Coba lagi',
                    onAction: () => ref.invalidate(paymentLogProvider),
                  )
                else if (list.isEmpty)
                  const YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.receipt_long_outlined,
                    title: 'Belum ada pembayaran',
                    message:
                        'Pembayaran promosi lomba, paket toko, dan PB Plus '
                        'muncul di sini.',
                  )
                else
                  YbGroup(
                    children: [
                      for (final p in list)
                        YbListRow(
                          icon: p.kind == PaymentKind.promosiLomba
                              ? Icons.emoji_events_outlined
                              : Icons.storefront_outlined,
                          title: nameOf(p),
                          subtitle:
                              '${p.kind.label} · '
                              '${competitionDateRange(p.createdAt, p.createdAt)}'
                              '${p.isDemo ? ' · demo' : ''}',
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatRupiah(p.amount),
                                style: YbText.body(
                                  size: 14,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              YbTag(p.status.label, tone: tone(p.status)),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
