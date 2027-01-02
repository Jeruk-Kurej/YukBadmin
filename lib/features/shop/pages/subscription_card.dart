import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart' show confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/payment_log.dart';
import '../../payment/pending_payments.dart';
import '../../payment/purchase_channel.dart';
import '../data/shop_backend.dart'
    show ShopBackendException, shopBackendProvider;
import '../data/shop_offer.dart';

/// Gerbang bayar penawaran toko: Midtrans kalau toko tersimpan di Supabase
/// (mode Supabase), pembayaran demo di mode lokal. Pembayaran demo dicatat
/// sebesar total penawaran supaya Ringkasan admin memakai angka sungguhan.
final shopPaymentGatewayProvider = Provider<PaymentGateway>((ref) {
  if (ref.watch(shopBackendProvider) != null) {
    return ref.watch(paymentGatewayProvider);
  }
  return DemoPaymentGateway(
    onPaid: (kind, refId) {
      final offer = ref
          .read(ownShopProvider)
          .offers
          .where((o) => o.id == refId)
          .firstOrNull;
      return ref
          .read(paymentLogProvider.notifier)
          .recordDemo(kind, refId, amount: offer?.total);
    },
  );
});

/// Rincian penawaran: paket, harga, lama, potongan, total, batas produk.
class OfferDetails extends StatelessWidget {
  const OfferDetails({super.key, required this.offer});

  final ShopOffer offer;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: strong ? YbText.display(size: 16) : YbText.body(size: 14),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row('Paket', offer.plan.label),
        row('Harga', '${formatRupiah(offer.monthlyPrice)}/bulan'),
        row('Lama', '${offer.months} bulan'),
        if (offer.discount > 0)
          row('Potongan', '−${formatRupiah(offer.discount)}'),
        row('Batas produk tampil', '${offer.maxProducts} produk'),
        row(
          'Total',
          offer.total == 0 ? 'Gratis' : formatRupiah(offer.total),
          strong: true,
        ),
        if (offer.note case final note? when note.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Catatan tim: $note',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      ],
    );
  }
}

/// Status kerja sama yang perlu diketahui atau dikerjakan toko: pengajuan
/// ditinjau, ditolak, masa kerja sama berakhir, atau penawaran yang bisa
/// dibayar. Paket yang berjalan biasa sudah ada di kepala halaman Paket toko.
class ShopSubscriptionCard extends ConsumerStatefulWidget {
  const ShopSubscriptionCard({super.key});

  @override
  ConsumerState<ShopSubscriptionCard> createState() =>
      _ShopSubscriptionCardState();
}

