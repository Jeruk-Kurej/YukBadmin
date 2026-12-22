import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Logo YukBadmin: shuttlecock dengan lima bulu (biru malam, dua biru, dua limau),
/// sama dengan komponen "V5 / Logo" di Figma Final Design V5.
class YbLogoMark extends StatelessWidget {
  const YbLogoMark({super.key, this.width = 40, this.onDark = false});

  final double width;

  /// Versi untuk latar biru malam: bagian gelap jadi putih.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, width * 170 / 200),
        painter: _LogoPainter(onDark: onDark, gap: YbColors.bg),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.onDark, required this.gap});

  final bool onDark;
  final Color gap;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    canvas.translate(58, 128);
    final night = onDark ? Colors.white : YbPalette.light.night;
    final bandGap = onDark ? YbPalette.light.night : gap;
    final feathers = <(double, double, Color)>[
      (-62, 132, night),
      (-47, 136, onDark ? YbBrand.featherBlueOnDark : YbBrand.featherBlue),
      (
        -32,
        134,
        onDark ? YbBrand.featherBlueLightOnDark : YbBrand.featherBlueLight,
      ),
      (-17, 130, YbBrand.featherLime),
      (-3, 124, YbPalette.light.accent),
    ];
    final edge = Paint()
      ..color = onDark ? YbPalette.light.night : gap
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final (deg, len, color) in feathers) {
      canvas.save();
      canvas.rotate(deg * math.pi / 180);
      final path = Path()
        ..moveTo(26, -6)
        ..lineTo(len, -12)
        ..quadraticBezierTo(len + 11, 0, len, 12)
        ..lineTo(26, 6)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, edge);
      canvas.restore();
    }
    canvas.save();
    canvas.rotate(-32 * math.pi / 180);
    final cork = Paint()..color = night;
    canvas.drawPath(
      Path()
        ..moveTo(-4, -24)
        ..lineTo(24, -20)
        ..lineTo(24, 20)
        ..lineTo(-4, 24)
        ..close(),
      cork,
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(-4, 0), radius: 24),
      math.pi / 2,
      math.pi,
      true,
      cork,
    );
    final band = Paint()..color = bandGap;
    canvas.drawRect(const Rect.fromLTRB(4, -23, 8, 23), band);
    canvas.drawRect(const Rect.fromLTRB(14, -21.5, 18, 21.5), band);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.onDark != onDark || old.gap != gap;
}

/// Logo dengan tulisan "YukBadmin" di sampingnya.
class YbLogo extends StatelessWidget {
  const YbLogo({super.key, this.size = 44, this.onDark = false});

