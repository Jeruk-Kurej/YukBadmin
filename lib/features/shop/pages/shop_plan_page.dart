import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/local_store.dart';
import '../../../core/widgets/court_scene.dart' show YbNetStrip;
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/plan_table.dart';
import '../../../core/widgets/select_mark.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show FieldError, LabeledField, confirmDestructive;
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/pages/close_shop_page.dart' show ShopStanding;
import '../../pb/state/providers.dart' show accountCacheKey;
import '../../payment/payment.dart' show PaymentKind;
import '../../payment/purchase_channel.dart';
import '../data/customer_models.dart' show freeServicesPerMonth;
import '../data/shop_offer.dart';
import 'subscription_card.dart';

/// Ringkasan paket toko dalam satu baris, untuk baris "Paket toko" di Akun
/// dan tab Produk. `needsAction` bernilai true kalau toko perlu melakukan
/// sesuatu (membayar penawaran, mengajukan ulang, memperpanjang).
({String text, bool needsAction}) shopPlanSummary(
  OwnShopState own,
  DateTime now,
) {
  final shop = own.shop;
  if (shop == null) return (text: 'Belum aktif', needsAction: false);
  if (own.teamOffer(now) != null) {
    return (text: 'Penawaran menunggu dibayar', needsAction: true);
  }
  if (shop.status == ShopStatus.ditolak) {
    return (text: 'Pengajuan ditolak, ajukan ulang', needsAction: true);
  }
  if (shop.status == ShopStatus.menungguTinjauan) {
    return (text: 'Pengajuan sedang ditinjau', needsAction: false);
  }
  if (shop.status != ShopStatus.aktif) {
    return (text: 'Belum aktif', needsAction: false);
  }
  if (!shop.isSubscribed(now)) {
    return (text: 'Paket sudah habis', needsAction: true);
  }
  final paid = latestPaidOffer(own.offers);
  final label = paid?.plan.label ?? 'Paket aktif';
  if (paid != null && isTrialOffer(paid)) {
    return (text: '$label · Masa coba', needsAction: false);
  }
  final until = shop.subscribedUntil;
  return (
    text: until == null ? label : '$label · sampai ${shortDate(until)}',
    needsAction: false,
  );
}

/// Toko yang belum berlangganan melihat paywall dulu. Kalau ada yang harus
/// segera dilakukan (membayar penawaran atau mengajukan ulang), langsung ke
/// halaman Paket toko.
bool showShopPaywall(OwnShopState own, DateTime now) {
  final shop = own.shop;
  if (shop == null || shop.status == ShopStatus.ditolak) return false;
  if (own.teamOffer(now) != null) return false;
  // Yang paketnya habis tinggal memperpanjang.
  if (renewablePlan(own.offers) != null) return false;
  return !shop.isSubscribed(now);
}

/// Membuka halaman yang cocok dengan keadaan tokonya: pengajuan yang ditolak,
/// perkenalan paket, atau Paket toko.
void openShopPlan(BuildContext context, OwnShopState own, DateTime now) =>
    context.push(
      own.shop?.status == ShopStatus.ditolak
          ? '/toko-saya/pengajuan'
          : showShopPaywall(own, now)
          ? '/toko-saya/kenalan'
          : '/toko-saya/paket',
    );

/// Baris "Paket toko" yang membuka halaman Paket toko.
class ShopPlanRow extends ConsumerWidget {
  const ShopPlanRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final now = ref.watch(nowProvider)();
    final summary = shopPlanSummary(own, now);
    final intro = showShopPaywall(own, now);
    return YbListRow(
      icon: Icons.workspace_premium_outlined,
      iconTone: summary.needsAction ? YbTagTone.warning : YbTagTone.primarySoft,
      title: 'Paket toko',
      subtitle: summary.text,
      // Toko yang belum berlangganan ditandai dulu sebelum ditekan. Selama
      // pengajuannya ditinjau belum ada yang bisa diaktifkan.
      trailing: intro && own.shop?.status != ShopStatus.menungguTinjauan
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const YbTag('Aktifkan', tone: YbTagTone.accent),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: YbColors.muted,
                  size: 22,
                ),
              ],
            )
          : null,
      onTap: () => openShopPlan(context, own, now),
    );
  }
}

