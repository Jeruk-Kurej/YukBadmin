import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/pages/competition_review.dart' show askReason;
import '../../gear/data/gear_models.dart';
import '../../gear/pages/product_detail_page.dart' show gearLoadState;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatLongDate;
import '../../manage/pages/manage_widgets.dart'
    show
        BottomActionBar,
        FieldLabel,
        YbGlassBottomLayout,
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
import '../state/admin_seen.dart';
import '../state/admin_shops.dart';
import '../widgets/admin_widgets.dart';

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
    if (!mounted) return;
    if (!ok) return _say('WhatsApp tidak bisa dibuka di perangkat ini.');
    // Di daftar toko tidak lagi tertulis "Belum dihubungi".
    ref.read(adminSeenProvider.notifier).mark(AdminSeen.chatted(shop.id));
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
    final now = ref.watch(nowProvider)();
    if (shop == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Toko'),
          body: loadFailed(shops) && !shops.hasValue
              ? YbOffline(
                  title: 'Toko gagal dimuat',
                  onRetry: () => ref.invalidate(allShopsProvider),
                )
              : shops.hasValue
              ? const YbCourtEmpty(
                  art: AdminEmptyArt(AdminArt.shop),
                  title: 'Toko tidak ditemukan',
                  message: 'Mungkin sudah dihapus pemiliknya.',
                )
              : const Center(child: YbLoading()),
        ),
      );
    }
    final active = shop.status == ShopStatus.aktif;
    return Scaffold(
      body: YbCollapsingTitle(
        title: shop.name,
        back: true,
        child: YbGlassBottomLayout(
          body: Builder(
            // Bukan ListView: statusnya di kepala ikut berganti saat toko
            // dinonaktifkan dari bawah halaman, dan bagian ListView yang sudah
            // tergulir keluar layar membuat pembaca layar Flutter galat.
            builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  YbNightHeader(title: shop.name, bottom: _Standing(shop, now)),
                  ?_band(shop, now),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _content(shop, now),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Toko nonaktif diurus dulu lewat "Aktifkan lagi".
          bar: shop.hidden
              ? null
              : BottomActionBar(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : () => _offer(shop),
                        child: YbFitLabel(
                          active
                              ? 'Kirim penawaran perpanjangan'
                              : 'Kirim penawaran',
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Hal yang perlu ditindak sekarang.
  Widget? _band(Shop shop, DateTime now) {
    if (shop.hidden) return null;
    if (shop.deleteAt case final at?) {
      return AdminBand(
        icon: Icons.delete_outline_rounded,
        title: 'Akan dihapus pemiliknya',
        subtitle: '${formatLongDate(at)} · ${inDaysText(at, now)}',
        tone: YbTagTone.error,
      );
    }
    if (shop.planRequest case final plan?) {
      return AdminBand(
        icon: Icons.swap_horiz_rounded,
        title: 'Minta ganti ke ${plan.label}',
        subtitle: [
          if (shop.planRequestedAt case final at?)
            'Dikirim ${formatLongDate(at)}',
          if (shop.planRequestNote case final note?) 'Catatan toko: $note',
        ].join('. '),
        tone: YbTagTone.warning,
      );
    }
    if (shopEnding(shop, now)) {
      return AdminBand(
        icon: Icons.schedule_rounded,
        title: shopEndingText(shop, now),
        subtitle: 'Chat dulu, lalu kirim penawaran perpanjangan',
        tone: YbTagTone.error,
      );
    }
    return switch (shop.status) {
      ShopStatus.menungguTinjauan => const AdminBand(
        icon: Icons.storefront_outlined,
        title: 'Pengajuan baru',
        subtitle: 'Chat dulu, lalu kirim penawaran',
        tone: YbTagTone.primarySoft,
      ),
      ShopStatus.aktif when !shop.isSubscribed(now) => const AdminBand(
        icon: Icons.schedule_rounded,
        title: 'Paketnya sudah habis',
        subtitle: 'Produknya tidak tampil ke pemain',
        tone: YbTagTone.error,
      ),
      _ => null,
    };
  }

  List<Widget> _content(Shop shop, DateTime now) {
    final allProducts = ref.watch(allProductsProvider);
    final productState = gearLoadState(ref, sources: [allProducts]);
    final products = [
      for (final p in allProducts.value ?? const <Product>[])
        if (p.shopId == widget.shopId) p,
    ];
    final offers = ref.watch(shopOffersProvider(widget.shopId));
    final limit = shop.status == ShopStatus.aktif ? shop.maxProducts : null;
    final red = TextButton.styleFrom(foregroundColor: YbColors.error);
    return [
      if (shop.hidden) ...[
        const SizedBox(height: 14),
        _moderation(shop),
        const SizedBox(height: 12),
      ],
      YbFacts([
        (label: 'Alamat', value: shop.address, action: null),
        if (shop.hours.isNotEmpty)
          (label: 'Jam buka', value: shop.hours, action: null),
        (
          label: 'WhatsApp',
          value: displayWhatsapp(shop.whatsapp),
          action: null,
        ),
        if (shop.status == ShopStatus.ditolak && shop.reviewNote != null)
          (label: 'Alasan ditolak', value: shop.reviewNote!, action: null),
      ]),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
          ),
          onPressed: () => _chat(shop),
          child: const Text('Chat via WhatsApp'),
        ),
      ),
      const SizedBox(height: 16),
      YbSectionTitle(
        productState != null || products.isEmpty
            ? 'Produk'
            : '${products.length} produk',
      ),
      if (productState != null)
        productState
      else if (products.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Belum ada produk. Minta pemiliknya mengisi dulu.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        )
      else
        YbPagedGroup(
          flat: true,
          // Urutan dari seluruh produk, karena batas paket dihitung dari
          // urutan itu.
          items: products.indexed.toList(),
          itemBuilder: (e) =>
              _ProductRow(e.$2, shown: limit == null || e.$1 < limit),
        ),
      const SizedBox(height: 24),
      const YbSectionTitle('Riwayat penawaran'),
      offers.orFailed.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Center(child: YbLoading()),
        ),
        error: (_, _) => Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Penawaran gagal dimuat.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              TextButton(
                onPressed: () => ref.invalidate(shopOffersProvider(shop.id)),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
        data: (list) => list.isEmpty
            ? Text(
                'Belum ada penawaran.',
                style: YbText.body(size: 13, color: YbColors.muted),
              )
            : YbPagedGroup(
                flat: true,
                items: list,
                itemBuilder: (o) => _OfferRow(o, now: now),
              ),
      ),
      const SizedBox(height: 12),
      if (shop.status != ShopStatus.aktif && shop.status != ShopStatus.ditolak)
        Center(
          child: TextButton(
            style: red,
            onPressed: _busy ? null : () => _reject(shop),
            child: const Text('Tolak pengajuan'),
          ),
        ),
      if (shop.status == ShopStatus.aktif && !shop.hidden) _moderation(shop),
    ];
  }
}

/// Keadaan toko di kepala halaman: satu kata besar, lalu keterangannya.
class _Standing extends StatelessWidget {
  const _Standing(this.shop, this.now);

  final Shop shop;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final until = shop.subscribedUntil;
    final (word, note) = shop.hidden
        ? ('Nonaktif', 'Produknya tidak tampil ke pemain')
        : switch (shop.status) {
            ShopStatus.aktif when until != null && shop.isSubscribed(now) => (
              'Aktif',
              'Sampai ${formatLongDate(until)}, batas ${shop.maxProducts} '
                  'produk',
            ),
            ShopStatus.aktif => (
              'Habis',
              until == null
                  ? 'Belum punya paket'
                  : 'Sejak ${formatLongDate(until)}',
            ),
            ShopStatus.menungguTinjauan => (
              'Perlu ditinjau',
              switch (shop.createdAt) {
                final at? => 'Diajukan ${formatLongDate(at)}',
                null => 'Pengajuan kerja sama baru',
              },
            ),
            ShopStatus.ditawari => (
              'Ditawari',
              'Produk tampil setelah toko membayar',
            ),
            ShopStatus.ditolak => (
              'Ditolak',
              switch (shop.reviewedAt) {
                final at? => 'Sejak ${formatLongDate(at)}',
                null => 'Pengajuannya belum diterima',
              },
            ),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        YbFitText(
          word,
          style: YbText.score(
            size: 46,
            color: word == 'Aktif' ? YbColors.accent : YbColors.onNight,
          ),
          minSize: 26,
        ),
        Text(
          note,
          textAlign: TextAlign.start,
          style: YbText.body(size: 14, color: YbBrand.nightMuted),
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow(this.product, {required this.shown});

  final Product product;

  /// False: di luar batas paketnya, jadi tidak tampil ke pemain.
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final price = Text(
      formatRupiah(product.price),
      style: YbText.score(size: 21),
      softWrap: false,
    );
    final stacked = ybCompact(context) || ybNarrow(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 56,
                child: ProductImage(product: product, thumb: true),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  YbFitText(
                    product.name,
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                    minSize: 11,
                    maxLines: 2,
                  ),
                  Text(
                    shown
                        ? product.category.label
                        : '${product.category.label} · Tidak tampil',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  if (stacked) price,
                ],
              ),
            ),
            if (!stacked) ...[const SizedBox(width: 12), price],
          ],
        ),
      ),
    );
  }
}

/// Satu penawaran: paket dan lamanya, keadaannya, lalu totalnya.
class _OfferRow extends StatelessWidget {
  const _OfferRow(this.offer, {required this.now});

  final ShopOffer offer;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final expired = o.isExpired(now);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${o.plan.label}, ${o.months} bulan',
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  Text(
                    '${formatLongDate(o.createdAt)} · ${o.maxProducts} produk',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  if (o.discount > 0)
                    Text(
                      'Potongan ${formatRupiah(o.discount)}',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  if (o.note case final note?)
                    Text(
                      note,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  YbStatusText(
                    expired ? 'Kedaluwarsa' : o.status.label,
                    tone: switch (o.status) {
                      OfferStatus.lunas => YbTagTone.success,
                      OfferStatus.dikirim when !expired => YbTagTone.warning,
                      _ => YbTagTone.neutral,
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              o.total == 0 ? 'Gratis' : formatRupiah(o.total),
              style: YbText.score(size: 21),
            ),
          ],
        ),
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
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