  /// Lebar tanda shuttlecock. Tulisan mengikuti ukurannya.
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'YukBadmin',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          YbLogoMark(width: size, onDark: onDark),
          const SizedBox(width: 6),
          Text(
            'YukBadmin',
            style: YbText.body(
              size: size * 0.42,
              weight: FontWeight.w800,
              color: onDark ? YbColors.onNight : YbPalette.light.night,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hero biru malam dengan tepi bawah melengkung seperti busur (Beranda dan
/// Akun di Final Design V5). Isinya sudah diberi jarak dari status bar.
class YbArcHero extends StatelessWidget {
  const YbArcHero({
    super.key,
    required this.child,
    this.depth = 34,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 0),
    this.slashes = true,
  });

  final Widget child;

  /// Selisih tinggi antara sisi dan tengah busur.
  final double depth;
  final EdgeInsets padding;

  /// Garis miring limau di kanan bawah.
  final bool slashes;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
      child: PhysicalShape(
        clipper: _ArcClipper(depth),
        clipBehavior: Clip.antiAlias,
        color: YbColors.night,
        elevation: 3,
        shadowColor: YbPalette.light.night.withValues(alpha: 0.35),
        child: CustomPaint(
          painter: _CourtPainter(
            slashes: slashes,
            bottomInset: depth,
            // Garis miring mulai di bawah baris tombol teratas (logo,
            // lonceng) supaya tidak menimpa tombol di HP berponi.
            slashTop: top + padding.top + 56,
          ),
          child: Padding(
            padding: padding.copyWith(
              top: padding.top + top,
              bottom: padding.bottom + depth,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ArcClipper extends CustomClipper<Path> {
  const _ArcClipper(this.depth);

  final double depth;

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - depth)
    ..quadraticBezierTo(
      size.width / 2,
      size.height + depth,
      0,
      size.height - depth,
    )
    ..close();

  @override
  bool shouldReclip(_ArcClipper old) => old.depth != depth;
}

/// Garis lapangan samar dan garis miring limau sebagai hiasan hero.
class _CourtPainter extends CustomPainter {
  const _CourtPainter({
    required this.slashes,
    required this.bottomInset,
    required this.slashTop,
  });

  final bool slashes;
  final double bottomInset;
  final double slashTop;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [YbBrand.nightGlow.withValues(alpha: 0.55), Colors.transparent],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glow);

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final w = size.width;
    final h = size.height;
    // Garis lapangan dalam perspektif, dari kanan bawah.
    canvas.drawLine(Offset(w * 0.45, h), Offset(w * 0.62, h * 0.35), line);
    canvas.drawLine(Offset(w * 1.05, h), Offset(w * 0.88, h * 0.35), line);
    canvas.drawLine(Offset(w * 0.58, h * 0.5), Offset(w * 0.98, h * 0.5), line);
    canvas.drawLine(Offset(w * 0.75, h), Offset(w * 0.75, h * 0.35), line);

    if (!slashes) return;
    // Dua garis miring limau di pojok kanan atas, jauh dari tombol dan teks.
    final lime = Paint()..color = YbPalette.light.accent;
    final top = slashTop;
    canvas.drawPath(
      Path()
        ..moveTo(w - 30, top)
        ..lineTo(w, top)
        ..lineTo(w - 60, top + 64)
        ..lineTo(w - 90, top + 64)
        ..close(),
      lime,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w, top + 30)
        ..lineTo(w, top + 52)
        ..lineTo(w - 34, top + 94)
        ..lineTo(w - 56, top + 94)
        ..close(),
      lime..color = lime.color.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_CourtPainter old) =>
      old.slashes != slashes ||
      old.bottomInset != bottomInset ||
      old.slashTop != slashTop;
}

/// Kepala halaman biru malam dengan lembar terang melengkung di bawahnya
/// (Cari PB dan Perlengkapan di Final Design V5).
class YbSheetHeader extends StatelessWidget {
  const YbSheetHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 20),
  });

  final Widget child;
  final EdgeInsets padding;

  static const radius = 28.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
      child: ColoredBox(
        color: YbColors.night,
        child: CustomPaint(
          painter: const _CourtPainter(
            slashes: false,
            bottomInset: 0,
            slashTop: 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: padding.copyWith(top: padding.top + top),
                child: child,
              ),
              Container(
                height: radius,
                decoration: BoxDecoration(
                  color: YbColors.bg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(radius),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon bulat transparan di atas latar biru malam.
class YbNightIconButton extends StatelessWidget {
  const YbNightIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.12),
      fixedSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 22, color: YbColors.onNight),
  );
}

/// Chip pintasan biru di tepi busur hero (Main malam, Akhir pekan, Pemula).
class YbHeroChip extends StatelessWidget {
  const YbHeroChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: YbBrand.nightRaised,
        elevation: 4,
        shadowColor: YbPalette.light.night.withValues(alpha: 0.5),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ybMinTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: YbColors.accent),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kepala biru malam untuk layar tab dan layar dorongan (Final Design V5).
///
/// [back] `true`: tombol kembali bulat dan judul 22, untuk layar tujuan
/// (Iuran sesi, Detail member). [back] `false`: judul besar miring seperti
/// "Cari PB", untuk layar tab (Member, Jadwal, Iuran).
class YbNightHeader extends StatelessWidget {
  const YbNightHeader({
    super.key,
    required this.title,
    this.back = true,
    this.onBack,
    this.trailing,
    this.bottom,
  });

  final String title;
  final bool back;

  /// Pengganti aksi kembali bawaan (`maybePop`, jadi [DiscardGuard] tetap bertanya), misalnya untuk kembali
  /// ke langkah sebelumnya di layar yang sama.
  final VoidCallback? onBack;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return YbSheetHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (back)
            // Sejajar tombol kembali, di tengah layar.
            SizedBox(
              height: math.max(
                48,
                MediaQuery.textScalerOf(context).scale(20) * 1.4 + 4,
              ),
              child: NavigationToolbar(
                leading: Center(
                  widthFactor: 1,
                  child: YbNightIconButton(
                    icon: ybBackIcon,
                    tooltip: 'Kembali',
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  ),
                ),
                middle: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: YbText.display(size: 20, color: YbColors.onNight),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                trailing: trailing == null
                    ? null
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: trailing!,
                      ),
                middleSpacing: 8,
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: YbText.hero(size: 32, color: YbColors.onNight),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  // Lebar dibatasi, bukan Flexible: Flexible membagi ruang
                  // sama rata dengan judul sehingga tombol tidak menempel ke
                  // kanan.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: trailing!,
                  ),
                ],
              ],
            ),
          if (bottom != null) ...[
            const SizedBox(height: 12),
            DefaultTextStyle.merge(
              style: YbText.body(
                size: 14,
                color: YbColors.onNight.withValues(alpha: 0.75),
              ),
              child: bottom!,
            ),
          ],
        ],
      ),
    );
  }
}

