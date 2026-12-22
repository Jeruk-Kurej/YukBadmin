import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/motion.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../state/providers.dart';
import 'join_sheet.dart';
import 'public_members.dart';
import 'level_guide.dart';
import 'pb_card.dart';
import '../../../core/widgets/covers.dart';
import '../../manage/data/manage_models.dart' show initialsOf;
import '../../manage/state/manage_providers.dart' show manageProvider;
import '../../manage/pages/manage_widgets.dart' show openExternal;
import '../../../core/widgets/photo.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusBadge;

/// P8 dan P9 Detail PB, digabung jadi satu halaman gulir.
class PbDetailPage extends ConsumerWidget {
  const PbDetailPage({super.key, required this.pbId, this.heroTag});

  final String pbId;

  /// Penanda foto kartu yang dibuka (lihat [YbShared]).
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pb = ref.watch(pbByIdProvider(pbId));
    return pb.when(
      loading: () => const _Placeholder(center: YbLoading()),
      error: (_, _) => _Placeholder(
        child: YbEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'PB gagal dimuat',
          message: 'Periksa koneksimu, lalu coba lagi.',
          actionLabel: 'Coba lagi',
          onAction: () => ref.invalidate(pbListProvider),
        ),
      ),
      data: (pb) =>
          pb == null ? const _NotFound() : _Detail(pb: pb, heroTag: heroTag),
    );
  }
}

/// Halaman pengganti selama isi PB belum ada, selalu dengan tombol kembali.
class _Placeholder extends StatelessWidget {
  const _Placeholder({this.child, this.center});

  /// Kartu di bawah tombol kembali.
  final Widget? child;

  /// Isi di tengah layar, misalnya pemuat.
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            if (center != null) Center(child: center),
            SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const YbBackButton(),
                  const SizedBox(height: 20),
                  ?child,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => _Placeholder(
    child: YbEmptyState(
      icon: Icons.search_off,
      title: 'PB ini tidak ditemukan',
      message: 'Mungkin sudah dihapus pengurusnya. Coba cari PB lain.',
      actionLabel: 'Cari PB',
      onAction: () => context.go('/cari'),
    ),
  );
}

class _Detail extends StatefulWidget {
  const _Detail({required this.pb, this.heroTag});

  final Pb pb;
  final String? heroTag;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  static const _heroHeight = 380.0;
  static const _sheetRadius = 28.0;

  /// True setelah gambar hero tergulir habis, sehingga status bar berada di
  /// atas latar terang dan ikonnya harus gelap.
  var _collapsed = false;

