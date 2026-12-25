import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../competition/pages/competition_review.dart' show askReason;
import '../../gear/data/gear_models.dart';
import '../../gear/pages/product_detail_page.dart' show gearLoadState;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show displayWhatsapp;
import '../../manage/pages/manage_widgets.dart'
    show
        FieldLabel,
        LabeledField,
        RupiahInputFormatter,
        groupRupiah,
        openWhatsApp,
        parseRupiah,
        rupiahDecoration;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/data/moderation.dart' show ModerationTarget;
import '../../moderation/pages/admin_moderation.dart';
import '../../shop/data/shop_backend.dart';
import '../../shop/data/shop_offer.dart';
import '../../shop/pages/subscription_card.dart' show OfferDetails;

/// Riwayat penawaran satu toko, terbaru dulu. Mode lokal hanya mengenal
/// penawaran untuk toko di HP ini.
final shopOffersProvider = FutureProvider.family<List<ShopOffer>, String>((
  ref,
  shopId,
) async {
  final backend = ref.watch(shopBackendProvider);
  if (backend != null) return backend.offers(shopId);
  final own = ref.watch(ownShopProvider);
  return own.shop?.id == shopId ? own.offers : const [];
});

/// Isi penawaran dari lembar Kirim penawaran.
typedef OfferDraft = ({
  ShopPlan plan,
  int months,
  int discount,
  String? note,
  int monthlyPrice,
  int maxProducts,
});

/// Detail toko untuk admin: data dan produk, chat WhatsApp, kirim
/// penawaran, atau tolak pengajuan.
class AdminShopDetailPage extends ConsumerStatefulWidget {
  const AdminShopDetailPage({super.key, required this.shopId});

  final String shopId;

  @override
  ConsumerState<AdminShopDetailPage> createState() =>
      _AdminShopDetailPageState();
}

class _AdminShopDetailPageState extends ConsumerState<AdminShopDetailPage> {
  var _busy = false;