/// Tombol pil terang di kepala biru malam, misalnya "+ Tambah".
class YbNightPill extends StatelessWidget {
  const YbNightPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: YbColors.surface,
      foregroundColor: YbColors.ink,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
    ),
    icon: Icon(icon, size: 20),
    label: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: YbText.body(size: 15, weight: FontWeight.w600),
    ),
  );
}

/// Kepala biru malam di atas isi halaman. Jarak status bar sudah dipakai
/// kepala, jadi `SafeArea` di dalam [body] tidak menambah jarak atas lagi.
///
/// Kepala ikut tergulir bersama isi (NestedScrollView), lalu bilah judul
/// ringkas berkaca buram muncul di atas, sama seperti layar tab. Daftar di
/// [body] memakai PrimaryScrollController (jangan beri `controller` sendiri)
/// supaya gulirannya tersambung dengan kepala.
class YbNightLayout extends StatefulWidget {
  const YbNightLayout({super.key, required this.header, required this.body});

  final YbNightHeader header;
  final Widget body;

  @override
  State<YbNightLayout> createState() => _YbNightLayoutState();
}

class _YbNightLayoutState extends State<YbNightLayout> {
  final _outer = ScrollController();
  final _body = FocusNode(canRequestFocus: false, skipTraversal: true);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    _body.dispose();
    _outer.dispose();
    super.dispose();
  }

  /// Di NestedScrollView, gulir beranimasi pada daftar di dalam tidak jalan
  /// selama kepala masih terbuka. Kepala ditutup dulu saat kolom isian di
  /// layar ini aktif, supaya kolom tetap digulir ke atas papan ketik.
  void _onFocus() {
    if (!_body.hasFocus || !_outer.hasClients) return;
    // Hanya untuk kolom teks, bukan fokus lain (misalnya saat layar dibuka).
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() == null) {
      return;
    }
    final p = _outer.position;
    if (p.pixels < p.maxScrollExtent) _outer.jumpTo(p.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) => YbCollapsingTitle(
    title: widget.header.title,
    back: widget.header.back,
    onBack: widget.header.onBack,
    child: NestedScrollView(
      controller: _outer,
      headerSliverBuilder: (_, _) => [SliverToBoxAdapter(child: widget.header)],
      body: Focus(
        focusNode: _body,
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: widget.body,
        ),
      ),
    ),
  );
}

