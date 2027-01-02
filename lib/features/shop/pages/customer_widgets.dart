import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/delete_button.dart' show showYbUndo;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/paywall.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/pages/product_art.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatFullDate, monthNames;
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/customer_models.dart';
import '../data/shop_backend.dart' show ShopBackendException;
import '../data/shop_offer.dart';
import '../data/stats_models.dart' show StatsLevel;
import '../state/customer_providers.dart';
import 'shop_plan_page.dart' show openShopPlan;

/// Menjalankan [action] yang menyimpan catatan pelanggan. Kalau gagal,
/// sebabnya disebut dan hasilnya false.
Future<bool> saveRecord(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  try {
    await action();
    return true;
  } on ShopBackendException catch (e) {
    say(e.message);
  } on Object {
    say('Belum tersimpan. Periksa koneksi, lalu coba lagi.');
  }
  return false;
}

/// Kotak tarikan senar: "24 lbs". Biru malam untuk yang perlu ditindak dan
/// setelan pelanggan, abu untuk yang lain.
class TensionBox extends StatelessWidget {
  const TensionBox(this.text, {super.key, this.dark = false});

  final String text;
  final bool dark;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tarikan $text lbs',
    excludeSemantics: true,
    child: Container(
      width: 62,
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: dark ? YbBrand.chipNight : YbColors.quiet,
        borderRadius: BorderRadius.circular(12),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: YbText.score(
                size: 34,
                color: dark ? YbColors.accent : YbColors.ink,
              ),
            ),
            Text(
              'lbs',
              style: YbText.body(
                size: 12,
                weight: FontWeight.w600,
                color: dark ? Colors.white : YbColors.muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Empat tahap raket: batang yang sudah lewat berwarna, tahap sekarang tebal.
class StageBar extends StatelessWidget {
  const StageBar(this.stage, {super.key, this.onNight = false, this.thick = 4});

  final ServiceStage stage;
  final bool onNight;
  final double thick;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tahap ${stage.label}',
    excludeSemantics: true,
    child: Row(
      spacing: 4,
      children: [
        for (final s in ServiceStage.values)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: thick,
                  decoration: BoxDecoration(
                    color: s.index <= stage.index
                        ? onNight
                              ? YbColors.accent
                              : YbColors.success
                        : onNight
                        ? YbBrand.nightPending
                        : YbColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                SizedBox(height: onNight ? 7 : 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.label,
                    style: YbText.body(
                      size: onNight ? 13 : 12,
                      weight: s == stage ? FontWeight.w700 : FontWeight.w500,
                      color: s.index <= stage.index
                          ? onNight
                                ? YbColors.onNight
                                : YbColors.ink
                          : onNight
                          ? YbBrand.nightMuted
                          : YbColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Foto barang: produk toko yang cocok, atau gambar jenisnya.
class CareImage extends ConsumerWidget {
  const CareImage({super.key, required this.service, this.size = 76});

  final ShopService service;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = service.item.toLowerCase();
    final same = ref
        .watch(ownShopProvider.select((s) => s.products))
        .where((p) => p.category == service.kind.category)
        .toList();
    final product =
        same.where((p) => p.name.toLowerCase().contains(name)).firstOrNull ??
        same.where((p) => p.photoPath != null).firstOrNull;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: size,
        child: product == null
            ? ProductArt(category: service.kind.category)
            : ProductImage(product: product, thumb: true),
      ),
    );
  }
}

/// Foto barang yang ditunggu. Yang ditulis sendiri memakai ikon kotak.
class WaitImage extends StatelessWidget {
  const WaitImage({super.key, required this.product, required this.size});

  final Product? product;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox.square(
      dimension: size,
      child: switch (product) {
        final p? => ProductImage(product: p, thumb: true),
        null => ColoredBox(
          color: YbColors.primarySoft,
          child: Icon(
            Icons.inventory_2_outlined,
            color: YbColors.primary,
            size: size * 0.4,
          ),
        ),
      },
    ),
  );
}

/// Isi pesan: yang diapit ** tebal.
TextSpan messageSpan(String template) => TextSpan(
  children: [
    for (final (i, part) in template.split('**').indexed)
      TextSpan(
        text: part,
        style: i.isOdd
            ? YbText.body(size: 15, weight: FontWeight.w700, height: 1.5)
            : null,
      ),
  ],
);

/// Tebal di WhatsApp memakai satu bintang.
String messageText(String template) => template.replaceAll('**', '*');

/// Lembar "Kabari": pesannya terlihat utuh dan bisa diubah sebelum WhatsApp
/// dibuka. [onSent] dijalankan setelah WhatsApp terbuka.
Future<void> showTellSheet(
  BuildContext context, {
  required ShopCustomer customer,
  required String message,
  required String after,
  required Future<void> Function() onSent,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  builder: (_) => _TellSheet(
    customer: customer,
    message: message,
    after: after,
    onSent: onSent,
  ),
);

class _TellSheet extends StatefulWidget {
  const _TellSheet({
    required this.customer,
    required this.message,
    required this.after,
    required this.onSent,
  });

  final ShopCustomer customer;
  final String message;
  final String after;
  final Future<void> Function() onSent;

  @override
  State<_TellSheet> createState() => _TellSheetState();
}

class _TellSheetState extends State<_TellSheet> {
  /// Null selama pesannya belum diubah.
  TextEditingController? _edit;
  bool _busy = false;
  String? _error;

  String get _text => _edit?.text ?? messageText(widget.message);

  @override
  void dispose() {
    _edit?.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.trim().isEmpty) {
      setState(() => _error = 'Pesannya masih kosong.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final opened = await openWhatsApp(widget.customer.phone, _text);
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _busy = false;
        _error =
            'WhatsApp tidak bisa dibuka. Salin pesannya lalu kirim '
            'sendiri ke ${displayWhatsapp(widget.customer.phone)}.';
      });
      return;
    }
    final saved = await saveRecord(context, widget.onSent);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Pesan disalin')));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSheetHandle(),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YbSheetTitle(
                  'Kabari ${widget.customer.shortName}',
                  subtitle: displayWhatsapp(widget.customer.phone),
                ),
                const SizedBox(height: 10),
                if (_edit case final edit?)
                  Semantics(
                    label: 'Isi pesan',
                    child: TextField(
                      controller: edit,
                      autofocus: true,
                      minLines: 4,
                      maxLines: 10,
                      style: YbText.body(height: 1.5),
                    ),
                  )
                else ...[
                  Container(
                    margin: const EdgeInsets.only(left: 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: YbBrand.chat,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(14),
                        topRight: Radius.circular(14),
                        bottomLeft: Radius.circular(14),
                        bottomRight: Radius.circular(3),
                      ),
                    ),
                    child: Text.rich(
                      messageSpan(widget.message),
                      style: YbText.body(size: 15, height: 1.5),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(
                        () => _edit = TextEditingController(
                          text: messageText(widget.message),
                        ),
                      ),
                      child: const Text('Ubah pesan'),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  widget.after,
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
                if (_error case final error?) ...[
                  FieldError(error),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _copy,
                      child: const Text('Salin pesan'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        BottomActionBar(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                label: const Text('Buka WhatsApp'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Kabar raket jadi. Raketnya lalu pindah ke Sudah dikabari.
Future<void> tellReady(
  BuildContext context,
  WidgetRef ref,
  ShopService service,
  ShopCustomer customer,
) {
  final notifier = ref.read(customerBookProvider.notifier);
  return showTellSheet(
    context,
    customer: customer,
    message: readyMessage(
      service,
      customer,
      ref.read(ownShopProvider).shop!,
      ref.read(nowProvider)(),
    ),
    after: service.stage == ServiceStage.dikabari
        ? 'Tanggal dikabarinya ikut diperbarui.'
        : 'Setelah ini raket pindah ke Sudah dikabari.',
    onSent: () => notifier.markNotified(service),
  );
}

/// Memindah tahap raket, dengan jalan kembali kalau salah tekan.
Future<void> moveService(
  BuildContext context,
  WidgetRef ref,
  ShopService service,
  Future<void> Function(ShopService) action,
  String done,
) async {
  final notifier = ref.read(customerBookProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  if (!await saveRecord(context, () => action(service))) return;
  showYbUndo(messenger, done, () async {
    try {
      await notifier.saveService(service);
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Gagal dibatalkan. Coba lagi.')),
      );
    }
  });
}

/// Membuka formulir raket masuk, atau memberi tahu kenapa belum bisa: paket
/// belum aktif, atau jatah bulan ini habis.
void recordRacket(BuildContext context, WidgetRef ref, {String? customerId}) {
  final level = ref.read(shopLevelProvider);
  final now = ref.read(nowProvider)();
  if (level == null) {
    openShopPlan(context, ref.read(ownShopProvider), now);
    return;
  }
  if (level != StatsLevel.pro &&
      ref.read(customerBookProvider).usedIn(now) >= freeServicesPerMonth) {
    showQuotaSheet(context);
    return;
  }
  context.push(
    customerId == null
        ? '/toko-saya/servis/baru'
        : '/toko-saya/servis/baru?pelanggan=$customerId',
  );
}

/// Jatah catatan servis bulan ini: angka, sepuluh batang, dan kapan isi lagi.
class QuotaBand extends StatelessWidget {
  const QuotaBand({
    super.key,
    required this.used,
    required this.now,
    this.onPro,
  });

  final int used;
  final DateTime now;

  /// Null di lembar "Jatah bulan ini habis": latarnya kuning.
  final VoidCallback? onPro;

  @override
  Widget build(BuildContext context) {
    final out = onPro == null;
    final ink = out ? YbColors.onAccent : YbColors.ink;
    final shown = used.clamp(0, freeServicesPerMonth);
    return Container(
      color: out ? YbBrand.dueLate : YbColors.primarySoft,
      padding: EdgeInsets.fromLTRB(20, out ? 14 : 6, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$shown',
                        style: YbText.score(size: 34, color: ink),
                      ),
                      TextSpan(
                        text:
                            ' dari $freeServicesPerMonth catatan '
                            '${monthNames[now.month - 1]}',
                        style: YbText.body(
                          size: 15,
                          weight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (onPro != null)
                TextButton(
                  onPressed: onPro,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(left: 8),
                  ),
                  child: const Text('Lihat Pro'),
                ),
            ],
          ),
          if (out) const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              spacing: 4,
              children: [
                for (var i = 0; i < freeServicesPerMonth; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: i < shown ? 1 : 0.18),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Jatah baru mulai '
            '${formatFullDate(DateTime(now.year, now.month + 1))}.',
            style: YbText.body(size: 13, color: ink),
          ),
        ],
      ),
    );
  }
}

Future<void> showQuotaSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  builder: (sheet) => _QuotaSheet(
    onPro: () {
      Navigator.of(sheet).pop();
      context.push('/toko-saya/paket');
    },
  ),
);

class _QuotaSheet extends ConsumerWidget {
  const _QuotaSheet({required this.onPro});

  final VoidCallback onPro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSheetHandle(),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: YbSheetTitle('Jatah bulan ini habis'),
        ),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QuotaBand(used: freeServicesPerMonth, now: now),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const YbSectionTitle('Dengan paket Pro'),
                      const SizedBox(height: 6),
                      for (final text in const [
                        'Catat servis tanpa batas',
                        'Setelan senar tiap pelanggan tersimpan',
                        'Diingatkan saat waktunya ganti',
                        'Daftar tunggu barang yang habis',
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: YbColors.success,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(text, style: YbText.body(size: 15)),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 6,
                        children: [
                          YbBigMoney(ShopPlan.pro.monthlyPrice, size: 48),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              'per bulan',
                              style: YbText.body(
                                size: 14,
                                color: YbColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Raket yang sudah tercatat tetap bisa dikabari.',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        BottomActionBar(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const YbFitLabel('Nanti saja'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: onPro,
                child: const YbFitLabel('Lihat paket Pro'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Waktunya ganti dan Tunggu stok untuk toko yang belum Pro.
class ShopProPage extends StatelessWidget {
  const ShopProPage({super.key});

  @override
  Widget build(BuildContext context) => YbPaywall(
    badge: 'Paket Pro',
    headline: 'Ajak pelanggan lama datang lagi',
    caption: 'Tahu siapa yang waktunya ganti senar, grip, atau shuttlecock.',
    ctaLabel: 'Lihat paket Pro',
    note: '${formatRupiah(ShopPlan.pro.monthlyPrice)} per bulan',
    onCta: () => context.pushReplacement('/toko-saya/paket'),
    onClose: () => context.pop(),
    demo: PaywallDemoCard(
      children: [
        for (final (initials, name, detail) in const [
          ('BU', 'Budi', 'Senar, sudah 3 bulan'),
          ('PB', 'PB Manyar', 'Shuttlecock, sudah 1 bulan'),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                YbAvatar(initials, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: YbText.body(size: 15, weight: FontWeight.w600),
                      ),
                      YbFitText(
                        detail,
                        minSize: 10,
                        maxLines: 3,
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: YbColors.primary,
                    borderRadius: BorderRadius.circular(YbRadius.sm),
                  ),
                  child: Text(
                    'Tawarkan',
                    style: YbText.body(
                      size: 14,
                      weight: FontWeight.w700,
                      color: YbColors.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
