import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../core/widgets/shared.dart';
import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/level_bar.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../state/providers.dart';
import 'contact_sheet.dart';
import 'join_sheet.dart';
import 'public_members.dart';
import 'fee_cards.dart';
import 'pb_card.dart';
import '../../../core/widgets/covers.dart';
import '../../location/data/place_name.dart';
import '../../location/state/location_providers.dart';
import '../../location/pages/map_parts.dart' show OsmCredit, OsmTiles;
import '../../manage/state/manage_providers.dart' show manageProvider;
import '../../manage/pages/manage_widgets.dart' show openExternal;
import '../../../core/widgets/photo.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusBadge;
import '../../moderation/pages/pb_actions.dart' show ReportPbRow;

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
          onAction: () => reloadPbs(ref),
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
              padding: const EdgeInsets.all(16),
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
      icon: Icons.search_off_rounded,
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

  static const heroHeight = 372.0;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  /// True setelah gambar hero tergulir habis, sehingga status bar berada di
  /// atas latar terang dan ikonnya harus gelap.
  var _collapsed = false;

  Pb get pb => widget.pb;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    // Tinggi maksimum dan minimum SliverAppBar sama-sama sudah memuat
    // padding status bar, jadi jarak gulir sampai menciut tidak bergantung
    // padanya.
    const threshold = _Detail.heroHeight - 100;
    final collapsed = n.metrics.pixels > threshold;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    return false;
  }

  Future<void> _openMaps(BuildContext context) async {
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${pb.venue}, ${placeLabel(pb.district, pb.area)}',
    });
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
            threshold: _Detail.heroHeight - 100,
            darkTop: true,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: _Detail.heroHeight,
                      child: _Hero(pb: pb, heroTag: widget.heroTag),
                    ),
                  ),
                  SliverToBoxAdapter(child: PbMembersBand(pb: pb)),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    sliver: SliverList.list(
                      children: [
                        PbFeeLine(pb: pb),
                        Divider(height: 32, color: YbColors.line),
                        _LevelSection(pb: pb),
                        _ScheduleSection(pb: pb),
                        if (pb.about.trim().isNotEmpty) ...[
                          const _Heading('Tentang', line: true),
                          Text(
                            pb.about.trim(),
                            style: YbText.body(
                              color: YbColors.muted,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (pb.rules.isNotEmpty) ...[
                          const _Heading('Aturan main'),
                          _Rules(rules: pb.rules),
                        ],
                        if (pb.photoPaths.isNotEmpty) ...[
                          const _Heading('Galeri'),
                          PhotoGallery(paths: pb.photoPaths),
                        ],
                        const _Heading('Iuran'),
                        PbFees(pb: pb),
                        _Heading(
                          'Lokasi',
                          trailing: TextButton(
                            onPressed: () => _openMaps(context),
                            style: TextButton.styleFrom(
                              foregroundColor: YbColors.primary,
                              padding: EdgeInsets.zero,
                              minimumSize: Size(ybMinTap, ybMinTap),
                              textStyle: YbText.body(
                                size: 13,
                                weight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('Google Maps'),
                          ),
                        ),
                        Consumer(
                          builder: (context, ref, _) => Text(
                            '${pb.venue}, ${pbPlace(pb, ref.watch(playerLocationProvider))}',
                            style: YbText.body(color: YbColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (pb.latitude != null && pb.longitude != null)
                    SliverToBoxAdapter(
                      child: _LocationMap(
                        pb: pb,
                        onTap: () => _openMaps(context),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    sliver: SliverList.list(
                      children: [
                        _Heading(
                          'Member',
                          trailing: Text(
                            '${pb.memberCount} orang',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        ),
                        PublicMembersGrid(pb: pb),
                        const _Heading('Pengurus'),
                        YbGroup(
                          children: [
                            YbListRow(
                              leading: YbAvatar(
                                pb.manager.initials,
                                size: 34,
                                photoPath: pb.manager.photoPath,
                                zoomable: true,
                              ),
                              title: pb.manager.name,
                              subtitle: 'Tanya jadwal atau coba main',
                              trailing: Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 22,
                                color: YbColors.primary,
                              ),
                              onTap: () => showContactSheet(context, pb),
                            ),
                          ],
                        ),
                        ReportPbRow(pb),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Tombol kembali dan simpan tetap di tempat, di atas hero maupun
          // bilah judul. Tingginya sama dengan bilah judul supaya sejajar
          // dengan nama PB.
          _Buttons(pb: pb, onNight: !_collapsed),
        ],
      ),
      bottomNavigationBar: JoinBar(pb: pb),
    );
  }
}

/// Tombol kembali, ubah, dan simpan di atas hero.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.pb, required this.onNight});

  final Pb pb;
  final bool onNight;

  @override
  Widget build(BuildContext context) => Positioned(
    top: MediaQuery.paddingOf(context).top,
    left: 16,
    right: 16,
    child: SizedBox(
      // Sama dengan tinggi bilah judul ringkas di [YbCollapsingTitle].
      height: math.max(
        ybIos ? 44.0 : 56.0,
        MediaQuery.textScalerOf(context).scale(17) * 1.4 + 8,
      ),
      child: Row(
        children: [
          YbBackButton(onPhoto: onNight),
          const Spacer(),
          _ManagerEdit(pb: pb, onNight: onNight),
          SaveStar(pb: pb, onNight: onNight),
        ],
      ),
    ),
  );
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
                backgroundColor: YbBrand.onPhoto,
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
  const _Heading(this.text, {this.trailing, this.line = false});

  final String text;

  /// Keterangan atau tautan di kanan judulnya.
  final Widget? trailing;

  /// Garis tipis pemisah di atasnya.
  final bool line;

  @override
  Widget build(BuildContext context) => Padding(
    // Tautan di kanannya sudah membawa ruang sendiri di atas dan bawahnya.
    padding: trailing is TextButton
        ? const EdgeInsets.only(top: 12)
        : EdgeInsets.only(top: line ? 12 : 24, bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line) ...[
          Divider(height: 1, color: YbColors.line),
          const SizedBox(height: 14),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [YbSectionTitle(text), ?trailing],
        ),
      ],
    ),
  );
}

/// Hero berfoto Detail PB (P8): logo dan nama PB yang besar di atas fotonya,
/// sama dengan kartu PB di Cari PB.
class _Hero extends ConsumerWidget {
  const _Hero({required this.pb, this.heroTag});

  final Pb pb;
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cover = PbCover(pb: pb, showLamps: false);
    return YbShared(
      tag: heroTag,
      picture: pb.photoPaths.isEmpty
          ? cover
          : ZoomablePhoto(
              key: const ValueKey('sampul-pb'),
              paths: pb.photoPaths,
              label: 'Perbesar foto ${pb.name}',
              child: cover,
            ),
      shades: [pbCoverShade()],
      above: Stack(children: [_Buttons(pb: pb, onNight: true)]),
      over: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (pb.logoPath != null) ...[
                PbLogoMark(pb: pb, size: 68, zoomable: true),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (pb.isPlus(DateTime.now())) ...[
                      const PlusBadge(),
                      const SizedBox(height: 8),
                    ],
                    YbSharedMark(
                      child: YbFitText(
                        pb.name,
                        style: YbText.score(
                          size: 54,
                          color: Colors.white,
                        ).copyWith(height: 0.95),
                        minSize: 30,
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        pbVenue(pb, ref.watch(playerLocationProvider)),
                        if (pb.foundedYear != null) 'sejak ${pb.foundedYear}',
                      ].join(' · '),
                      style: YbText.body(size: 14, color: Colors.white),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Level yang diterima sebagai batang F sampai S, lalu siapa yang boleh masuk.
class _LevelSection extends ConsumerWidget {
  const _LevelSection({required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = {
      for (final l in Level.values)
        if (pb.acceptsLevel(l)) l,
    };
    final muted = YbText.body(size: 13, color: YbColors.muted);
    final only = pb.memberTypes.length == 1 ? pb.memberTypes.single : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            YbSectionTitle('Level yang diterima'),
            Text(levelsLabel(range), style: muted),
          ],
        ),
        const SizedBox(height: 10),
        YbLevelBar(selected: range),
        const SizedBox(height: 8),
        if (_levelFit(pb, ref.watch(preferencesProvider).level) case final r?)
          _Fit(r),
        Text(switch (only) {
          null => 'Menerima member tetap dan insidental.',
          MemberType.tetap => 'Khusus member tetap, yang ikut tiap minggu.',
          MemberType.insidental => 'Khusus insidental, datang sesekali.',
        }, style: muted),
        if (pb.levelTest)
          Text(
            'Ada tes level: pengurus menilai permainanmu dulu.',
            style: muted,
          ),
      ],
    );
  }
}

/// Hari dan jam main. Tempatnya hanya ditulis kalau beda dari lokasi PB, karena
/// lokasi sudah punya bagian sendiri.
class _ScheduleSection extends ConsumerWidget {
  const _ScheduleSection({required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = YbText.body(size: 13, color: YbColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          'Jadwal',
          trailing: pb.sessions.isEmpty
              ? null
              : Text('${pb.sessions.length} kali seminggu', style: muted),
        ),
        if (pb.sessions.isEmpty)
          Text('Belum diisi. Tanya pengurus kapan biasanya main.', style: muted)
        else ...[
          for (final (i, session) in pb.sessions.indexed) ...[
            if (i > 0) Divider(height: 1, color: YbColors.line),
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.dayName,
                            style: YbText.body(weight: FontWeight.w600),
                          ),
                          if (session.venue != pb.venue)
                            Text(session.venue, style: muted),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          session.timeRange,
                          style: YbText.score(size: 22),
                          softWrap: false,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_dayFit(pb, ref.watch(preferencesProvider).weekdays)
              case final r?)
            _Fit(r),
          if (pb.courts case final courts?)
            Text('Biasanya $courts\u00A0lapangan per sesi.', style: muted),
        ],
      ],
    );
  }
}

/// Aturan main sebagai daftar bernomor tanpa kotak.
class _Rules extends StatelessWidget {
  const _Rules({required this.rules});

  final List<String> rules;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('aturan-main'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, rule) in rules.indexed)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 26),
                  child: Text(
                    '${i + 1}',
                    style: YbText.score(size: 20, color: YbBrand.step),
                  ),
                ),
                Expanded(
                  child: Text(rule, style: YbText.body(color: YbColors.muted)),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// "Senin", "Senin dan Rabu", "Senin, Rabu, dan Jumat".
String _joinDays(Iterable<int> days) =>
    joinWords([for (final d in days.toSet().toList()..sort()) dayNames[d]!]);

/// Kecocokan PB dengan pemain yang melihat. Yang tidak cocok disebut apa
/// adanya; yang belum diisi di preferensi tidak disebut.
typedef _Reason = ({bool ok, String text});

_Reason? _levelFit(Pb pb, Level? mine) {
  if (mine == null) return null;
  return pb.acceptsLevel(mine)
      ? (ok: true, text: 'Levelmu ${mine.label}, cocok di sini.')
      : (
          ok: false,
          text:
              'Levelmu ${mine.label}, PB ini '
              '${mine.index < pb.minLevel.index ? 'di atasmu' : 'di bawahmu'}.',
        );
}

_Reason? _dayFit(Pb pb, Set<int> mine) {
  if (mine.isEmpty) return null;
  final theirs = {for (final s in pb.sessions) s.weekday};
  final same = theirs.intersection(mine);
  return same.isEmpty
      ? (ok: false, text: 'Harimu ${_joinDays(mine)}, beda dengan PB ini.')
      : (ok: true, text: 'Hari ${_joinDays(same)} cocok dengan harimu.');
}

class _Fit extends StatelessWidget {
  const _Fit(this.reason);

  final _Reason reason;

  @override
  Widget build(BuildContext context) {
    final color = reason.ok ? YbColors.success : YbColors.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            reason.ok ? Icons.check_rounded : Icons.info_outline_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              reason.text,
              style: YbText.body(
                size: 14,
                weight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Peta kecil yang tidak bisa digeser. Ditekan untuk membuka Google Maps.
class _LocationMap extends StatelessWidget {
  const _LocationMap({required this.pb, required this.onTap});

  final Pb pb;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(pb.latitude!, pb.longitude!);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        button: true,
        label: 'Peta lokasi ${pb.name}. Buka di Google Maps',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            height: 170,
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: point,
                        initialZoom: 15,
                        backgroundColor: YbPalette.light.line,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.none,
                        ),
                      ),
                      children: [
                        const OsmTiles(),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: point,
                              width: 48,
                              height: 48,
                              alignment: Alignment.topCenter,
                              // Petanya selalu terang, juga di mode gelap.
                              child: Icon(
                                Icons.place_rounded,
                                size: 48,
                                color: YbPalette.light.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Positioned(left: 8, bottom: 6, child: OsmCredit()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