  Pb get pb => widget.pb;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    // Tinggi maksimum dan minimum SliverAppBar sama-sama sudah memuat
    // padding status bar, jadi jarak gulir sampai menciut tidak bergantung
    // padanya.
    final threshold = _heroHeight - 100;
    final collapsed = n.metrics.pixels > threshold;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    return false;
  }

  Future<void> _openMaps(BuildContext context) async {
    final query = Uri.encodeComponent('${pb.venue}, ${pb.district}, Surabaya');
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    final ok = await openExternal(uri);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Google Maps tidak bisa dibuka di perangkat ini.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Bilah judul tembus pandang yang sama dengan layar tab: nama PB
          // muncul setelah hero tergulir.
          YbCollapsingTitle(
            title: pb.name,
            threshold: _heroHeight - 100,
            darkTop: true,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: _heroHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _Hero(pb: pb, heroTag: widget.heroTag),
                          // Lembar terang bersudut melengkung di atas hero.
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              height: _sheetRadius,
                              decoration: BoxDecoration(
                                color: YbColors.bg,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(_sheetRadius),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.list(
                      children: [
                        _ScoreStrip(pb: pb),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final type in pb.memberTypes)
                              memberTypeTag(type),
                            if (pb.levelTest)
                              const YbTag(
                                'Ada tes level',
                                tone: YbTagTone.accent,
                                icon: Icons.sports_tennis,
                              ),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                              ),
                              onPressed: () => showLevelGuide(
                                context,
                                highlight: pb.minLevel,
                              ),
                              child: Text(
                                'Panduan level ›',
                                style: YbText.body(
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: YbColors.primaryDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _FitCard(pb: pb),
                        const _Heading('Tentang'),
                        Text(
                          pb.about,
                          style: YbText.body(
                            color: YbColors.muted,
                            height: 1.5,
                          ),
                        ),
                        if (pb.photoPaths.isNotEmpty) ...[
                          const _Heading('Galeri'),
                          PhotoGallery(paths: pb.photoPaths),
                        ],
                        const _Heading('Jadwal'),
                        YbGroup(
                          children: [
                            for (final session in pb.sessions)
                              YbListRow(
                                icon: Icons.event_outlined,
                                title: session.dayName,
                                subtitle:
                                    '${session.timeRange} · ${session.venue}',
                              ),
                          ],
                        ),
                        const _Heading('Iuran'),
                        YbGroup(
                          children: [
                            if (pb.monthlyFee != null &&
                                pb.memberTypes.contains(MemberType.tetap))
                              _FeeRow(
                                type: MemberType.tetap,
                                amount: pb.monthlyFee!,
                                unit: 'per bulan',
                              ),
                            _FeeRow(
                              type:
                                  pb.memberTypes.contains(MemberType.insidental)
                                  ? MemberType.insidental
                                  : MemberType.tetap,
                              amount: pb.feePerSession,
                              unit: 'per sesi',
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Sewa lapangan sudah termasuk. Pembayaran di luar app.',
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                        const _Heading('Lokasi'),
                        YbGroup(
                          children: [
                            YbListRow(
                              icon: Icons.place_outlined,
                              title: 'Buka di Google Maps',
                              subtitle: '${pb.venue}, ${pb.district}',
                              onTap: () => _openMaps(context),
                            ),
                          ],
                        ),
                        const _Heading('Aturan main'),
                        if (pb.rules.isEmpty)
                          Text(
                            'Pengurus belum menulis aturan main.',
                            style: YbText.body(color: YbColors.muted),
                          )
                        else
                          YbCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final (i, rule) in pb.rules.indexed)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      bottom: i == pb.rules.length - 1 ? 0 : 12,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: Icon(
                                            Icons.check_circle_rounded,
                                            size: 18,
                                            color: YbColors.success,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            rule,
                                            style: YbText.body(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        const _Heading('Member'),
                        PublicMembersSection(pb: pb),
                        const _Heading('Pengurus'),
                        YbGroup(
                          children: [
                            YbListRow(
                              leading: YbAvatar(pb.manager.initials, size: 40),
                              title: pb.manager.name,
                              subtitle: 'Pengurus PB',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Tombol kembali dan simpan tetap di tempat, di atas hero maupun
          // bilah judul.
          Positioned(
            top: MediaQuery.paddingOf(context).top,
            left: 16,
            right: 16,
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  const YbBackButton(),
                  const Spacer(),
                  _ManagerEdit(pb: pb, onNight: !_collapsed),
                  SaveStar(pb: pb, onNight: !_collapsed),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: YbColors.bg),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: JoinBar(pb: pb),
          ),
        ),
      ),
    );
  }
}

/// Tombol Ubah untuk pengurus PB ini: membuka Profil PB (foto sampul,
/// logo, deskripsi, lokasi, dan lainnya). Pengunjung lain tidak melihatnya.
class _ManagerEdit extends ConsumerWidget {
  const _ManagerEdit({required this.pb, required this.onNight});

  final Pb pb;
  final bool onNight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(manageProvider.select((s) => s.pb?.id)) == pb.id;
    if (!mine) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconButton(
        tooltip: 'Ubah profil PB',
        style: onNight
            ? IconButton.styleFrom(
                backgroundColor: YbColors.night.withValues(alpha: 0.45),
                fixedSize: const Size(44, 44),
              )
            : null,
        onPressed: () => context.push('/kelola/profil'),
        icon: Icon(
          Icons.edit_outlined,
          color: onNight ? YbColors.onNight : YbColors.ink,
          size: onNight ? 22 : 24,
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 10),
    child: YbSectionTitle(text),
  );
}

/// Hero berfoto Detail PB (P8): label sorotan, level papan skor, dan nama
/// miring di atas foto, sama dengan kartu PB di Cari PB.
class _Hero extends StatelessWidget {
  const _Hero({required this.pb, this.heroTag});

  final Pb pb;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final tag = pbHighlight(pb);
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final place = [
      pb.venue,
      pb.district,
      if (pb.foundedYear != null) 'sejak ${pb.foundedYear}',
    ].join(' · ');
    return Stack(
      fit: StackFit.expand,
      children: [
        YbShared(
          tag: heroTag,
          child: PbCover(pb: pb, showLamps: false),
        ),
        const PbCoverShade(),
        if (pb.photoPaths.isNotEmpty)
          Positioned.fill(
            child: ZoomablePhoto(
              key: const ValueKey('sampul-pb'),
              paths: pb.photoPaths,
              label: 'Perbesar foto ${pb.name}',
              child: const SizedBox.expand(),
            ),
          ),
        Positioned(
          right: 16,
          top: top,
          child: PbLevelBadge(range: pb.levelRange, size: 40),
        ),
        Positioned(
          left: 16,
          right: 16,
          // Di atas lembar terang melengkung setinggi 28.
          bottom: 44,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tag != null) ...[
                PbHighlightTag(tag),
                const SizedBox(height: 10),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (pb.logoPath != null) ...[
                    YbAvatar(
                      initialsOf(pb.name),
                      size: 44,
                      photoPath: pb.logoPath,
                      zoomable: true,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      pb.name,
                      style: YbText.hero(size: 32, color: YbColors.onNight),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (pb.isPlus(DateTime.now())) ...[
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: PlusBadge(),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                place,
                style: YbText.body(size: 14, color: YbColors.onNight),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Strip angka papan skor di bawah hero: tempat terisi, iuran, sesi.
class _ScoreStrip extends StatelessWidget {
  const _ScoreStrip({required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: YbDepth.surface(raised: false),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _Stat(
              value: '${pb.memberCount}/${pb.quota}',
              label: 'tempat terisi',
            ),
            VerticalDivider(width: 1, color: YbColors.line),
            _Stat(
              value: formatRupiahShort(pb.feePerSession).replaceFirst('Rp', ''),
              label: 'per sesi',
            ),
            VerticalDivider(width: 1, color: YbColors.line),
            _Stat(value: '${pb.sessions.length}×', label: 'sesi/minggu'),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: YbText.score(size: 26)),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: YbText.body(size: 13, color: YbColors.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.type, required this.amount, required this.unit});

  final MemberType type;
  final int amount;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: memberTypeTag(type),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatRupiah(amount), style: YbText.display(size: 18)),
              Text(unit, style: YbText.body(size: 13, color: YbColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Kecocokan singkat dengan preferensi pemain, sebagai chip kecil. Hanya
/// yang bisa dinilai yang tampil; kalau preferensi kosong, tidak ada yang
/// ditampilkan. Status kuota sudah ada di kepala halaman.
class _FitCard extends ConsumerWidget {
  const _FitCard({required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final level = prefs.level;
    final days = pb.sessions
        .where((s) => prefs.weekdays.contains(s.weekday))
        .map((s) => s.dayName)
        .toSet()
        .toList();

    final chips = <(bool, String)>[
      if (level != null)
        pb.acceptsLevel(level)
            ? (true, 'Level cocok')
            : level.index < pb.minLevel.index
            ? (false, 'Mulai ${pb.minLevel.label}')
            : (false, 'Maks. ${pb.maxLevel.label}'),
      if (prefs.weekdays.isNotEmpty)
        days.isNotEmpty
            ? (true, 'Main ${days.join(', ')}')
            : (false, 'Beda hari main'),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (ok, text) in chips)
            YbTag(
              text,
              tone: ok ? YbTagTone.success : YbTagTone.warning,
              icon: ok ? Icons.check_rounded : Icons.info_outline,
            ),
        ],
      ),
    );
  }
}