/// Halaman Paket toko di Akun: rak berisi produk yang tampil, penawaran dari
/// tim beserta tombol bayarnya, dan paket lain yang bisa diminta. Toko tidak
/// memilih paket sendiri; harga disepakati lewat penawaran admin.
class ShopPlanPage extends ConsumerWidget {
  const ShopPlanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    final now = ref.watch(nowProvider)();
    final hidden =
        shop != null &&
        (shop.hidden || ref.watch(hiddenShopsProvider).contains(shop.id));
    final running =
        shop != null &&
        !hidden &&
        shop.status == ShopStatus.aktif &&
        shop.isSubscribed(now);
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Paket toko',
          bottom: running ? _RunningPlan(own: own, now: now) : null,
        ),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
            children: [
              if (running) const YbNetStrip(),
              Padding(
                padding: EdgeInsets.fromLTRB(20, running ? 14 : 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (shop == null)
                      const ShopUnavailable()
                    else ...[
                      const ShopStanding(),
                      const ShopSubscriptionCard(),
                      if (shop.status != ShopStatus.ditolak &&
                          !hidden &&
                          shop.deleteAt == null)
                        const _PlanRequest(),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paket yang sedang berlaku, di kepala halaman: sisa harinya dan berapa
/// tempat produk yang sudah terisi.
class _RunningPlan extends StatelessWidget {
  const _RunningPlan({required this.own, required this.now});

  final OwnShopState own;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final shop = own.shop!;
    final paid = latestPaidOffer(own.offers);
    final until = shop.subscribedUntil;
    // Dibulatkan ke atas, sama dengan hitungan PB Plus.
    final left = until == null
        ? 0
        : (until.difference(now).inHours / 24).ceil();
    final shown = own.products.length.clamp(0, shop.maxProducts);
    final stored = own.products.length - shown;
    final small = YbText.body(size: 14, color: YbBrand.nightMuted);
    final name = paid == null ? 'Paket aktif' : 'Paket ${paid.plan.label}';
    final trial = paid != null && isTrialOffer(paid);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          until == null
              ? name
              : '$name${trial ? ', masa coba' : ''} sampai '
                    '${formatLongDate(until)}',
          textAlign: TextAlign.start,
          style: small,
        ),
        if (left > 0) YbBigCount(left, 'hari lagi', color: YbColors.accent),
        const SizedBox(height: 12),
        _Slots(filled: shown, total: shop.maxProducts),
        const SizedBox(height: 10),
        Text(
          '$shown dari ${shop.maxProducts} produk tampil di Perlengkapan',
          textAlign: TextAlign.start,
          style: small.copyWith(fontSize: 13),
        ),
        if (stored > 0) ...[
          const SizedBox(height: 2),
          Text(
            '$stored produk lainnya tersimpan, tetapi belum tampil.',
            textAlign: TextAlign.start,
            style: YbText.body(size: 13, color: YbBrand.dueLate),
          ),
        ],
      ],
    );
  }
}

/// Satu kotak tegak untuk tiap produk yang boleh tampil; yang terisi limau.
class _Slots extends StatelessWidget {
  const _Slots({required this.filled, required this.total});

  final int filled;
  final int total;

  /// Lebih dari ini kotaknya terlalu tipis, jadi dibagi dua baris.
  static const _perRow = 25;

