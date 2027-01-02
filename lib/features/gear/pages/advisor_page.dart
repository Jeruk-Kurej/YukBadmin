import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart'
    show YbFitLabel, ybFitSize, ybNarrow, ybStacked;
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/racket_paint.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbTabFade;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../location/state/location_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../../shop/data/stats_models.dart';
import '../../shop/pages/seen_once.dart';
import '../data/advisor.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import 'advisor_art.dart';
import 'gear_feed_page.dart'
    show gearPhotoShade, openProduct, shopDistance, stockWord;
import 'product_art.dart';
import 'product_detail_page.dart' show gearLoadState;
import 'spec_scale.dart';

enum _Need { raket, sepatu }

SkillGroup skillFromLevel(Level? level) {
  if (level == null || level.index <= Level.e.index) return SkillGroup.pemula;
  if (level.index <= Level.c.index) return SkillGroup.menengah;
  return SkillGroup.mahir;
}

/// P11 Saran perlengkapan dan P12 Hasil saran.
///
/// Masukan UAT yang diterapkan: cara kerja saran dijelaskan, tiap saran
/// punya alasan per kriteria, sepatu ditanya ukuran (bukan tinggi dan
/// berat), ada pilihan "belum tahu" untuk gaya main, dan raket disertai
/// saran senar dan tarikan.
class AdvisorPage extends ConsumerStatefulWidget {
  const AdvisorPage({super.key});

  @override
  ConsumerState<AdvisorPage> createState() => _AdvisorPageState();
}

class _AdvisorPageState extends ConsumerState<AdvisorPage> {
  var _need = _Need.raket;
  late var _skill = skillFromLevel(ref.read(preferencesProvider).level);
  var _style = PlayStyle.belumTahu;
  var _position = CourtPosition.belumTahu;
  int? _shoeSize;
  String? _sizeError;
  var _showResult = false;

  /// Ada jawaban yang diubah dan sarannya belum dilihat.
  var _dirty = false;

