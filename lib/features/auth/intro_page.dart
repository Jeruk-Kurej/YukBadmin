import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/platform.dart' show ybBackIcon;
import '../../app/theme.dart';
import '../../core/data/local_store.dart';
import '../../core/widgets/comic.dart';
import '../../core/widgets/mascot.dart';
import '../../core/widgets/yb_brand.dart';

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
  const _Slide(this.title, this.body, this.art, this.pose);

  final String title;
  final String body;
  final Widget art;

  /// Pose maskot yang memandu slide ini.
  final MascotPose pose;
}

const _slides = [
  _Slide(
    'Cari PB yang pas',
    'Saring PB menurut level, jadwal, dan jarak dari tempatmu.',
    _FindArt(),
    MascotPose.tunjuk,
  ),
  _Slide(
    'Main lebih rutin',
    'Lihat jadwal sesi, konfirmasi ikut, dan bayar iuran dari HP.',
    _PlayArt(),
    MascotPose.ajak,
  ),
  _Slide(
    'Urus PB tanpa ribet',
    'Untuk pengurus: member, kehadiran, dan iuran di satu tempat.',
    _ManageArt(),
    MascotPose.jelasin,
  ),
];

/// Tiga layar pengenalan saat app pertama kali dibuka. Pindah lewat geser
/// atau "Lanjut"; tidak berjalan sendiri.
class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({super.key});

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends ConsumerState<IntroPage> {
  final _pages = PageController();
  var _index = 0;

  @override
  void dispose() {
    _pages.dispose();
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
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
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
      child: _page(context),
    );
  }

  Widget _page(BuildContext context) {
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
                  active: i == _index,
                ),
            ],
          ),
          // Penanda langkah dan "Lewati" tetap di tempat saat slide digeser.
          Positioned(
            top: top + 6,
            left: 20,
            right: 8,
            child: Row(
              children: [
                Expanded(
                  child: _StepBar(count: _slides.length, index: _index),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _skip,
                  style: TextButton.styleFrom(
                    foregroundColor: YbColors.onNight,
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('Lewati'),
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

/// Tiga garis penanda langkah. Langkah yang sudah dan sedang dilihat
/// berwarna limau.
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
                  color: i <= index
                      ? YbColors.accent
                      : Colors.white.withValues(alpha: 0.22),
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

class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.slide,
    required this.label,
    required this.active,
  });

  final _Slide slide;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final hero = YbArcHero(
      depth: 30,
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 8),
      child: ExcludeSemantics(
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: FittedBox(
                    child: MediaQuery.withNoTextScaling(child: slide.art),
                  ),
                ),
              ),
            ),
            // Pemandu berdiri di kiri bawah, tangannya menunjuk ke ilustrasi.
            SizedBox(
              height: _guideHeight,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Mascot(
                  pose: slide.pose,
                  height: _guideHeight,
                  active: active,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final text = Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
      child: Semantics(
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(slide.title, style: YbText.hero(size: 30)),
            ),
            const SizedBox(height: 8),
            Text(
              slide.body,
              style: YbText.body(size: 17, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
    // Layar pendek atau teks besar: ilustrasi diberi tinggi tetap dan isi
    // bisa digulir, supaya judul tidak terpotong.
    return LayoutBuilder(
      builder: (context, box) => box.maxHeight < 600
          ? ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(height: 300 + _guideHeight, child: hero),
                text,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: hero),
                text,
              ],
            ),
    );
  }
}

/// Tinggi pemandu di tiap slide.
const _guideHeight = 210.0;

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

// ---------------------------------------------------------------------------
// Ilustrasi. Dibangun dari bentuk komponen app supaya pengguna mengenalinya
// nanti, diisi contoh karangan supaya langsung terbaca gunanya.

const _artSize = Size(300, 220);

/// Kartu putih ilustrasi, dengan bayangan biru malam yang lembut.
class _ArtCard extends StatelessWidget {
  const _ArtCard({required this.child, this.width});

  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      // Di mode gelap warna kartu biasa hampir sama dengan latar biru malam
      // di belakangnya, jadi kartunya dibuat lebih terang dan bertepi.
      color: YbColors.isDark ? YbBrand.nightRaised : YbColors.surface,
      border: YbColors.isDark
          ? Border.all(color: Colors.white.withValues(alpha: 0.16))
          : null,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      boxShadow: [
        BoxShadow(
          color: YbPalette.light.night.withValues(alpha: 0.35),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: child,
  );
}

/// Judul dan keterangan contoh di dalam ilustrasi.
class _Sample extends StatelessWidget {
  const _Sample(this.title, this.detail);

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        style: YbText.body(size: 15, weight: FontWeight.w700),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      Text(
        detail,
        style: YbText.body(size: 12, color: YbColors.muted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}

/// Label kecil seperti [YbTag].
class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.icon, this.background, this.foreground});

