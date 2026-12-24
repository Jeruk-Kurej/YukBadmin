import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/motion.dart';
import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../state/providers.dart';
import 'join_sheet.dart';
import 'public_members.dart';
import 'fee_cards.dart';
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

  /// Tinggi bilah judul ringkas, sama dengan hitungan [YbCollapsingTitle].
  static double _barHeight(BuildContext context) => math.max(
    ybIos ? 44.0 : 56.0,
    MediaQuery.textScalerOf(context).scale(17) * 1.4 + 8,
  );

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
                        const _Heading('Siapa yang diterima'),
                        _AcceptsCard(pb: pb),
                        _FitCard(pb: pb),
                        if (pb.about.trim().isNotEmpty) ...[
                          const _Heading('Tentang'),
                          Text(
                            pb.about.trim(),
                            style: YbText.body(
                              color: YbColors.muted,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (pb.photoPaths.isNotEmpty) ...[
                          const _Heading('Galeri'),
                          PhotoGallery(paths: pb.photoPaths),
                        ],
                        const _Heading('Jadwal'),
                        if (pb.sessions.isEmpty)
                          const _EmptyNote(
                            title: 'Jadwal belum diisi',
                            message:
                                'Tanya pengurus kapan PB ini biasanya main.',
                          )
                        else
                          _WeekBoard(pb: pb),
                        const _Heading('Iuran'),
                        FeeCards(pb: pb),
                        const _Heading('Lokasi'),
                        YbGroup(
                          look: YbCardLook.edged,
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
                          const _EmptyNote(
                            title: 'Belum ada aturan tertulis',
                            message: 'Tanya pengurus soal kok, sepatu, dan jam datang sebelum ikut main.',
                          )
                        else
                          _RulesBoard(rules: pb.rules),
                        const _Heading('Member'),
                        PublicMembersSection(pb: pb),
                        const _Heading('Pengurus'),
                        YbGroup(
                          look: YbCardLook.edged,
                          children: [
                            YbListRow(
                              leading: YbAvatar(
                                pb.manager.initials,
                                size: ybMinTap,
                                photoPath: pb.manager.photoPath,
                                zoomable: true,
                              ),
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
          // bilah judul. Tingginya sama dengan bilah judul supaya sejajar
          // dengan nama PB.
          Positioned(
            top: MediaQuery.paddingOf(context).top,
            left: 16,
            right: 16,
            child: SizedBox(
              height: _barHeight(context),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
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
                    child: YbFitText(
                      pb.name,
                      style: YbText.hero(size: 32, color: YbColors.onNight),
                      minSize: 20,
                      maxLines: 2,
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
    return YbCard(
      look: YbCardLook.edged,
      padding: const EdgeInsets.symmetric(vertical: 14),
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
            _Stat(value: '${pb.sessions.length}×', label: 'per minggu'),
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
              child: Text(
                value,
                style: YbText.score(size: 26),
                softWrap: false,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: YbText.body(size: 13, color: YbColors.muted),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Hari main PB dalam satu minggu: tujuh kotak hari, yang ada sesinya terisi,
/// lalu jamnya. Tempatnya hanya ditulis kalau beda dari lokasi PB, karena
/// lokasi sudah punya bagian sendiri.
class _WeekBoard extends StatelessWidget {
  const _WeekBoard({required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final days = {for (final s in pb.sessions) s.weekday};
    return YbCard(
      look: YbCardLook.edged,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (final MapEntry(key: day, value: name)
                      in dayShort.entries)
                    Expanded(child: _DayCell(name, on: days.contains(day))),
                ],
              ),
            ),
          ),
          for (final session in pb.sessions) ...[
            Divider(height: 1, color: YbColors.line),
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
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
                            Text(
                              session.venue,
                              style: YbText.body(
                                size: 13,
                                color: YbColors.muted,
                              ),
                            ),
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
                          style: YbText.score(size: 20),
                          softWrap: false,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell(this.name, {required this.on});

  final String name;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    margin: const EdgeInsets.symmetric(horizontal: 1),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? YbColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(YbRadius.sm),
    ),
    // Ketujuh hari harus sama besar, jadi pembesaran hurufnya dibatasi.
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          name,
          style: YbText.body(
            size: 13,
            weight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? YbColors.onPrimary : YbColors.muted,
          ),
          softWrap: false,
        ),
      ),
    ),
  );
}

/// Kotak putih bertepi tegas, sama dengan [YbCardLook.edged], untuk isi yang
/// memenuhi kotak sampai ke tepi. Garis tepinya digambar di atas isi supaya
/// lajur atau pita berwarna di dalamnya tidak menyisakan celah.
class _EdgedBox extends StatelessWidget {
  const _EdgedBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: YbColors.surface,
      borderRadius: BorderRadius.circular(YbRadius.lg),
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(YbRadius.lg),
      border: Border.all(color: YbDepth.popEdge, width: 1.5),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

/// Bagian yang belum diisi pengurus: tetap dalam wadah, bukan kalimat lepas.
class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    child: _TitledText(title: title, text: message),
  );
}

/// Judul tebal dengan satu kalimat di bawahnya.
class _TitledText extends StatelessWidget {
  const _TitledText({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: YbText.body(size: 16, weight: FontWeight.w700)),
      const SizedBox(height: 2),
      Text(text, style: YbText.body(size: 14, color: YbColors.muted)),
    ],
  );
}

/// Papan aturan main: nomor di lajur biru malam seperti papan skor, isinya di
/// sebelah kanan.
class _RulesBoard extends StatelessWidget {
  const _RulesBoard({required this.rules});

  final List<String> rules;

  @override
  Widget build(BuildContext context) {
    // Lajur nomor melebar bersama ukuran teks HP.
    final lane = math.max(
      48.0,
      MediaQuery.textScalerOf(context).scale(22) * 1.3 + 16,
    );
    return _EdgedBox(
      key: const ValueKey('aturan-main'),
      child: Column(
        children: [
          for (final (i, rule) in rules.indexed)
            MergeSemantics(
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: lane,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: YbColors.night,
                        border: i == 0
                            ? null
                            : Border(
                                top: BorderSide(
                                  color: YbColors.onNight.withValues(
                                    alpha: 0.24,
                                  ),
                                ),
                              ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: YbText.score(size: 22, color: YbColors.accent),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: i == 0
                            ? null
                            : BoxDecoration(
                                border: Border(top: YbDepth.hairline),
                              ),
                        child: Text(rule, style: YbText.body()),
                      ),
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

/// Siapa yang bisa masuk PB ini: jenis member yang diterima dan syarat tes
/// level. Berlaku untuk semua orang; kecocokan dengan pemain yang melihat ada
/// di [_FitCard].
class _AcceptsCard extends StatelessWidget {
  const _AcceptsCard({required this.pb});

  final Pb pb;

  static String _meaning(MemberType type) => switch (type) {
    MemberType.tetap => 'Ikut rutin setiap minggu',
    MemberType.insidental => 'Datang sesekali, bayar per sesi',
  };

  @override
  Widget build(BuildContext context) {
    final types = [
      for (final t in MemberType.values)
        if (pb.memberTypes.contains(t)) t,
    ];
    return _EdgedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, type) in types.indexed) ...[
                  if (i > 0) VerticalDivider(width: 1, color: YbColors.line),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: _TitledText(
                        title: types.length == 1
                            ? 'Khusus ${type.label.toLowerCase()}'
                            : type.label,
                        text: _meaning(type),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (pb.levelTest) ...[
            Divider(height: 1, color: YbColors.line),
            const Padding(
              padding: EdgeInsets.all(14),
              child: _TitledText(
                title: 'Ada tes level',
                text: 'Pengurus menilai permainanmu dulu sebelum menerima.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Senin", "Senin dan Rabu", "Senin, Rabu, dan Jumat".
String _joinDays(Iterable<int> days) {
  final names = [for (final d in days.toSet().toList()..sort()) dayNames[d]!];
  if (names.length < 3) return names.join(' dan ');
  return '${names.take(names.length - 1).join(', ')}, dan ${names.last}';
}

/// Satu alasan kecocokan: tanda milik pemain (level atau harinya) dan
/// penjelasannya.
typedef _Reason = ({bool ok, String mark, String title, String text});

/// Kecocokan PB dengan level dan hari main pemain yang sedang melihat, beserta
/// alasannya. Yang tidak cocok disebut apa adanya. Tanpa preferensi, tidak ada
/// yang ditampilkan.
class _FitCard extends ConsumerWidget {
  const _FitCard({required this.pb});

  final Pb pb;

  _Reason? _level(Level? mine) {
    if (mine == null) return null;
    final range = pb.minLevel == pb.maxLevel
        ? 'hanya menerima ${pb.minLevel.label}'
        : 'menerima ${pb.minLevel.label} sampai ${pb.maxLevel.label}';
    return (
      ok: pb.acceptsLevel(mine),
      mark: mine.label,
      title: pb.acceptsLevel(mine)
          ? 'Level cocok'
          : mine.index < pb.minLevel.index
          ? 'Level PB ini di atasmu'
          : 'Level PB ini di bawahmu',
      text: 'Levelmu ${mine.label}, PB ini $range.',
    );
  }

  _Reason? _days(Set<int> mine) {
    if (mine.isEmpty || pb.sessions.isEmpty) return null;
    final theirs = {for (final s in pb.sessions) s.weekday};
    final same = theirs.intersection(mine);
    final first = (same.isEmpty ? mine : same).reduce(math.min);
    return (
      ok: same.isNotEmpty,
      mark: dayShort[first]!,
      title: same.isNotEmpty ? 'Hari cocok' : 'Hari berbeda',
      text: same.isNotEmpty
          ? 'Main hari ${_joinDays(same)}, sama dengan harimu.'
          : 'Main hari ${_joinDays(theirs)}, harimu ${_joinDays(mine)}.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final reasons = [?_level(prefs.level), ?_days(prefs.weekdays)];
    if (reasons.isEmpty) return const SizedBox.shrink();

    final fits = reasons.where((r) => r.ok).length;
    final all = fits == reasons.length;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: _EdgedBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
              decoration: BoxDecoration(
                color: all ? YbColors.accent : YbColors.surface,
                border: Border(
                  bottom: BorderSide(color: YbDepth.popEdge, width: 1.5),
                ),
              ),
              child: Semantics(
                header: true,
                child: Text(
                  all
                      ? 'Cocok buat kamu'
                      : fits > 0
                      ? 'Sebagian cocok buat kamu'
                      : 'Kurang cocok buat kamu',
                  style: YbText.display(
                    size: 17,
                    color: all ? YbColors.onAccent : YbColors.ink,
                  ),
                ),
              ),
            ),
            for (final (i, r) in reasons.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: YbColors.line,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(child: _Mark(r.mark, on: r.ok)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TitledText(title: r.title, text: r.text),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kotak kecil berisi level atau hari pemain, seperti angka di papan skor:
/// limau kalau cocok, kosong kalau tidak.
class _Mark extends StatelessWidget {
  const _Mark(this.text, {required this.on});

  final String text;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    width: 46,
    height: 46,
    padding: const EdgeInsets.all(4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? YbColors.accent : YbColors.surface,
      borderRadius: BorderRadius.circular(YbRadius.sm),
      border: Border.all(
        color: on ? YbDepth.popEdge : YbColors.control,
        width: 1.5,
      ),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: YbText.score(
          size: 24,
          color: on ? YbColors.onAccent : YbColors.muted,
        ),
      ),
    ),
  );
}
