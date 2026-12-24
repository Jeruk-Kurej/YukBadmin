import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/platform.dart' show ybBackIcon;
import '../../app/smash_splash.dart' show SplashGate;
import '../../app/theme.dart';
import '../../core/data/local_store.dart';
import '../../core/widgets/comic.dart';
import '../../core/widgets/fit_text.dart' show ybFitSize;
import '../../core/widgets/yb_brand.dart';
import 'intro_posters.dart';

/// Pengenalan hanya tampil di app sungguhan (dinyalakan di `main.dart`).
/// Tes lama langsung mulai dari layar Masuk.
final introEnabledProvider = Provider<bool>((ref) => false);

/// Apakah pengenalan sudah dilihat atau dilewati di HP ini. Tidak terikat
/// akun: orang yang keluar akun langsung ke layar Masuk.
class IntroSeenNotifier extends Notifier<bool> {
  @override
  bool build() {
    if (!ref.watch(introEnabledProvider)) return true;
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) => writeCached(store, CacheKeys.introSeen, next));
    return readCached(store, CacheKeys.introSeen, (j) => j! as bool, false);
  }

  void markSeen() => state = true;
}

final introSeenProvider = NotifierProvider<IntroSeenNotifier, bool>(
  IntroSeenNotifier.new,
);

class _Slide {
  const _Slide(this.word, this.title, this.body);

  /// Kata besar di posternya.
  final IntroWord word;
  final String title;
  final String body;
}

const _slides = [
  _Slide(
    IntroWord.cari,
    'Temukan PB yang pas',
    'Saring PB menurut level, jadwal, dan biaya, atau cari lewat peta.',
  ),
  _Slide(
    IntroWord.main,
    'Ikut sesi lebih rutin',
    'Lihat jadwal sesi, konfirmasi ikut, dan bayar iuran dari HP.',
  ),
  _Slide(
    IntroWord.rapi,
    'Urus PB tanpa ribet',
    'Untuk pengurus: member, kehadiran, dan iuran di satu tempat.',
  ),
];

