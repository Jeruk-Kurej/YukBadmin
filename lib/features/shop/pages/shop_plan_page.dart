import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/local_store.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show PageHeader, confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../pb/state/providers.dart' show accountCacheKey;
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
  final open = own.openOffer;
  if (open != null && open.isPayable(now)) {
    return (text: 'Penawaran menunggu dibayar', needsAction: true);
  }
  if (shop.status == ShopStatus.ditolak) {
    return (text: 'Pengajuan ditolak, ajukan ulang', needsAction: true);
  }
  if (shop.status != ShopStatus.aktif) {
    return (text: 'Belum aktif', needsAction: false);
  }
  if (!shop.isSubscribed(now)) {
    return (text: 'Masa kerja sama berakhir', needsAction: true);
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
  if (own.openOffer?.isPayable(now) ?? false) return false;
  return !shop.isSubscribed(now);
}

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
      // Toko yang belum berlangganan ditandai dulu sebelum ditekan.
      trailing: intro
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const YbTag('Aktifkan', tone: YbTagTone.accent),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, color: YbColors.muted, size: 22),
              ],
            )
          : null,
      onTap: () =>
          context.push(intro ? '/toko-saya/kenalan' : '/toko-saya/paket'),
    );
  }
}

/// Halaman Paket toko di Akun: paket yang berlaku, penawaran dari tim
/// beserta tombol bayarnya, dan permintaan ganti paket. Toko tidak memilih
/// paket sendiri; harga disepakati lewat penawaran admin.
class ShopPlanPage extends ConsumerWidget {
  const ShopPlanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    final now = ref.watch(nowProvider)();
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Paket toko',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context)),
            children: [
              const PageHeader(title: 'Paket toko'),
              const SizedBox(height: 16),
              if (shop == null)
                const ShopUnavailable()
              else ...[
                const TrialReminder(showLink: false),
                if (shop.status == ShopStatus.aktif && shop.isSubscribed(now))
                  _CurrentPlan(own: own),
                if (shop.status == ShopStatus.menungguTinjauan &&
                    own.offers.isEmpty)
                  const YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.local_offer_outlined,
                    title: 'Pengajuan sedang ditinjau',
                    message:
                        'Belum ada penawaran. Tim YukBadmin akan menghubungimu '
                        'lewat WhatsApp.',
                  )
                else
                  const ShopSubscriptionCard(),
                if (shop.status != ShopStatus.ditolak && !shop.hidden) ...[
                  const SizedBox(height: 16),
                  const _PlanRequest(),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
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
      look: YbCardLook.edged,
      icon: Icons.cloud_off_outlined,
      title: 'Data toko belum termuat',
      message: 'Periksa koneksi internetmu, lalu coba lagi.',
      actionLabel: 'Coba lagi',
      onAction: () => ref.read(ownShopProvider.notifier).reloadFromServer(),
    );
  }
}

/// Nama paket yang sedang berlaku, dengan tanda masa coba.
class _CurrentPlan extends StatelessWidget {
  const _CurrentPlan({required this.own});

  final OwnShopState own;

  @override
  Widget build(BuildContext context) {
    final paid = latestPaidOffer(own.offers);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            paid == null ? 'Paket aktif' : 'Paket ${paid.plan.label}',
            style: YbText.display(size: 22),
          ),
          if (paid != null && isTrialOffer(paid))
            const YbTag('Masa coba', tone: YbTagTone.accent),
        ],
      ),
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

/// Pengingat bahwa masa coba toko akan berakhir. Tampil di tab Produk (dengan
/// tautan Lihat paket) dan di halaman Paket toko.
class TrialReminder extends ConsumerWidget {
  const TrialReminder({super.key, this.showLink = true});

  /// Tautan "Lihat paket"; tidak perlu di halaman Paket sendiri.
  final bool showLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final until = own.shop?.subscribedUntil;
    final paid = latestPaidOffer(own.offers);
    final now = ref.watch(nowProvider)();
    if (until == null ||
        own.shop?.status != ShopStatus.aktif ||
        !trialEndingSoon(subscribedUntil: until, latestPaid: paid, now: now) ||
        ref.watch(trialReminderDismissedProvider(until))) {
      return const SizedBox.shrink();
    }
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
                      'Masa coba ${paid!.plan.label} berakhir '
                      '${shortDate(until)}',
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Setelah itu produkmu tidak tampil. Minta ganti paket, '
                      'lalu tim YukBadmin mengirim penawaran supaya produkmu '
                      'tetap tampil di Perlengkapan.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (showLink)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => context.push('/toko-saya/paket'),
                        child: const Text('Lihat paket'),
                      ),
                  ],
                ),
              ),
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

/// Permintaan ganti paket: tombol untuk meminta, atau kartu permintaan yang
/// sedang menunggu tanggapan tim beserta tombol batal.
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

  Future<void> _ask(ShopPlan? current) async {
    final draft = await showModalBottomSheet<({ShopPlan plan, String note})>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => _PlanRequestSheet(current: current),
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
    final current = active ? latestPaidOffer(own.offers)?.plan : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _ask(current),
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
          label: const Text('Minta ganti paket'),
        ),
        const SizedBox(height: 6),
        Text(
          'Pilih paket yang kamu inginkan. Tim YukBadmin akan mengirim '
          'penawaran sesuai permintaanmu.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
  }
}

/// Lembar pilihan paket untuk permintaan ganti paket.
class _PlanRequestSheet extends StatefulWidget {
  const _PlanRequestSheet({required this.current});

  /// Paket yang sedang berlaku; tidak bisa dipilih lagi.
  final ShopPlan? current;

  @override
  State<_PlanRequestSheet> createState() => _PlanRequestSheetState();
}

class _PlanRequestSheetState extends State<_PlanRequestSheet> {
  static const _plans = [ShopPlan.basic, ShopPlan.plus, ShopPlan.pro];
  ShopPlan? _plan;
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
      dirty: _plan != null || _note.text.trim().isNotEmpty,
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
              if (_error case final error?) ...[
                const SizedBox(height: 6),
                Text(
                  error,
                  style: YbText.body(size: 13, color: YbColors.error),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _note,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Catatan untuk tim (opsional)',
                  hintText: 'Misal: butuh lebih banyak produk tampil.',
                ),
              ),
              const SizedBox(height: 8),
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

/// Kartu satu paket. Yang membedakan paket hanya jumlah produk dan harga, jadi
/// keduanya dibuat besar, ditambah batang pembanding dan selisihnya dari paket
/// yang sedang berlaku.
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
              : BorderSide(color: YbDepth.popEdge, width: 1.5),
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
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: selected ? YbColors.primary : YbColors.muted,
                      ),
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
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: plan.maxProducts / ShopPlan.pro.maxProducts,
                    minHeight: 6,
                    color: isCurrent ? YbColors.muted : YbColors.primary,
                    backgroundColor: YbColors.line,
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                  ),
                ),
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