  @override
  Widget build(BuildContext context) {
    final rows = (total / _perRow).ceil().clamp(1, 4);
    final columns = total < _perRow ? total : _perRow;
    return ExcludeSemantics(
      child: Column(
        spacing: 4,
        children: [
          for (var r = 0; r < rows; r++)
            Row(
              spacing: 3,
              children: [
                for (var i = r * columns; i < (r + 1) * columns; i++)
                  Expanded(
                    child: Container(
                      height: rows > 1 ? 14 : 24,
                      decoration: BoxDecoration(
                        color: i < filled
                            ? YbColors.accent
                            : i < total
                            ? YbBrand.nightPending
                            : null,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Deretan kotak kecil sebanyak produk yang boleh tampil. Ukuran kotaknya
/// sama di semua paket, jadi panjang deretnya langsung bisa dibandingkan.
class _Places extends StatelessWidget {
  const _Places(this.count, {this.color});

  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(double.infinity, 12),
      painter: _PlacesPainter(count, color ?? YbColors.primary),
    ),
  );
}

class _PlacesPainter extends CustomPainter {
  const _PlacesPainter(this.count, this.color);

  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final most = ShopPlan.pro.maxProducts;
    const gap = 3.0;
    final side = ((size.width - gap * (most - 1)) / most).clamp(2.0, 12.0);
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (side + gap), (size.height - side) / 2, side, side),
          const Radius.circular(2.5),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PlacesPainter old) =>
      old.count != count || old.color != color;
}

/// Pengganti isi halaman selama data toko sendiri belum ada: masih dimuat,
/// atau gagal dimuat dengan tombol "Coba lagi".
class ShopUnavailable extends ConsumerWidget {
  const ShopUnavailable({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(ownShopProvider.select((s) => s.loading))) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: YbLoading()),
      );
    }
    return YbEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Data toko belum termuat',
      message: 'Periksa koneksi internetmu, lalu coba lagi.',
      actionLabel: 'Coba lagi',
      onAction: () => ref.read(ownShopProvider.notifier).reloadFromServer(),
    );
  }
}

/// Pengingat masa coba yang sudah ditutup, per akhir masa coba. Yang
/// disimpan hanya tanggal berakhirnya masa coba terakhir yang ditutup, jadi
/// masa coba berikutnya (tanggal lain) memunculkan pengingat lagi.
class TrialReminderDismissed extends Notifier<bool> {
  TrialReminderDismissed(this.until);

  final DateTime until;

  String get _key => accountCacheKey(ref, CacheKeys.trialReminderDismissed);

  @override
  bool build() {
    final saved = readCached<String?>(
      ref.watch(localStoreProvider),
      _key,
      (json) => json as String?,
      null,
    );
    return saved == until.toIso8601String();
  }

  void dismiss() {
    writeCached(ref.read(localStoreProvider), _key, until.toIso8601String());
    state = true;
  }
}

final trialReminderDismissedProvider =
    NotifierProvider.family<TrialReminderDismissed, bool, DateTime>(
      TrialReminderDismissed.new,
    );

/// Pengingat di tab Produk bahwa paket atau masa coba toko tinggal 7 hari
/// atau sudah habis. Yang sudah habis tidak bisa ditutup.
class PlanReminder extends ConsumerWidget {
  const PlanReminder({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final until = own.shop?.subscribedUntil;
    final paid = latestPaidOffer(own.offers);
    final now = ref.watch(nowProvider)();
    if (paid == null ||
        own.shop?.status != ShopStatus.aktif ||
        own.shop!.hidden ||
        own.shop!.deleteAt != null ||
        !planEndingSoon(until, now)) {
      return const SizedBox.shrink();
    }
    final over = !until!.isAfter(now);
    if (!over && ref.watch(trialReminderDismissedProvider(until))) {
      return const SizedBox.shrink();
    }
    final name = isTrialOffer(paid)
        ? 'Masa coba ${paid.plan.label}'
        : 'Paket ${paid.plan.label}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: YbColors.warningSoft,
        borderRadius: BorderRadius.circular(YbRadius.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.hourglass_bottom_rounded,
                  size: 20,
                  color: YbColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over
                          ? '$name sudah habis'
                          : '$name berakhir ${formatLongDate(until)}',
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      over
                          ? 'Produkmu tersimpan, tapi tidak tampil ke pemain.'
                          : 'Setelah itu produkmu tidak tampil ke pemain.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => context.push('/toko-saya/paket'),
                      child: Text(
                        ref.watch(
                                  purchaseChannelProvider(
                                    PaymentKind.penawaranToko,
                                  ),
                                ) ==
                                PurchaseChannel.inApp
                            ? 'Perpanjang'
                            : 'Lihat paket',
                      ),
                    ),
                  ],
                ),
              ),
              if (!over)
                IconButton(
                  tooltip: 'Tutup pengingat',
                  icon: Icon(Icons.close_rounded, color: YbColors.muted),
                  onPressed: () => ref
                      .read(trialReminderDismissedProvider(until).notifier)
                      .dismiss(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Permintaan ganti paket: daftar paket dan tombol untuk meminta, atau kartu
/// permintaan yang sedang menunggu tanggapan tim beserta tombol batal.
class _PlanRequest extends ConsumerStatefulWidget {
  const _PlanRequest();

  @override
  ConsumerState<_PlanRequest> createState() => _PlanRequestState();
}

class _PlanRequestState extends ConsumerState<_PlanRequest> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on Object {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Gagal mengirim. Periksa koneksi, lalu coba lagi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask(ShopPlan? current, [ShopPlan? wanted]) async {
    final draft = await showModalBottomSheet<({ShopPlan plan, String note})>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => _PlanRequestSheet(current: current, wanted: wanted),
    );
    if (draft == null || !mounted) return;
    await _run(
      () => ref
          .read(ownShopProvider.notifier)
          .requestPlanChange(draft.plan, note: draft.note),
      'Permintaan terkirim ke tim YukBadmin.',
    );
  }

  Future<void> _cancel() async {
    final ok = await confirmDestructive(
      context,
      title: 'Batalkan permintaan?',
      message: 'Tim YukBadmin tidak akan menindaklanjuti permintaan ini.',
      confirmLabel: 'Batalkan permintaan',
      cancelLabel: 'Tetap minta',
    );
    if (!ok) return;
    await _run(
      () => ref.read(ownShopProvider.notifier).requestPlanChange(null),
      'Permintaan dibatalkan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop!;
    final now = ref.watch(nowProvider)();
    final request = shop.planRequest;
    if (request != null) {
      return YbCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.outbox_outlined, color: YbColors.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Permintaan ganti paket',
                    style: YbText.display(size: 17),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Permintaan ganti ke ${request.label} terkirim. Tim YukBadmin '
              'akan menghubungimu.',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
            if (shop.planRequestNote case final note?) ...[
              const SizedBox(height: 6),
              Text(
                'Catatanmu: $note',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('Batalkan permintaan'),
              ),
            ),
          ],
        ),
      );
    }
    final active = shop.status == ShopStatus.aktif && shop.isSubscribed(now);
    final paid = active ? latestPaidOffer(own.offers) : null;
    // Masa coba belum dibayar, jadi paket yang sama masih bisa diminta.
    final current = paid == null || isTrialOffer(paid) ? null : paid.plan;
    // Paket di atas yang sekarang, yang paling sering dituju.
    final next = switch (paid?.plan) {
      ShopPlan.basic => ShopPlan.plus,
      ShopPlan.plus => ShopPlan.pro,
      _ => null,
    };
    final pro = own.offers.any(
      (o) => o.status == OfferStatus.lunas && o.plan == ShopPlan.pro,
    );
    final small = YbText.body(size: 13, color: YbColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Selagi ada penawaran yang menunggu dibayar, tabelnya tidak
        // ditampilkan supaya tidak berebut perhatian.
        if (own.teamOffer(now) == null) ...[
          Row(
            children: [
              const Expanded(child: YbSectionTitle('Beda tiap paket')),
              Text('per bulan', style: small),
            ],
          ),
          const SizedBox(height: 10),
          const _PlanTable(),
          const SizedBox(height: 18),
        ],
        OutlinedButton(
          onPressed: _busy ? null : () => _ask(current, next),
          child: Text(
            next != null
                ? 'Minta ganti ke ${next.label}'
                : active
                ? 'Minta ganti paket'
                : 'Minta paket',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          pro || paid?.plan == ShopPlan.plus
              ? 'Turun dari Pro? Catatan lama tetap bisa dilihat.'
              : 'Tim YukBadmin membalas dengan penawaran.',
          style: small,
        ),
      ],
    );
  }
}

/// Paket yang bisa diminta sendiri, dari yang paling kecil.
const _plans = [ShopPlan.basic, ShopPlan.plus, ShopPlan.pro];

/// Isi tiap paket toko.
class _PlanTable extends StatelessWidget {
  const _PlanTable();

