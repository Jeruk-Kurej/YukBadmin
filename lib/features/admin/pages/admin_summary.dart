import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart';
import '../../competition/state/competition_providers.dart';
import '../../gear/data/gear_models.dart' show Shop;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show SessionEvent, monthNames;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/data/moderation.dart' show AdminPb;
import '../../moderation/state/moderation_providers.dart' show adminPbsProvider;
import '../../payment/payment.dart';
import '../../payment/payment_log.dart';
import '../../shop/data/shop_offer.dart';
import '../state/admin_pb_news.dart' show plusLength;
import '../state/admin_seen.dart';
import '../widgets/admin_widgets.dart';

/// Angka Ringkasan admin untuk bulan berjalan.
class AdminSummary {
  const AdminSummary({
    required this.promoIncome,
    required this.shopIncome,
    required this.listedShops,
    required this.liveCompetitions,
    required this.waitingCompetitions,
    this.pbPlusIncome = 0,
    this.paidToday = 0,
  });

  /// Pembayaran yang lunas hari ini.
  final int paidToday;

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
  final paidToday = payments.value!
      .where((p) => thisMonth(p) && p.paidAt!.day == now.day)
      .length;
  return AsyncData(
    AdminSummary(
      promoIncome: income(PaymentKind.promosiLomba),
      shopIncome:
          income(PaymentKind.langgananToko) + income(PaymentKind.penawaranToko),
      pbPlusIncome:
          income(PaymentKind.pbPlusBulan) + income(PaymentKind.pbPlusTahun),
      paidToday: paidToday,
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

/// Pemasukan bulan ini di Akun mode Admin, lalu angka toko dan lombanya.
class AdminSummaryCard extends ConsumerWidget {
  const AdminSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminSummaryProvider);
    final now = ref.watch(nowProvider)();
    final local = ref.watch(supabaseClientProvider) == null;
    final seen = ref.watch(adminSeenProvider);
    final latest = [
      for (final p
          in ref.watch(paymentLogProvider).value ?? const <PaymentRecord>[])
        if (p.status == PaymentStatus.lunas) p.paidAt ?? p.createdAt,
    ].fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final s = async.value;
    final muted = YbText.body(size: 13, color: YbColors.muted);

    Widget count(String label, int value) => MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Text('$value', style: YbText.score(size: 25)),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pemasukan ${monthNames[now.month - 1]} ${now.year}',
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        const SizedBox(height: 2),
        if (s != null) ...[
          YbBigMoney(s.monthIncome, size: 58),
          const SizedBox(height: 2),
          Text(switch ((s.paidToday, s.monthIncome)) {
            (0, 0) => 'Belum ada pemasukan bulan ini.',
            (0, _) => 'Belum ada pembayaran baru hari ini.',
            (final n, _) => '$n pembayaran baru hari ini.',
          }, style: muted),
          if (local)
            Text(
              'Mode demo: dari pembayaran simulasi di perangkat ini.',
              style: muted,
            ),
        ] else if (async.hasError)
          Text(
            'Ringkasan gagal dimuat. Periksa koneksi, lalu buka lagi tab ini.',
            style: muted,
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: YbLoading()),
          ),
        const SizedBox(height: 14),
        Divider(height: 1, color: YbColors.line),
        const SizedBox(height: 14),
        YbGroup(
          children: [
            if (s != null) ...[
              count('Toko tampil', s.listedShops),
              count('Lomba tayang', s.liveCompetitions),
              count('Menunggu bayar', s.waitingCompetitions),
            ],
            YbListRow(
              icon: Icons.receipt_long_outlined,
              title: 'Riwayat pembayaran',
              subtitle: 'Lomba, paket toko, dan PB Plus',
              trailing: isAdminNews(seen, AdminSeen.payments, latest, now)
                  ? const YbNewDot()
                  : null,
              chevron: true,
              onTap: () => context.push('/admin/pembayaran'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Penawaran toko menurut id, untuk menyebut toko dan paketnya di riwayat
/// pembayaran. Mode lokal hanya mengenal penawaran untuk toko di HP ini.
final _offersProvider = FutureProvider.autoDispose<Map<String, ShopOffer>>((
  ref,
) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return {for (final o in ref.watch(ownShopProvider).offers) o.id: o};
  }
  final rows = await client
      .from('shop_offers')
      .select()
      .order('created_at', ascending: false)
      .limit(200);
  return {for (final o in rows.map(shopOfferFromRow)) o.id: o};
}, retry: (_, _) => null);

/// Yang dibayar: siapa, untuk apa, dan halaman adminnya.
typedef _Paid = ({String name, String what, String? route});

/// Semua pembayaran ke YukBadmin, dari hari ini lalu per bulan.
class PaymentHistoryPage extends ConsumerStatefulWidget {
  const PaymentHistoryPage({super.key});

  @override
  ConsumerState<PaymentHistoryPage> createState() => _PaymentHistoryPageState();
}

class _PaymentHistoryPageState extends ConsumerState<PaymentHistoryPage> {
  /// Keadaan sebelum halaman ini dibuka, supaya titik birunya tetap terlihat
  /// selama dibaca.
  late final _seen = ref.read(adminSeenProvider);

  @override
  void initState() {
    super.initState();
    _seen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(adminSeenProvider.notifier).mark(AdminSeen.payments);
      }
    });
  }

  static DateTime _at(PaymentRecord p) => p.paidAt ?? p.createdAt;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(paymentLogProvider);
    final now = ref.watch(nowProvider)();
    final competitions = {
      for (final c
          in ref.watch(competitionsProvider).value ?? const <Competition>[])
        c.id: c.title,
    };
    final shops = {
      for (final s in ref.watch(allShopsProvider).value ?? const <Shop>[])
        s.id: s.name,
    };
    final pbs = {
      for (final p in ref.watch(adminPbsProvider).value ?? const <AdminPb>[])
        p.id: p.name,
    };
    final offers = ref.watch(_offersProvider).value ?? const {};

    _Paid describe(PaymentRecord p) {
      _Paid known(String? name, String what, String route) => (
        name: name ?? what,
        what: name == null ? 'Sudah dihapus' : what,
        route: name == null ? null : route,
      );
      switch (p.kind) {
        case PaymentKind.promosiLomba:
          return known(
            competitions[p.refId],
            'Promosi lomba',
            '/admin/lomba/${p.refId}',
          );
        case PaymentKind.langgananToko:
          return known(
            shops[p.refId],
            'Langganan toko',
            '/admin/toko/${p.refId}',
          );
        case PaymentKind.penawaranToko:
          final offer = offers[p.refId];
          return known(
            shops[offer?.shopId],
            offer == null
                ? 'Paket toko'
                : 'Paket ${offer.plan.label}, ${offer.months} bulan',
            '/admin/toko/${offer?.shopId}',
          );
        case PaymentKind.pbPlusBulan || PaymentKind.pbPlusTahun:
          return known(
            pbs[p.refId],
            'PB Plus, ${plusLength(p.kind)}',
            '/admin/pb/${p.refId}',
          );
      }
    }

    final list = [...?async.value]..sort((a, b) => _at(b).compareTo(_at(a)));
    bool today(PaymentRecord p) => calendarDays(_at(p), now) == 0;
    final groups = <String, List<PaymentRecord>>{};
    for (final p in list) {
      final at = _at(p);
      final title = today(p)
          ? 'Baru'
          : '${monthNames[at.month - 1]} ${at.year}';
      (groups[title] ??= []).add(p);
    }

    AdminRow row(PaymentRecord p) {
      final paid = describe(p);
      final at = _at(p);
      return AdminRow(
        name: paid.name,
        subtitle: p.isDemo ? '${paid.what} · demo' : paid.what,
        amount: formatRupiahShort(p.amount).replaceFirst('Rp', ''),
        time: today(p)
            ? SessionEvent.hmOf(at)
            : '${at.day} ${monthNames[at.month - 1]}',
        pill: false,
        status: p.status == PaymentStatus.lunas ? null : p.status.label,
        tone: switch (p.status) {
          PaymentStatus.menunggu => YbTagTone.warning,
          PaymentStatus.gagal => YbTagTone.error,
          _ => YbTagTone.neutral,
        },
        news:
            p.status == PaymentStatus.lunas &&
            isAdminNews(_seen, AdminSeen.payments, at, now),
        onTap: paid.route == null ? null : () => context.push(paid.route!),
      );
    }

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Riwayat pembayaran',
          bottom: Text('Promosi lomba, paket toko, dan PB Plus.'),
        ),
        body: loadFailed(async) && !async.hasValue
            ? YbOffline(
                title: 'Riwayat gagal dimuat',
                onRetry: () => ref.invalidate(paymentLogProvider),
              )
            : async.hasValue && list.isEmpty
            ? const YbCourtEmpty(
                art: AdminEmptyArt(AdminArt.wallet),
                title: 'Belum ada pembayaran',
                message: 'Lomba, paket toko, dan PB Plus.',
              )
            : RefreshIndicator.adaptive(
                onRefresh: () async => ref.invalidate(paymentLogProvider),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    ybScrollBottom(context),
                  ),
                  children: [
                    if (!async.hasValue)
                      const YbListSkeleton(itemHeight: 88)
                    else
                      for (final (i, g) in groups.entries.indexed) ...[
                        if (i > 0) const SizedBox(height: 26),
                        AdminSectionTitle(
                          g.key,
                          note: g.key == 'Baru' ? 'Hari ini' : null,
                        ),
                        YbPagedGroup(
                          key: ValueKey(g.key),
                          items: g.value,
                          itemBuilder: row,
                        ),
                      ],
                  ],
                ),
              ),
      ),
    );
  }
}