  final String text;
  final IconData? icon;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? YbColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background ?? YbColors.primarySoft,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: YbText.body(size: 12, weight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Lingkaran pengganti foto orang atau logo PB.
class _Dot extends StatelessWidget {
  const _Dot({this.size = 36, this.icon});

  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: YbColors.primarySoft,
      shape: BoxShape.circle,
    ),
    child: icon == null
        ? null
        : Icon(icon, size: size * 0.5, color: YbColors.primary),
  );
}

/// Pil limau yang mengambang, satu-satunya sorotan di tiap ilustrasi.
class _AccentPill extends StatelessWidget {
  const _AccentPill(this.text, this.icon);

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: YbColors.accent,
      borderRadius: BorderRadius.circular(YbRadius.pill),
      boxShadow: [
        BoxShadow(
          color: YbPalette.light.night.withValues(alpha: 0.4),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: YbColors.onAccent),
        const SizedBox(width: 6),
        Text(
          text,
          style: YbText.body(
            size: 14,
            weight: FontWeight.w700,
            color: YbColors.onAccent,
          ),
        ),
      ],
    ),
  );
}

/// Kolom cari dan kartu PB yang cocok.
class _FindArt extends StatelessWidget {
  const _FindArt();

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: _artSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 18,
            right: 18,
            top: 0,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: YbBrand.nightRaised,
                borderRadius: BorderRadius.circular(YbRadius.pill),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 20, color: YbColors.onNight),
                  const SizedBox(width: 8),
                  Text(
                    'Cari PB',
                    style: YbText.body(
                      size: 14,
                      color: YbColors.onNight.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 60,
            child: _ArtCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      _Dot(size: 40, icon: Icons.sports_tennis_rounded),
                      SizedBox(width: 12),
                      Expanded(
                        child: _Sample('PB Garuda Muda', 'Gubeng · 1,2 km'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      const _Pill('Pemula'),
                      const _Pill('Rabu malam'),
                      _Pill(
                        'Dekat',
                        icon: Icons.near_me_rounded,
                        background: YbColors.successSoft,
                        foreground: YbColors.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Positioned(
            right: 6,
            top: 162,
            child: _AccentPill('Cocok untukmu', Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

/// Tiket sesi dengan orang yang ikut dan status iuran.
class _PlayArt extends StatelessWidget {
  const _PlayArt();

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: _artSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 28,
            child: _ArtCard(
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'RABU',
                          style: YbText.body(
                            size: 12,
                            weight: FontWeight.w700,
                            color: YbColors.primary,
                          ),
                        ),
                        Text('19.00', style: YbText.score(size: 34)),
                      ],
                    ),
                    const SizedBox(width: 14),
                    VerticalDivider(width: 1, color: YbColors.line),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const _Sample('Latihan rutin', 'GOR Sukolilo'),
                          const SizedBox(height: 10),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                for (var i = 0; i < 5; i++)
                                  Icon(
                                    Icons.person_rounded,
                                    size: 20,
                                    color: i < 4
                                        ? YbColors.primary
                                        : YbColors.line,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 118,
            child: _Pill(
              'Iuran lunas',
              icon: Icons.check_circle_rounded,
              background: YbColors.successSoft,
              foreground: YbColors.success,
            ),
          ),
          const Positioned(
            right: 6,
            top: 112,
            child: _AccentPill('Ikut sesi', Icons.event_available_rounded),
          ),
        ],
      ),
    );
  }
}

/// Daftar hadir member dan ringkasan iuran untuk pengurus.
class _ManageArt extends StatelessWidget {
  const _ManageArt();

  @override
  Widget build(BuildContext context) {
    Widget row(String name, bool present) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: YbColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              name[0],
              style: YbText.body(
                size: 13,
                weight: FontWeight.w700,
                color: YbColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: YbText.body(size: 14, weight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Icon(
            present ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 22,
            color: present ? YbColors.success : YbColors.control,
          ),
        ],
      ),
    );
    return SizedBox.fromSize(
      size: _artSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: _ArtCard(
              width: 230,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kehadiran',
                    style: YbText.body(size: 14, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  row('Andi Pratama', true),
                  row('Sinta Dewi', true),
                  row('Budi Santoso', false),
                ],
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: -40,
            child: _ArtCard(
              width: 150,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Iuran',
                    style: YbText.body(size: 13, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: 0.7,
                      minHeight: 8,
                      color: YbColors.primary,
                      backgroundColor: YbColors.primarySoft,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '7 dari 10 lunas',
                    style: YbText.body(size: 12, color: YbColors.muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