  static const _quota = '$freeServicesPerMonth';

  @override
  Widget build(BuildContext context) => PlanTable(
    columns: [
      for (final p in _plans)
        (name: p.label, price: '${p.monthlyPrice ~/ 1000}rb'),
    ],
    rows: [
      (
        label: 'Produk tampil',
        values: [for (final p in _plans) '${p.maxProducts}'],
      ),
      (label: 'Jumlah pengunjung', values: const [planYes, planYes, planYes]),
      for (final label in const [
        'Grafik, terlaris, dan asal pengunjung',
        'Nama peminat',
        'Saran dari statistik',
      ])
        (label: label, values: const [null, planYes, planYes]),
      (
        label: 'Catat servis per bulan',
        values: const [_quota, _quota, 'Bebas'],
      ),
      for (final label in const [
        'Riwayat pelanggan',
        'Waktunya ganti',
        'Tunggu stok',
      ])
        (label: label, values: const [null, null, planYes]),
    ],
  );
}

/// Lembar pilihan paket untuk permintaan ganti paket.
class _PlanRequestSheet extends StatefulWidget {
  const _PlanRequestSheet({required this.current, this.wanted});

  /// Paket yang sedang berlaku; tidak bisa dipilih lagi.
  final ShopPlan? current;

  /// Paket yang ditekan di halaman, langsung terpilih di lembar ini.
  final ShopPlan? wanted;