class _ShopSubscriptionCardState extends ConsumerState<ShopSubscriptionCard> {
  bool _busy = false;

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function() action, String failMessage) async {
    setState(() => _busy = true);
    try {
      await action();
    } on Object {
      if (mounted) _say(failMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _paidMessage => ref.read(ownShopProvider).products.isEmpty
      ? 'Pembayaran diterima. Tambah produk supaya tampil ke pemain.'
      : 'Pembayaran diterima. Produkmu sekarang tampil ke pemain.';

  Future<void> _check(ShopOffer offer) => _run(() async {
    await ref
        .read(shopPaymentGatewayProvider)
        .check(PaymentKind.penawaranToko, offer.id);
    await ref.read(ownShopProvider.notifier).reloadFromServer();
    if (!mounted) return;
    if (ref.read(ownShopProvider).openOffer == null) {
      ref
          .read(pendingPaymentsProvider.notifier)
          .done(PaymentKind.penawaranToko, offer.id);
      _say(_paidMessage);
    } else if (ref.read(purchaseChannelProvider(PaymentKind.penawaranToko)) ==
        PurchaseChannel.statusOnly) {
      _say('Penawaran ini belum lunas.');
    } else {
      _say(
        'Pembayaran belum kami terima. Selesaikan di halaman Midtrans, lalu '
        'cek lagi.',
      );
    }
  }, 'Gagal memeriksa. Periksa koneksi, lalu coba lagi.');

  Future<void> _pay(ShopOffer offer) => _run(() async {
    final outcome = await ref
        .read(shopPaymentGatewayProvider)
        .start(PaymentKind.penawaranToko, offer.id);
    if (!mounted) return;
    switch (outcome) {
      case PaymentPaid():
        ref
            .read(ownShopProvider.notifier)
            .activateOffer(offer, ref.read(nowProvider)());
        _say(_paidMessage);
      case PaymentPending():
        ref
            .read(pendingPaymentsProvider.notifier)
            .start(PaymentKind.penawaranToko, offer.id);
      case PaymentFailed(:final message):
        _say(message);
    }
  }, 'Pembayaran gagal dimulai. Coba lagi.');

  Future<void> _decline(ShopOffer offer) async {
    final ok = await confirmDestructive(
      context,
      title: 'Tolak penawaran?',
      message:
          'Pengajuanmu kembali ke tim YukBadmin. Kalian bisa membicarakan '
          'penawaran baru lewat WhatsApp.',
      confirmLabel: 'Tolak',
    );
    if (!ok) return;
    await _run(
      () => ref.read(ownShopProvider.notifier).declineOffer(offer),
      'Gagal menolak penawaran. Periksa koneksi, lalu coba lagi.',
    );
  }

  Widget _card({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    bool highlight = true,
    List<Widget> children = const [],
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 28),
    child: YbCard(
      highlight: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: YbFitText(
                  title,
                  style: YbText.display(size: 17),
                  minSize: 13,
                  maxLines: 4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(message, style: YbText.body(size: 14, color: YbColors.muted)),
          ...children,
        ],
      ),
    ),
  );

  int _months = 1;

  Future<void> _renew() => _run(() async {
    try {
      final offer = await ref.read(ownShopProvider.notifier).renewPlan(_months);
      if (mounted) await _pay(offer);
    } on ShopBackendException catch (e) {
      if (mounted) _say(e.message);
    }
  }, 'Pembayaran gagal dimulai. Periksa koneksi, lalu coba lagi.');

  /// Perpanjang paket yang sama: pilih lama, langsung bayar.
  Widget _renewCard(
    OwnShopState own,
    ShopPlan plan, {
    required bool subscribed,
    required bool demo,
  }) {
    ref.watch(pendingPaymentsProvider);
    // Halaman bayarnya sudah pernah dibuka: tinggal dilanjutkan.
    final started = switch (own.openOffer) {
      final o?
          when o.selfRenewal &&
              ref
                  .read(pendingPaymentsProvider.notifier)
                  .has(PaymentKind.penawaranToko, o.id) =>
        o,
      _ => null,
    };
    final actions = [
      YbSegmented<int>(
        options: [for (final m in offerMonths) (m, '$m bulan', null)],
        selected: _months,
        onChanged: (m) => setState(() => _months = m),
      ),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: _busy ? null : _renew,
        child: Text(
          'Bayar ${formatRupiah(offerTotal(plan.monthlyPrice, _months, 0))}',
        ),
      ),
      if (started != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : () => _check(started),
          child: const Text('Sudah bayar? Cek status'),
        ),
      ],
      if (demo) ...[
        const SizedBox(height: 8),
        Text(
          'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
          style: YbText.body(size: 12, color: YbColors.muted),
        ),
      ],
    ];
    if (!subscribed) {
      return _card(
        icon: Icons.error_outline_rounded,
        color: YbColors.warning,
        title: 'Paketmu sudah habis',
        message: 'Produkmu tersimpan. Perpanjang supaya tampil lagi.',
        children: [const SizedBox(height: 14), ...actions],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              YbSectionTitle('Perpanjang ${plan.label}'),
              Text(
                'Ditambahkan ke sisa paketmu',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...actions,
        ],
      ),
    );
  }

  List<Widget> _offerActions(ShopOffer offer, bool demo) {
    ref.watch(pendingPaymentsProvider);
    // Rilis App Store di iOS: tanpa tombol beli dan tanpa menyebut tempat
    // bayar lain (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.penawaranToko)) ==
        PurchaseChannel.inApp;
    return [
      const SizedBox(height: 12),
      OfferDetails(offer: offer),
      if (demo) ...[
        const SizedBox(height: 8),
        Text(
          'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
          style: YbText.body(size: 12, color: YbColors.muted),
        ),
      ],
      if (canBuy) ...[
        const SizedBox(height: 8),
        Text(
          'Bayar sebelum '
          '${shortDate(offer.createdAt.add(ShopOffer.payWindow))}.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
      const SizedBox(height: 12),
      if (!canBuy) ...[
        FilledButton(
          onPressed: _busy ? null : () => _check(offer),
          child: const Text('Cek status'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : () => _decline(offer),
          child: const Text('Tolak penawaran'),
        ),
      ] else if (ref
          .read(pendingPaymentsProvider.notifier)
          .has(PaymentKind.penawaranToko, offer.id)) ...[
        Text(
          'Selesaikan pembayaran di halaman Midtrans, lalu tekan Cek status.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : () => _check(offer),
          child: const Text('Cek status'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : () => _pay(offer),
          child: const Text('Buka lagi halaman bayar'),
        ),
      ] else ...[
        FilledButton(
          onPressed: _busy ? null : () => _pay(offer),
          child: Text('Bayar ${formatRupiah(offer.total)}'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : () => _decline(offer),
          child: const Text('Tolak penawaran'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    if (shop == null) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final hidden =
        shop.hidden || ref.watch(hiddenShopsProvider).contains(shop.id);
    final demo = ref.watch(shopPaymentGatewayProvider).isDemo;
    final latest = own.offers.firstOrNull;
    final offer = own.openOffer;
    final payable = offer != null && offer.isPayable(now);

    // Alasan nonaktif dan masa hapus tampil lewat [ShopStanding].
    if (hidden || shop.deleteAt != null) return const SizedBox.shrink();

    if (shop.status == ShopStatus.aktif) {
      final subscribed = shop.isSubscribed(now);
      if (own.teamOffer(now) case final offer?) {
        return _card(
          icon: Icons.local_offer_outlined,
          color: YbColors.success,
          title: subscribed ? 'Penawaran perpanjangan' : 'Paketmu sudah habis',
          message: subscribed
              ? 'Dikirim tim YukBadmin. Paketmu yang sekarang tetap jalan.'
              : 'Produkmu tersimpan. Bayar penawaran ini supaya tampil lagi.',
          children: _offerActions(offer, demo),
        );
      }
      final plan = renewablePlan(own.offers);
      final canBuy =
          ref.watch(purchaseChannelProvider(PaymentKind.penawaranToko)) ==
          PurchaseChannel.inApp;
      if (plan != null && canBuy) {
        return _renewCard(own, plan, subscribed: subscribed, demo: demo);
      }
      if (subscribed) return const SizedBox.shrink();
      return _card(
        icon: Icons.error_outline_rounded,
        color: YbColors.warning,
        title: 'Paketmu sudah habis',
        message: canBuy
            ? 'Produkmu tersimpan, tapi tidak tampil. Pilih paket di bawah.'
            : 'Produkmu tersimpan, tapi tidak tampil ke pemain.',
      );
    }

    if (shop.status == ShopStatus.ditolak) {
      return _card(
        icon: Icons.error_outline_rounded,
        color: YbColors.error,
        title: 'Pengajuan belum diterima',
        message: 'Lihat alasannya, perbaiki, lalu ajukan lagi.',
        children: [
          const SizedBox(height: 14),
          FilledButton(
            style: YbButtons.blue,
            onPressed: () => context.push('/toko-saya/pengajuan'),
            child: const Text('Lihat alasannya'),
          ),
        ],
      );
    }

    if (shop.status == ShopStatus.ditawari && payable) {
      return _card(
        icon: Icons.local_offer_outlined,
        color: YbColors.success,
        title: 'Penawaran kerja sama',
        message:
            'Sesuai obrolan dengan tim YukBadmin. Setelah dibayar, produkmu '
            'tampil di Perlengkapan.',
        children: _offerActions(offer, demo),
      );
    }

    if (shop.status == ShopStatus.ditawari &&
        (offer != null || latest?.status == OfferStatus.kedaluwarsa)) {
      return _card(
        icon: Icons.schedule_rounded,
        color: YbColors.warning,
        title: 'Penawaran kedaluwarsa',
        message:
            'Penawaran tidak dibayar dalam 7 hari. Hubungi tim YukBadmin '
            'lewat WhatsApp untuk penawaran baru.',
      );
    }

    return _card(
      icon: Icons.hourglass_top_rounded,
      color: YbColors.warning,
      title: 'Pengajuan sedang ditinjau',
      message:
          'Tim YukBadmin akan menghubungimu lewat WhatsApp untuk membicarakan '
          'paket. Sambil menunggu, lengkapi produkmu. Produk belum tampil ke '
          'pemain.',
    );
  }
}