  void _answer(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  void _submit() {
    if (_need == _Need.sepatu && _shoeSize == null) {
      setState(() => _sizeError = 'Pilih ukuran sepatumu dulu.');
      return;
    }
    setState(() {
      _showResult = true;
      _dirty = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showResult && !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // Dari hasil, kembali ke pertanyaan dulu.
        if (_showResult) return setState(() => _showResult = false);
        final navigator = Navigator.of(context);
        if (await confirmDiscard(context) && navigator.mounted) navigator.pop();
      },
      child: Scaffold(
        // Bilah judul kaca berada di luar SafeArea supaya tahu tinggi status
        // bar.
        body: YbTabFade(
          index: _showResult ? 1 : 0,
          child: _showResult
              ? _result()
              : YbCollapsingTitle(
                  title: 'Saran perlengkapan',
                  back: true,
                  child: SafeArea(bottom: false, child: _form()),
                ),
        ),
      ),
    );
  }

  Widget _form() {
    return YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, ybScrollBottom(context)),
          children: [
            const YbFormHeader(
              title: 'Saran perlengkapan',
              subtitle: 'Dicocokkan dengan level dan gaya mainmu.',
            ),
            const SizedBox(height: 16),
            _Question(
              number: 1,
              title: 'Kamu cari apa?',
              child: _Pair([
                _PhotoChoice(
                  art: const ExcludeSemantics(
                    child: CustomPaint(
                      painter: YbRacketPainter(color: Color(0xFF2F6DB5)),
                      child: SizedBox.expand(),
                    ),
                  ),
                  artHeight: 118,
                  title: 'Raket',
                  selected: _need == _Need.raket,
                  onTap: () => _answer(() => _need = _Need.raket),
                ),
                _PhotoChoice(
                  art: switch (_shoePhoto()) {
                    final p? => ProductImage(product: p),
                    null => const ProductArt(category: GearCategory.sepatu),
                  },
                  artHeight: 118,
                  title: 'Sepatu',
                  selected: _need == _Need.sepatu,
                  onTap: () => _answer(() => _need = _Need.sepatu),
                ),
              ]),
            ),
            if (_need == _Need.raket) ...[
              _Question(
                number: 2,
                title: 'Levelmu sekarang',
                child: _Levels(
                  selected: _skill,
                  onTap: (s) => _answer(() => _skill = s),
                ),
              ),
              _Question(
                number: 3,
                title: 'Gaya mainmu',
                child: _Pair([
                  for (final s in PlayStyle.values)
                    _PhotoChoice(
                      art: AdvisorArt.style(s),
                      title: s.label,
                      subtitle: s.hint,
                      selected: _style == s,
                      onTap: () => _answer(() => _style = s),
                    ),
                ]),
              ),
              _Question(
                number: 4,
                title: 'Posisi paling sering',
                optional: true,
                child: _Pair([
                  for (final p in CourtPosition.values)
                    _PhotoChoice(
                      art: AdvisorArt.position(p),
                      title: p.label,
                      subtitle: p.hint,
                      selected: _position == p,
                      onTap: () => _answer(() => _position = p),
                    ),
                ]),
              ),
            ] else
              _Question(
                number: 2,
                title: 'Ukuran sepatumu',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ukuran EU, tertulis di label dalam sepatumu.',
                      style: YbText.label(),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var size = 36; size <= 46; size++)
                          _SizeChoice(
                            size: size,
                            selected: _shoeSize == size,
                            onTap: () => _answer(() {
                              _shoeSize = size;
                              _sizeError = null;
                            }),
                          ),
                      ],
                    ),
                    if (_sizeError != null) FieldError(_sizeError!),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _showMethod(
                  context,
                  _need == _Need.raket ? racketMethod : shoeMethod,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: YbColors.primary,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  textStyle: YbText.body(size: 15, weight: FontWeight.w600),
                ),
                child: const Text('Bagaimana saran dipilih?'),
              ),
            ),
          ],
        ),
      ),
      bar: BottomActionBar(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: _submit,
              child: const Text('Lihat saran'),
            ),
          ),
        ],
      ),
    );
  }

  /// Sepatu dari toko yang punya foto, untuk gambar pilihannya.
  Product? _shoePhoto() => ref
      .watch(productsProvider)
      .value
      ?.where(
        (p) => p.category == GearCategory.sepatu && p.photoPaths.isNotEmpty,
      )
      .firstOrNull;

  void _backToForm() => setState(() => _showResult = false);

  Widget _result() {
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final shops = {
      for (final s in ref.watch(shopsProvider).value ?? const <Shop>[]) s.id: s,
    };
    const advisor = GearAdvisor();
    final suggestions = _need == _Need.raket
        ? advisor.rackets(
            products,
            skill: _skill,
            style: _style,
            position: _position,
          )
        : advisor.shoes(products, size: _shoeSize!);
    final loadState = gearLoadState(
      ref,
      sources: [ref.watch(allShopsProvider), ref.watch(allProductsProvider)],
    );
    if (loadState != null || suggestions.isEmpty) {
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: YbFormHeader(title: 'Hasil saran', onBack: _backToForm),
            ),
            Expanded(
              child:
                  loadState ??
                  YbCourtEmpty(
                    title: _need == _Need.sepatu
                        ? 'Belum ada sepatu ukuran $_shoeSize'
                        : 'Belum ada raket di toko',
                    message: _need == _Need.sepatu
                        ? 'Coba ukuran yang berdekatan, atau tanya toko apakah bisa pesan.'
                        : 'Coba lagi setelah toko menambahkan raket.',
                    pose: MascotPose.jelasin,
                    actionLabel: 'Ubah jawaban',
                    onAction: _backToForm,
                  ),
            ),
          ],
        ),
      );
    }

    final from = ref.watch(playerLocationProvider);
    // "Toko Gesit Sport · 4 km".
    String? sellerOf(Product p) {
      final shop = shops[p.shopId];
      if (shop == null) return null;
      return [shop.name, ?shopDistance(shop, from)].join(' · ');
    }

    final first = suggestions.first;
    final product = first.product;
    // Yang tidak cocok sama sekali tidak ditawarkan.
    final others = suggestions
        .skip(1)
        .where((s) => s.matched > 0)
        .take(5)
        .toList();
    final top = MediaQuery.viewPaddingOf(context).top;
    return YbSharedSource(
      builder: (context, tag) {
        void open() => openProduct(
          context,
          product.id,
          source: StatSource.saran,
          heroTag: tag,
        );
        final back = Positioned(
          left: 16,
          top: top + 8,
          child: YbBackButton(onPhoto: true, onPressed: _backToForm),
        );
        return YbCollapsingTitle(
          title: 'Hasil saran',
          back: true,
          onBack: _backToForm,
          threshold: 220,
          child: Stack(
            children: [
              Positioned.fill(
                child: YbGlassBottomLayout(
                  body: Builder(
                    builder: (context) => ListView(
                      padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                      children: [
                        SeenOnce(
                          productId: product.id,
                          source: StatSource.saran,
                          child: _Best(
                            suggestion: first,
                            seller: sellerOf(product),
                            top: top,
                            tag: tag,
                            onTap: open,
                          ),
                        ),
                        _ResultSection(
                          first.matched == first.total
                              ? 'Kenapa cocok buatmu'
                              : 'Cocok tidaknya buatmu',
                          SpecCard([
                            for (final r in first.reasons)
                              SpecLine(
                                label: r.label,
                                options: r.options,
                                chosen: r.chosen,
                                fits: r.matched,
                                note: r.text,
                              ),
                          ]),
                        ),
                        if (first.stringTip case final tip?)
                          _ResultSection(
                            'Senar untuk raketmu',
                            _StringTipCard(
                              tip: tip,
                              seller: switch (tip.product) {
                                final p? => sellerOf(p),
                                null => null,
                              },
                            ),
                          ),
                        if (others.isNotEmpty)
                          _ResultSection(
                            'Pilihan lain',
                            YbGroup(
                              children: [
                                for (final s in others)
                                  _ProductRow(
                                    product: s.product,
                                    line: '${s.matched} dari ${s.total} cocok',
                                  ),
                              ],
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                          child: Text(
                            'Coba pegang dulu di toko sebelum membeli.',
                            style: YbText.label(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  bar: BottomActionBar(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _backToForm,
                          child: const YbFitLabel('Ubah jawaban'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: open,
                          child: const YbFitLabel('Lihat produk'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              back,
            ],
          ),
        );
      },
    );
  }
}

/// Pertanyaan bernomor.
class _Question extends StatelessWidget {
  const _Question({
    required this.number,
    required this.title,
    required this.child,
    this.optional = false,
  });

  final int number;
  final String title;
  final bool optional;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            YbStepNumber(number),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (optional)
                        TextSpan(text: '  opsional', style: YbText.label()),
                    ],
                  ),
                  style: YbText.display(size: 20),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

/// Pilihan berjajar dua.
class _Pair extends StatelessWidget {
  const _Pair(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    children: [
      for (var i = 0; i < children.length; i += 2)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (final child in children.skip(i).take(2))
                Expanded(child: child),
            ],
          ),
        ),
    ],
  );
}

/// Kotak pilihan: tepi biru tebal kalau dipilih, seperti di formulir lain.
class _ChoiceBox extends StatelessWidget {
  const _ChoiceBox({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.tint = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  /// Yang dipilih juga berlatar biru muda.
  final bool tint;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    container: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: selected
            ? Border.all(
                color: YbColors.primary,
                width: 3,
                strokeAlign: BorderSide.strokeAlignOutside,
              )
            : Border.fromBorderSide(YbDepth.hairline),
      ),
      child: Material(
        color: selected && tint ? YbColors.primarySoft : YbColors.surface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    ),
  );
}

class _PhotoChoice extends StatelessWidget {
  const _PhotoChoice({
    required this.art,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle = '',
    this.artHeight = 92,
  });

  final Widget art;
  final double artHeight;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _ChoiceBox(
    label: [title, if (subtitle.isNotEmpty) subtitle].join(', '),
    selected: selected,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: artHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: art),
              if (selected)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: YbColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: YbColors.onAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _words(context, title, YbText.display(size: 15.5, height: 1.2)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                _words(
                  context,
                  subtitle,
                  YbText.body(size: 12.5, height: 1.3, color: YbColors.muted),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Tulisan di kotak pilihan dua kolom. Kata sepanjang "Mengembalikan" mengecil
/// di HP sempit, tidak patah di tengah.
Widget _words(BuildContext context, String text, TextStyle style) => Text(
  text,
  textScaler: TextScaler.noScaling,
  style: style.copyWith(
    fontSize: ybFitSize(
      context,
      text.split(' '),
      style,
      (MediaQuery.sizeOf(context).width - 52) / 2 - 24,
      min: 11,
    ),
  ),
);

/// Tiga kelompok level dengan batang yang makin penuh.
class _Levels extends StatelessWidget {
  const _Levels({required this.selected, required this.onTap});

  final SkillGroup selected;
  final ValueChanged<SkillGroup> onTap;

  @override
  Widget build(BuildContext context) {
    // Tulisan besar: satu per baris, supaya "Menengah" tidak patah.
    final stacked = ybStacked(context) || _tight(context);
    Widget box(SkillGroup s) {
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.label, style: YbText.display(size: 15.5, height: 1.2)),
          const SizedBox(height: 2),
          Text(s.tiers, style: YbText.body(size: 12.5, color: YbColors.muted)),
        ],
      );
      return _ChoiceBox(
        label: '${s.label}, ${s.tiers}',
        selected: selected == s,
        tint: true,
        onTap: () => onTap(s),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: stacked
              ? Row(
                  children: [
                    _bars(s.index + 1),
                    const SizedBox(width: 14),
                    Expanded(child: text),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bars(s.index + 1),
                    const SizedBox(height: 9),
                    text,
                  ],
                ),
        ),
      );
    }

    final boxes = [for (final s in SkillGroup.values) box(s)];
    if (stacked) return Column(spacing: 10, children: boxes);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [for (final b in boxes) Expanded(child: b)],
      ),
    );
  }

  /// Ruang satu kotak (sepertiga layar) tidak cukup untuk "Baru mulai".
  static bool _tight(BuildContext context) =>
      (MediaQuery.sizeOf(context).width - 60) / 3 - 24 <
      MediaQuery.textScalerOf(context).scale(82);

  static Widget _bars(int filled) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 4,
    children: [
      for (final (i, height) in const [12.0, 20.0, 28.0].indexed)
        Container(
          width: 8,
          height: height,
          decoration: BoxDecoration(
            color: i < filled ? YbBrand.step : YbColors.edge,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

class _SizeChoice extends StatelessWidget {
  const _SizeChoice({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final int size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 58,
    height: 50,
    child: _ChoiceBox(
      label: 'Ukuran $size',
      selected: selected,
      tint: true,
      onTap: onTap,
      child: Center(
        child: Text(
          '$size',
          textScaler: TextScaler.noScaling,
          style: YbText.score(size: 24),
        ),
      ),
    ),
  );
}

/// Penjelasan cara saran dibuat. Sengaja tidak menyebut AI: saran dihitung dari
/// aturan yang bisa dibaca pemain.
Future<void> _showMethod(
  BuildContext context,
  List<({String title, String body})> rules,
) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _MethodSheet(rules: rules),
);

class _MethodSheet extends StatelessWidget {
  const _MethodSheet({required this.rules});

  final List<({String title, String body})> rules;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Cara kami memilih saran', style: YbText.display(size: 20)),
            const SizedBox(height: 12),
            for (final (i, rule) in rules.indexed) ...[
              if (i > 0) Divider(height: 24, color: YbColors.line),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: YbColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: YbText.body(
                        size: 13,
                        color: YbColors.primaryDark,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rule.title,
                          style: YbText.body(size: 15, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rule.body,
                          style: YbText.body(color: YbColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: YbColors.accentSoft,
                borderRadius: BorderRadius.circular(YbRadius.md),
              ),
              child: Text(
                'Saran ini panduan awal. Coba pegang langsung di toko sebelum membeli.',
                style: YbText.label(color: YbColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saran teratas: fotonya dengan nama, harga, dan tokonya.
class _Best extends StatelessWidget {
  const _Best({
    required this.suggestion,
    required this.seller,
    required this.top,
    required this.tag,
    required this.onTap,
  });

  final Suggestion suggestion;
  final String? seller;
  final double top;
  final String tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = suggestion.product;
    final exact = suggestion.matched == suggestion.total;
    final word = exact ? 'Paling cocok' : 'Paling mendekati';
    final line = [?seller, if (!p.inStock) stockWord(p)].join(' · ');
    final name = Text(
      p.name,
      style: YbText.display(size: 25, color: YbColors.onNight),
    );
    final price = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatRupiah(p.price),
        style: YbText.score(size: 28, color: YbColors.onNight),
      ),
    );
    return Semantics(
      button: true,
      container: true,
      label: [
        word,
        p.name,
        formatRupiah(p.price),
        if (line.isNotEmpty) line,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: YbShared(
          tag: tag,
          picture: ProductImage(product: p),
          shades: [gearPhotoShade(ybNarrow(context) ? 0.2 : 0.45)],
          over: Container(
            constraints: BoxConstraints(minHeight: 264 + top),
            alignment: Alignment.bottomLeft,
            padding: EdgeInsets.fromLTRB(20, 96 + top, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  word,
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w600,
                    color: YbColors.accent,
                  ),
                ),
                const SizedBox(height: 2),
                if (ybNarrow(context)) ...[
                  name,
                  Align(alignment: Alignment.centerLeft, child: price),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.42,
                        ),
                        child: price,
                      ),
                    ],
                  ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: YbText.body(
                      size: 13,
                      color: const Color(0xFFB9C8D6),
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

class _ResultSection extends StatelessWidget {
  const _ResultSection(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSectionTitle(title, size: 20),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Baris produk: foto, nama, satu keterangan, lalu harganya.
class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product, required this.line});

  final Product product;
  final String? line;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final info = [?line, if (!p.inStock) stockWord(p)].join(' · ');
    return SeenOnce(
      productId: p.id,
      source: StatSource.saran,
      child: YbSharedSource(
        builder: (context, tag) {
          void open() => openProduct(
            context,
            p.id,
            source: StatSource.saran,
            heroTag: tag,
          );
          return Semantics(
            button: true,
            container: true,
            label: [
              p.name,
              if (info.isNotEmpty) info,
              formatRupiah(p.price),
            ].join(', '),
            excludeSemantics: true,
            onTap: open,
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: SizedBox.square(
                        dimension: 70,
                        child: YbShared(
                          tag: tag,
                          radius: BorderRadius.circular(11),
                          picture: ProductImage(product: p, thumb: true),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name, style: YbText.display(size: 16)),
                          if (info.isNotEmpty)
                            Text(info, style: YbText.label()),
                          Text(
                            formatRupiah(p.price),
                            style: YbText.score(size: 21),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: YbColors.muted),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Jenis senar dan tarikan yang pas, dengan senar yang ada di toko.
class _StringTipCard extends StatelessWidget {
  const _StringTipCard({required this.tip, this.seller});

  final StringTip tip;
  final String? seller;

  @override
  Widget build(BuildContext context) => YbCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Senar ${tip.type.label.split(',').first.toLowerCase()}, '
                'tarikan ${tip.tension}',
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(tip.why, style: YbText.body(size: 14)),
            ],
          ),
        ),
        if (tip.product case final product?) ...[
          Divider(height: 1, color: YbColors.line),
          _ProductRow(product: product, line: seller),
        ],
      ],
    ),
  );
}