/// Tiga layar pengenalan saat app pertama kali dibuka. Pindah lewat geser
/// atau "Lanjut"; tidak berjalan sendiri.
class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({super.key});

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends ConsumerState<IntroPage>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();

  /// Posisi geser, untuk kok dan kartu yang bergerak di antara dua poster.
  final _page = ValueNotifier(0.0);

  /// Kok jatuh ke kata pertama.
  late final _landing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  var _index = 0;

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => _page.value = _pages.page ?? 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _landing.value = 1;
    } else if (SplashGate.openOf(context) && _landing.isDismissed) {
      _landing.forward();
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _page.dispose();
    _landing.dispose();
    super.dispose();
  }

  void _skip() {
    ref.read(introSeenProvider.notifier).markSeen();
    context.go('/masuk');
  }

  void _next() {
    if (_index == _slides.length - 1) {
      context.push('/kenalan/sekilas');
      return;
    }
    _goTo(_index + 1);
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        // Cukup lama supaya loncatan kok ke kata berikutnya terlihat.
        duration: const Duration(milliseconds: 480),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Tombol kembali Android mundur satu langkah dulu, baru keluar.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_index - 1);
      },
      child: _view(context),
    );
  }

  Widget _view(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Stack(
        children: [
          PageView(
            controller: _pages,
            onPageChanged: (i) => setState(() => _index = i),
            children: [
              for (final (i, slide) in _slides.indexed)
                _SlideView(
                  slide: slide,
                  label: 'Langkah ${i + 1} dari ${_slides.length}',
                  page: _page,
                  landing: _landing,
                ),
            ],
          ),
          // Penanda langkah dan "Lewati" tetap di tempat saat slide digeser.
          Positioned(
            top: top + 6,
            left: _barLeft,
            right: _skipRight,
            child: Row(
              children: [
                Expanded(
                  child: _PosterInk(
                    page: _page,
                    left: _barLeft,
                    color: (word) => word.mark,
                    child: _StepBar(count: _slides.length, index: _index),
                  ),
                ),
                const SizedBox(width: 8),
                _PosterInk(
                  page: _page,
                  right: _skipRight,
                  color: (word) => word.ink,
                  child: TextButton(
                    onPressed: _skip,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text('Lewati'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _next,
            child: const Text('Lanjut'),
          ),
        ),
      ),
    );
  }
}

/// Jarak penanda langkah dan "Lewati" dari tepi layar.
const _barLeft = 20.0;
const _skipRight = 8.0;

/// Tinggi baris penanda langkah dan "Lewati" di atas poster.
const _topRow = 58.0;

/// Mewarnai [child] mengikuti poster di belakangnya. Saat digeser, warnanya
/// berganti tepat di batas kedua poster.
class _PosterInk extends StatelessWidget {
  const _PosterInk({
    required this.page,
    required this.color,
    required this.child,
    this.left,
    this.right,
  });

  final ValueListenable<double> page;
  final Color Function(IntroWord word) color;

  /// Jarak [child] dari tepi kiri atau kanan layar; isi salah satu.
  final double? left;
  final double? right;

  /// Digambar putih; warna akhirnya dari [color].
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    return ValueListenableBuilder(
      valueListenable: page,
      child: child,
      builder: (_, value, child) {
        final at = value.clamp(0.0, _slides.length - 1.0);
        final from = color(_slides[at.floor()].word);
        final to = color(_slides[at.ceil()].word);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            final start = left ?? screen - right! - bounds.width;
            final edge = screen * (1 - (at - at.floor())) - start;
            final stop = (edge / bounds.width).clamp(0.0, 1.0);
            return LinearGradient(
              colors: [from, from, to, to],
              stops: [0, stop, stop, 1],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// Tiga garis penanda langkah. Langkah yang sudah dan sedang dilihat tampil
/// penuh, sisanya samar.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: i <= index ? 1 : 0.28),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Satu halaman pengenalan: poster yang mengisi sisa layar, lalu judul dan
/// penjelasannya. Di layar pendek atau dengan teks besar, isinya bisa digulir.
class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.slide,
    required this.label,
    required this.page,
    required this.landing,
  });

  final _Slide slide;
  final String label;
  final ValueListenable<double> page;
  final Animation<double> landing;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top + _topRow;
    // Judulnya boleh sedikit mengecil supaya muat sebaris. Kalau harus mengecil
    // banyak, lebih baik tetap besar dan turun ke baris kedua.
    final wanted = MediaQuery.textScalerOf(context).scale(30);
    final fitted = ybFitSize(
      context,
      [for (final slide in _slides) slide.title],
      YbText.hero(size: 30),
      MediaQuery.sizeOf(context).width - 2 * _textSide,
      min: 0,
    );
    final titleSize = fitted < 0.85 * wanted ? wanted : fitted;
    return CustomScrollView(
      primary: false,
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: IntroPoster.minHeight(inset),
                  ),
                  child: IntroPoster(
                    word: slide.word,
                    page: page,
                    landing: landing,
                    topInset: inset,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  _textSide,
                  24,
                  _textSide,
                  12,
                ),
                child: Semantics(
                  label: label,
                  // Hanya tulisan halaman ini yang tampil. Yang lain ikut
                  // diukur supaya ketiga poster sama tinggi; kalau tidak, kok
                  // terlihat patah saat melewati batas halaman.
                  child: IndexedStack(
                    index: _slides.indexOf(slide),
                    children: [
                      for (final slide in _slides) _SlideText(slide, titleSize),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Jarak judul dan penjelasan dari tepi layar.
const _textSide = 24.0;

/// Judul dan penjelasan satu halaman pengenalan.
class _SlideText extends StatelessWidget {
  const _SlideText(this.slide, this.titleSize);

  final _Slide slide;

  /// Dalam piksel layar, sudah mengikuti ukuran teks HP.
  final double titleSize;

  /// Dua kata terakhir turun baris bersama, jadi tidak ada satu kata yang
  /// tertinggal sendirian di baris terakhir.
  static String _paired(String text) =>
      text.replaceFirst(RegExp(r' (?=\S+$)'), '\u00a0');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          _paired(slide.title),
          style: YbText.hero(size: 30).copyWith(fontSize: titleSize),
          textScaler: TextScaler.noScaling,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        _paired(slide.body),
        style: YbText.body(size: 17, color: YbColors.muted),
      ),
    ],
  );
}

/// Layar sambutan setelah slide: semua yang bisa dilakukan di YukBadmin,
/// seperti layar "Selamat datang" app bawaan iPhone.
class IntroOverviewPage extends ConsumerWidget {
  const IntroOverviewPage({super.key});

  static const _features = [
    (Icons.search_rounded, 'Cari PB', 'Sesuai level, jadwal, dan lokasimu.'),
    (
      Icons.event_available_rounded,
      'Ikut sesi',
      'Konfirmasi hadir dan bayar iuran lewat app.',
    ),
    (
      Icons.groups_rounded,
      'Kelola PB',
      'Catat member, kehadiran, dan iuran PB yang kamu urus.',
    ),
    (
      Icons.storefront_rounded,
      'Perlengkapan',
      'Raket, sepatu, dan shuttlecock dari toko partner.',
    ),
    (
      Icons.emoji_events_outlined,
      'Info lomba',
      'Turnamen badminton yang bisa kamu ikuti.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Tinggi gambar mengikuti layar, supaya daftar di bawahnya tetap terlihat.
    final screen = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final art = (screen.height * 0.36).clamp(230.0, 420.0) + top;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: art,
            child: Stack(
              children: [
                Positioned.fill(
                  child: YbArcHero.art(
                    // Pita atas menampung status bar dan tombol kembali.
                    child: YbSmashScene(band: (top + 62) / art),
                  ),
                ),
                Positioned(
                  left: 8,
                  top: top + 4,
                  child: YbNightIconButton(
                    icon: ybBackIcon,
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Selamat datang di YukBadmin',
                    style: YbText.hero(size: 30),
                  ),
                ),
                const SizedBox(height: 20),
                for (final (icon, title, body) in _features)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: MergeSemantics(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 30, color: YbColors.primary),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: YbText.body(
                                    size: 16,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  body,
                                  style: YbText.body(color: YbColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: YbColors.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'YukBadmin tidak menyediakan pemesanan lapangan. Tempat '
                        'dan jadwal main diatur oleh tiap PB.',
                        style: YbText.label(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () {
              ref.read(introSeenProvider.notifier).markSeen();
              context.go('/masuk');
            },
            child: const Text('Mulai'),
          ),
        ),
      ),
    );
  }
}