  static const _pageSize = 10;
  int _productPage = 0;

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  bool get _isOwnLocal => ref.read(ownShopProvider).shop?.id == widget.shopId;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(allShopsProvider);
      ref.invalidate(shopOffersProvider(widget.shopId));
      if (mounted) _say(done);
    } on ShopBackendException catch (e) {
      if (mounted) _say(e.message);
    } on Object {
      if (mounted) _say('Gagal menyimpan. Periksa koneksi, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chat(Shop shop) async {
    final ok = await openWhatsApp(
      shop.whatsapp,
      'Halo ${shop.name}, kami dari tim YukBadmin. Terima kasih sudah '
      'mengajukan kerja sama. Boleh kita bicarakan paket yang cocok?',
    );
    if (!ok && mounted) _say('WhatsApp tidak bisa dibuka di perangkat ini.');
  }

  Future<void> _reject(Shop shop) async {
    final reason = await askReason(
      context,
      title: 'Tolak pengajuan ${shop.name}?',
      hint: 'Misal: alamat toko belum lengkap.',
    );
    if (reason == null || !mounted) return;
    final backend = ref.read(shopBackendProvider);
    if (backend == null && !_isOwnLocal) {
      _say('Mode lokal hanya bisa meninjau toko yang dibuat di HP ini.');
      return;
    }
    await _run(() async {
      if (backend != null) {
        await backend.rejectShop(shop.id, reason);
      } else {
        ref.read(ownShopProvider.notifier).localReject(reason);
      }
    }, 'Pengajuan ditolak. Pemilik toko melihat alasannya.');
  }

  Future<void> _offer(Shop shop) async {
    final draft = await showModalBottomSheet<OfferDraft>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => _OfferSheet(initialPlan: shop.planRequest),
    );
    if (draft == null || !mounted) return;
    final backend = ref.read(shopBackendProvider);
    if (backend == null && !_isOwnLocal) {
      _say('Mode lokal hanya bisa mengirim penawaran ke toko di HP ini.');
      return;
    }
    final isTrial =
        draft.plan != ShopPlan.khusus &&
        offerTotal(draft.monthlyPrice, draft.months, draft.discount) == 0;
    await _run(
      () async {
        if (backend != null) {
          await backend.sendOffer(
            shopId: shop.id,
            plan: draft.plan,
            months: draft.months,
            discount: draft.discount,
            note: draft.note,
            monthlyPrice: draft.plan == ShopPlan.khusus
                ? draft.monthlyPrice
                : null,
            maxProducts: draft.plan == ShopPlan.khusus
                ? draft.maxProducts
                : null,
          );
        } else {
          final now = ref.read(nowProvider)();
          ref
              .read(ownShopProvider.notifier)
              .localSendOffer(
                ShopOffer(
                  id: 'tawar-${now.microsecondsSinceEpoch}',
                  shopId: shop.id,
                  plan: draft.plan,
                  monthlyPrice: draft.monthlyPrice,
                  maxProducts: draft.maxProducts,
                  months: draft.months,
                  discount: draft.discount,
                  total: offerTotal(
                    draft.monthlyPrice,
                    draft.months,
                    draft.discount,
                  ),
                  note: draft.note,
                  createdAt: now,
                ),
                now,
              );
        }
      },
      isTrial
          ? 'Masa coba dimulai. Toko langsung aktif tanpa pembayaran.'
          : 'Penawaran terkirim. Toko bisa membayarnya dalam 7 hari.',
    );
  }

  Widget _moderation(Shop shop) => AdminModerationCard(
    target: ModerationTarget.toko,
    id: shop.id,
    name: shop.name,
    suspended: shop.hidden,
  );

  @override
  Widget build(BuildContext context) {
    final shops = ref.watch(allShopsProvider);
    final shop = shops.value?.where((s) => s.id == widget.shopId).firstOrNull;
    final allProducts = ref.watch(allProductsProvider);
    final productState = gearLoadState(
      ref,
      title: 'Produk',
      sources: [allProducts],
    );
    final products = [
      for (final p in allProducts.value ?? const <Product>[])
        if (p.shopId == widget.shopId) p,
    ];
    final productPages = ybPageCount(products.length, _pageSize);
    if (_productPage >= productPages) _productPage = productPages - 1;
    final offers = ref.watch(shopOffersProvider(widget.shopId));
    final now = ref.watch(nowProvider)();

    Widget body;
    if (shops.isLoading && !shops.hasValue) {
      body = const Center(child: YbLoading());
    } else if (shops.hasError && !shops.hasValue) {
      body = YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Toko gagal dimuat',
        message: 'Periksa koneksi internet, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(allShopsProvider),
      );
    } else if (shop == null) {
      body = const YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.storefront_outlined,
        title: 'Toko tidak ditemukan',
        message: 'Mungkin sudah dihapus pemiliknya.',
      );
    } else {
      final pending = shop.status != ShopStatus.aktif;
      final limit = shop.status == ShopStatus.aktif ? shop.maxProducts : null;
      body = ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
        children: [
          if (shop.hidden) ...[_moderation(shop), const SizedBox(height: 20)],
          YbCard(
            highlight: shop.status == ShopStatus.menungguTinjauan,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Wrap: status turun ke bawah nama di layar sempit.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(shop.name, style: YbText.display(size: 18)),
                    YbTag(
                      shop.status.label,
                      tone: switch (shop.status) {
                        ShopStatus.aktif => YbTagTone.success,
                        ShopStatus.ditolak => YbTagTone.error,
                        _ => YbTagTone.pending,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                YbFacts([
                  (label: 'Alamat', value: shop.address, action: null),
                  if (shop.hours.isNotEmpty)
                    (label: 'Jam buka', value: shop.hours, action: null),
                  (
                    label: 'WhatsApp',
                    value: displayWhatsapp(shop.whatsapp),
                    action: null,
                  ),
                  if (shop.status == ShopStatus.aktif &&
                      shop.subscribedUntil != null)
                    (
                      label: 'Paket',
                      value: shop.isSubscribed(now)
                          ? 'Aktif sampai ${shortDate(shop.subscribedUntil!)}, '
                                'batas ${shop.maxProducts} produk'
                          : 'Masa kerja sama berakhir',
                      action: null,
                    ),
                  if (shop.status == ShopStatus.ditolak &&
                      shop.reviewNote != null)
                    (
                      label: 'Alasan ditolak',
                      value: shop.reviewNote!,
                      action: null,
                    ),
                ]),
                if (shop.planRequest case final plan?) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: YbColors.warningSoft,
                      borderRadius: BorderRadius.circular(YbRadius.md),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Minta ganti ke ${plan.label}',
                          style: YbText.body(size: 15, weight: FontWeight.w600),
                        ),
                        if (shop.planRequestedAt case final at?)
                          Text(
                            'Dikirim ${shortDate(at)}',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        if (shop.planRequestNote case final note?)
                          Text(
                            'Catatan toko: $note',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _chat(shop),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                  label: const Text('Chat via WhatsApp'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : () => _offer(shop),
                  child: YbFitLabel(
                    pending
                        ? 'Kirim penawaran'
                        : 'Kirim penawaran perpanjangan',
                  ),
                ),
                if (pending && shop.status != ShopStatus.ditolak)
                  TextButton(
                    onPressed: _busy ? null : () => _reject(shop),
                    child: const Text('Tolak pengajuan'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          YbSectionTitle(
            productState == null ? 'Produk (${products.length})' : 'Produk',
          ),
          const SizedBox(height: 8),
          if (productState != null)
            productState
          else if (products.isEmpty)
            const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.inventory_2_outlined,
              title: 'Belum ada produk',
              message:
                  'Minta pemilik toko mengisi produknya dulu supaya paketnya '
                  'bisa disesuaikan.',
            )
          else ...[
            YbGroup(
              children: [
                // Urutan dari seluruh produk, karena batas paket dihitung
                // dari urutan itu.
                for (final (i, p) in ybPageSlice(
                  products.indexed.toList(),
                  _productPage,
                  _pageSize,
                ))
                  YbListRow(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(YbRadius.sm),
                      child: SizedBox.square(
                        dimension: 48,
                        child: ProductImage(product: p, thumb: true),
                      ),
                    ),
                    title: p.name,
                    subtitle: '${p.category.label} · ${formatRupiah(p.price)}',
                    trailing: limit != null && i >= limit
                        ? const YbTag('Tidak tampil', tone: YbTagTone.neutral)
                        : null,
                  ),
              ],
            ),
            if (productPages > 1) ...[
              const SizedBox(height: 14),
              Center(
                child: YbPager(
                  page: _productPage,
                  pageCount: productPages,
                  onChanged: (p) => setState(() => _productPage = p),
                ),
              ),
            ],
          ],
          const SizedBox(height: 20),
          const YbSectionTitle('Riwayat penawaran'),
          const SizedBox(height: 8),
          offers.orFailed.when(
            loading: () => const Center(child: YbLoading()),
            error: (_, _) => YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.cloud_off_outlined,
              title: 'Penawaran gagal dimuat',
              message: 'Periksa koneksi internet, lalu coba lagi.',
              actionLabel: 'Coba lagi',
              onAction: () => ref.invalidate(shopOffersProvider(shop.id)),
            ),
            data: (list) => list.isEmpty
                ? Text(
                    'Belum ada penawaran. Chat pemilik toko dulu, lalu kirim '
                    'penawaran sesuai kesepakatan.',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  )
                : Column(
                    children: [
                      for (final o in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: YbCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        shortDate(o.createdAt),
                                        style: YbText.body(
                                          size: 13,
                                          color: YbColors.muted,
                                        ),
                                      ),
                                    ),
                                    YbTag(
                                      o.isExpired(now)
                                          ? 'Kedaluwarsa'
                                          : o.status.label,
                                      tone: switch (o.status) {
                                        OfferStatus.lunas => YbTagTone.success,
                                        OfferStatus.dikirim
                                            when !o.isExpired(now) =>
                                          YbTagTone.pending,
                                        _ => YbTagTone.neutral,
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                OfferDetails(offer: o),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          if (shop.status == ShopStatus.aktif && !shop.hidden) ...[
            const SizedBox(height: 28),
            _moderation(shop),
          ],
        ],
      );
    }

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(title: shop?.name ?? 'Toko'),
        body: SafeArea(bottom: false, child: body),
      ),
    );
  }
}

/// Lembar Kirim penawaran: paket atau kesepakatan khusus, lama, potongan,
/// catatan, dan pratinjau total. Harga paket yang ditagih tetap dihitung
/// server.
class _OfferSheet extends StatefulWidget {
  const _OfferSheet({this.initialPlan});

  /// Paket yang diminta toko, dipilih lebih dulu.
  final ShopPlan? initialPlan;

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  late var _plan = widget.initialPlan ?? ShopPlan.basic;
  var _months = 1;
  final _price = TextEditingController();
  final _limit = TextEditingController();
  final _discount = TextEditingController();
  final _note = TextEditingController();
  String? _priceError;
  String? _limitError;
  String? _discountError;
  bool _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  @override
  void dispose() {
    _price.dispose();
    _limit.dispose();
    _discount.dispose();
    _note.dispose();
    super.dispose();
  }

  int _num(TextEditingController c) => parseRupiah(c.text) ?? 0;

  int get _monthly =>
      _plan == ShopPlan.khusus ? _num(_price) : _plan.monthlyPrice;
  int get _maxProducts =>
      _plan == ShopPlan.khusus ? _num(_limit) : _plan.maxProducts;

  /// Masa coba toko: Plus 1 bulan dengan potongan penuh, jadi gratis dan
  /// langsung aktif.
  void _fillTrial() => _edit(() {
    _plan = ShopPlan.plus;
    _months = 1;
    _discount.text = groupRupiah(ShopPlan.plus.monthlyPrice);
    _discountError = null;
    if (_note.text.trim().isEmpty) _note.text = 'Masa coba 30 hari.';
  });

  void _submit() {
    final subtotal = _monthly * _months;
    setState(() {
      _priceError = _plan == ShopPlan.khusus && _monthly <= 0
          ? 'Isi harga per bulan hasil kesepakatan.'
          : null;
      _limitError = _plan == ShopPlan.khusus && _maxProducts <= 0
          ? 'Isi berapa produk yang boleh tampil.'
          : null;
      _discountError = _num(_discount) > subtotal
          ? 'Potongan tidak boleh lebih dari ${formatRupiah(subtotal)}.'
          : null;
    });
    if (_priceError != null || _limitError != null || _discountError != null) {
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context).pop<OfferDraft>((
      plan: _plan,
      months: _months,
      discount: _num(_discount),
      note: note.isEmpty ? null : note,
      monthlyPrice: _monthly,
      maxProducts: _maxProducts,
    ));
  }

  @override
  Widget build(BuildContext context) =>
      DiscardGuard(dirty: _dirty, child: _sheet(context));

  Widget _sheet(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final total = offerTotal(_monthly, _months, _num(_discount));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kirim penawaran',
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
                'Isi sesuai kesepakatan di WhatsApp. Toko bisa membayar '
                'dalam 7 hari.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _fillTrial,
                  icon: const Icon(Icons.card_giftcard_outlined, size: 18),
                  label: const Text('Masa coba 30 hari'),
                ),
              ),
              const SizedBox(height: 8),
              const FieldLabel('Paket'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in ShopPlan.values)
                    YbChoiceChip(
                      label: p == ShopPlan.khusus
                          ? 'Khusus'
                          : '${p.label} · ${formatRupiahShort(p.monthlyPrice)}'
                                ' · ${p.maxProducts} produk',
                      selected: _plan == p,
                      onTap: () {
                        if (p != _plan) _edit(() => _plan = p);
                      },
                    ),
                ],
              ),
              if (_plan == ShopPlan.khusus) ...[
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Harga per bulan',
                  child: TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    onChanged: (_) => _edit(() {}),
                    decoration: rupiahDecoration().copyWith(
                      errorText: _priceError,
                      errorMaxLines: 3,
                    ),
                  ),
                ),
                LabeledField(
                  label: 'Batas produk tampil',
                  child: TextField(
                    controller: _limit,
                    onChanged: (_) => _edit(() {}),
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: InputDecoration(
                      hintText: 'Misal: 40',
                      errorText: _limitError,
                    ),
                  ),
                ),
              ] else
                const SizedBox(height: 16),
              const FieldLabel('Lama'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in offerMonths)
                    YbChoiceChip(
                      label: '$m bulan',
                      selected: _months == m,
                      onTap: () {
                        if (m != _months) _edit(() => _months = m);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Potongan total',
                optional: true,
                child: TextField(
                  controller: _discount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  onChanged: (_) => _edit(() {}),
                  decoration: rupiahDecoration().copyWith(
                    errorText: _discountError,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              LabeledField(
                label: 'Catatan untuk toko',
                optional: true,
                child: TextField(
                  controller: _note,
                  onChanged: (_) => _edit(() {}),
                  maxLines: 2,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    hintText: 'Misal: bulan pertama gratis sesuai obrolan.',
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(child: Text('Total', style: YbText.body(size: 15))),
                  Text(
                    total == 0 ? 'Gratis' : formatRupiah(total),
                    style: YbText.display(size: 18),
                  ),
                ],
              ),
              if (total == 0)
                Text(
                  'Penawaran gratis langsung mengaktifkan toko.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _submit,
                child: const Text('Kirim penawaran'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