  @override
  State<_PlanRequestSheet> createState() => _PlanRequestSheetState();
}

class _PlanRequestSheetState extends State<_PlanRequestSheet> {
  late ShopPlan? _plan = widget.wanted;
  String? _error;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final plan = _plan;
    if (plan == null) {
      setState(() => _error = 'Pilih paket yang kamu inginkan.');
      return;
    }
    Navigator.of(context).pop((plan: plan, note: _note.text));
  }

  @override
  Widget build(BuildContext context) {
    return DiscardGuard(
      dirty: _plan != widget.wanted || _note.text.trim().isNotEmpty,
      child: _sheet(context),
    );
  }

  Widget _sheet(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Minta ganti paket',
                      style: YbText.display(size: 20),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.close_rounded, color: YbColors.ink),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Permintaanmu langsung sampai ke tim YukBadmin. Harga akhir '
                'mengikuti penawaran yang dikirim tim.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              const SizedBox(height: 16),
              for (final p in _plans) ...[
                _PlanOption(
                  key: Key('paket-${p.name}'),
                  plan: p,
                  current: widget.current,
                  selected: _plan == p,
                  onTap: p == widget.current
                      ? null
                      : () => setState(() {
                          _plan = p;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 10),
              ],
              if (_error case final error?) FieldError(error),
              const SizedBox(height: 8),
              LabeledField(
                label: 'Catatan untuk tim',
                optional: true,
                child: TextField(
                  controller: _note,
                  onChanged: (_) => setState(() {}),
                  maxLines: 2,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    hintText: 'Misal: butuh lebih banyak produk tampil.',
                  ),
                ),
              ),
              FilledButton(
                onPressed: _submit,
                child: const Text('Kirim permintaan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu satu paket. Jumlah produk dan harganya dibuat besar, ditambah deretan kotak pembanding dan selisihnya dari
/// paket yang sedang berlaku.
class _PlanOption extends StatelessWidget {
  const _PlanOption({
    super.key,
    required this.plan,
    required this.current,
    required this.selected,
    required this.onTap,
  });

  final ShopPlan plan;
  final ShopPlan? current;
  final bool selected;

  /// Null untuk paket yang sedang berlaku.
  final VoidCallback? onTap;

  String? get _difference {
    final from = current;
    if (from == null || from == plan) return null;
    final products = plan.maxProducts - from.maxProducts;
    final price = plan.monthlyPrice - from.monthlyPrice;
    return price > 0
        ? '+$products produk, tambah ${formatRupiahShort(price)} per bulan'
        : '${-products} produk lebih sedikit, hemat '
              '${formatRupiahShort(-price)} per bulan';
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = onTap == null;
    return Semantics(
      button: !isCurrent,
      selected: selected,
      child: Material(
        color: selected ? YbColors.primarySoft : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          side: selected
              ? BorderSide(color: YbColors.primary, width: 2)
              : isCurrent
              ? YbDepth.hairline
              : BorderSide(color: YbDepth.choiceEdge, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            plan.label,
                            style: YbText.body(
                              size: 15,
                              weight: FontWeight.w700,
                            ),
                          ),
                          if (isCurrent) const YbTag('Paketmu sekarang'),
                        ],
                      ),
                    ),
                    if (!isCurrent)
                      SelectMark(selected: selected, single: true, size: 24),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 12,
                  children: [
                    Text(
                      '${plan.maxProducts} produk',
                      style: YbText.display(size: 24),
                    ),
                    Text(
                      '${formatRupiahShort(plan.monthlyPrice)}/bulan',
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _Places(
                  plan.maxProducts,
                  color: selected ? YbColors.primary : YbColors.control,
                ),
                const SizedBox(height: 8),
                Text(plan.stats, style: YbText.body(size: 14)),
                if (_difference case final difference?) ...[
                  const SizedBox(height: 8),
                  Text(
                    difference,
                    style: YbText.body(size: 13, color: YbColors.muted),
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