/// Aksi teks di kanan kepala biru malam, misalnya "Simpan" atau "Lihat".
class YbNightTextButton extends StatelessWidget {
  const YbNightTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  // Tombol kapsul kaca seperti tombol bilah navigasi iOS ("Edit"): latar
  // tembus pandang dengan garis tipis, jadi selalu terlihat di atas latar
  // biru malam.
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: YbColors.onNight,
      backgroundColor: Colors.white.withValues(alpha: 0.16),
      minimumSize: const Size(64, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: StadiumBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
      ),
    ),
    child: Text(label, style: YbText.body(size: 16, weight: FontWeight.w600)),
  );
}

/// Diberi tahu saat tab yang sedang aktif ditekan lagi: halamannya kembali ke
/// atas.
final ybTabReselected = YbSignal();

class YbSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Judul besar gaya iOS: judul besar ikut tergulir bersama isi, lalu bilah
/// judul ringkas di atas muncul pelan-pelan setelah judul besar lewat.
/// [child] adalah isi halaman yang bisa digulir (gulirannya dibaca lewat
/// notifikasi, jadi tidak perlu ScrollController).
///
/// Bilahnya kaca buram ([YbGlass]): isi yang tergulir tetap samar terlihat di
/// baliknya. Dengan [back], bilah ringkas juga berisi tombol kembali.
class YbCollapsingTitle extends StatefulWidget {
  const YbCollapsingTitle({
    super.key,
    required this.title,
    required this.child,
    this.darkTop = false,
    this.threshold = 56,
    this.back = false,
    this.onBack,
  });

  final String title;
  final Widget child;

  /// Tampilkan tombol kembali di bilah ringkas (layar dorongan).
  final bool back;

  /// Pengganti aksi kembali bawaan (`maybePop`, jadi [DiscardGuard] tetap bertanya).
  final VoidCallback? onBack;

  /// Jarak gulir sampai bilah ringkas mulai tampil.
  final double threshold;

  /// Bagian atas isinya gelap (misalnya foto) sehingga ikon status bar harus
  /// putih sampai bilah ringkas tampil. Kepala layar seperti `YbSheetHeader`
  /// sudah mengatur ikonnya sendiri.
  final bool darkTop;

  @override
  State<YbCollapsingTitle> createState() => _YbCollapsingTitleState();
}

class _YbCollapsingTitleState extends State<YbCollapsingTitle>
    with WidgetsBindingObserver {
  bool _compact = false;

  /// Posisi gulir halaman ini, dicatat saat pertama digulir.
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ybTabReselected.addListener(_toTop);
  }

  @override
  void dispose() {
    ybTabReselected.removeListener(_toTop);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// iOS: menekan bilah status menggulir ke atas.
  @override
  void handleStatusBarTap() => _toTop();

  void _toTop() {
    final position = _position;
    // Hanya halaman yang sedang terlihat: bukan tab lain, bukan halaman yang
    // tertutup halaman lain.
    if (position == null ||
        !position.hasContentDimensions ||
        position.pixels <= 0 ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(0);
    } else {
      position.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final source = n.context;
    if (source != null) _position = Scrollable.maybeOf(source)?.position;
    // Kepala yang lebih pendek dari ambang (misalnya kepala layar dorongan
    // di NestedScrollView) dianggap lewat begitu tergulir habis.
    final m = n.metrics;
    final compact =
        m.pixels > widget.threshold ||
        (m.maxScrollExtent > 0 &&
            m.maxScrollExtent < widget.threshold &&
            m.pixels >= m.maxScrollExtent);
    if (compact == _compact) return false;
    // Isi yang memendek (misalnya pindah ke halaman daftar yang lebih
    // pendek) memicu gulir saat tata letak; setState baru boleh setelahnya.
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _compact != compact) setState(() => _compact = compact);
      });
    } else {
      setState(() => _compact = compact);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // Ikon status bar gelap di latar terang, putih di atas latar gelap.
    final style = ybOverlay(
      lightStatus: YbColors.isDark || (widget.darkTop && !_compact),
      lightNav: YbColors.isDark,
    );
    // Tinggi bilah mengikuti ukuran teks HP.
    final height = math.max(
      ybIos ? 44.0 : 56.0,
      MediaQuery.textScalerOf(context).scale(17) * 1.4 + 8,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            // Bilah hanya berisi judul, jadi sentuhan diteruskan ke isi di
            // bawahnya. Tombol kembali dipasang terpisah di atasnya.
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _compact ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: ExcludeSemantics(
                  excluding: !_compact,
                  child: YbGlass.blurred(
                    child: Container(
                      height: top + height,
                      // Judul di tengah di kedua platform. Jarak 56 di kedua
                      // sisi: tempat tombol kembali, dan supaya tetap simetris.
                      padding: EdgeInsets.fromLTRB(56, top, 56, 0),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        // Tembus pandang seperti bilah navigasi iOS: isi di
                        // bawahnya samar terlihat.
                        color: YbGlass.fill,
                        border: Border(
                          bottom: BorderSide(color: YbGlass.edge, width: 0.5),
                        ),
                      ),
                      // Teks hanya dibangun saat bilah tampil, supaya judul
                      // tidak terbaca dua kali.
                      // RichText, bukan Text: judul ini salinan judul besar,
                      // jadi pencarian teks (find.text) tetap menemukan satu
                      // judul saja, yaitu judul besar beserta tombolnya.
                      child: !_compact
                          ? null
                          : RichText(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: MediaQuery.textScalerOf(context),
                              text: TextSpan(
                                text: widget.title,
                                style: YbText.body(
                                  size: 17,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.back && _compact)
            Positioned(
              left: 4,
              top: top,
              height: height,
              child: IconButton(
                tooltip: 'Kembali',
                onPressed:
                    widget.onBack ?? () => Navigator.of(context).maybePop(),
                icon: Icon(
                  ybBackIcon,
                  size: ybIos ? 26 : 24,
                  color: ybIos ? YbColors.primary : YbColors.ink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ilustrasi garis raket badminton miring dengan kok di dekatnya, untuk
/// kartu sorotan ([YbDepth.pop]). Hanya hiasan, tidak dibacakan.
class YbRacketArt extends StatelessWidget {
  const YbRacketArt({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(child: CustomPaint(painter: _RacketArt(color)));
  }
}

class _RacketArt extends CustomPainter {
  const _RacketArt(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final strings = Paint()
      ..color = color.withValues(alpha: 0.14)
      ..strokeWidth = 1;

    // Kepala raket: elips miring.
    canvas.save();
    canvas.translate(w * 0.62, h * 0.38);
    canvas.rotate(0.5);
    final head = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.62,
      height: h * 0.62,
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(head));
    for (var x = head.left; x < head.right; x += 9) {
      canvas.drawLine(Offset(x, head.top), Offset(x, head.bottom), strings);
    }
    for (var y = head.top; y < head.bottom; y += 9) {
      canvas.drawLine(Offset(head.left, y), Offset(head.right, y), strings);
    }
    canvas.restore();
    canvas.drawOval(head, stroke);
    // Leher dan gagang.
    canvas.drawLine(
      Offset(0, head.bottom),
      Offset(0, head.bottom + h * 0.5),
      stroke..strokeWidth = 4,
    );
    canvas.restore();

    // Kok: gabus bulat dan kerucut bulu.
    final shuttle = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final base = Offset(w * 0.12, h * 0.2);
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(-0.6);
    canvas.drawCircle(Offset.zero, 6, Paint()..color = color);
    final cone = Path()
      ..moveTo(-5, -4)
      ..lineTo(-12, -26)
      ..lineTo(12, -26)
      ..lineTo(5, -4);
    canvas.drawPath(cone, shuttle);
    canvas.drawLine(const Offset(-9, -17), const Offset(9, -17), shuttle);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RacketArt old) => old.color != color;
}
