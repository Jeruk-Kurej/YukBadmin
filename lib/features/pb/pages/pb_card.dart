import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart' show YbPop;
import '../../../core/widgets/shared.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/photo.dart' show ZoomablePhoto;
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../../location/data/place_name.dart';
import '../../location/data/player_location.dart';
import '../../location/state/location_providers.dart';
import '../../manage/data/manage_models.dart' show initialsOf;
import 'pb_avatar.dart';
import 'public_members.dart' show publicMembersProvider;
import '../state/pb_relation.dart';
import '../state/providers.dart';
import '../../../core/widgets/covers.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusBadge;
import '../../auth/guest_gate.dart';

/// Membuka detail PB. Tamu diminta masuk dulu: daftar PB boleh dilihat tanpa
/// akun, isinya tidak.
Future<void> openPb(
  BuildContext context,
  String pbId, {
  String? heroTag,
}) async {
  if (!await requireLogin(
    context,
    'melihat detail PB',
    destination: '/pb/$pbId',
  )) {
    return;
  }
  if (!context.mounted) return;
  unawaited(context.push('/pb/$pbId', extra: heroTag));
}

/// Tombol bintang untuk menyimpan PB.
class SaveStar extends ConsumerWidget {
  const SaveStar({super.key, required this.pb, this.onNight = false});

  final Pb pb;

  /// Tombol bulat buram di atas hero berfoto (Detail PB).
  final bool onNight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedProvider.select((s) => s.contains(pb.id)));
    return IconButton(
      tooltip: saved ? 'Hapus dari tersimpan' : 'Simpan PB',
      style: onNight
          ? IconButton.styleFrom(
              backgroundColor: YbColors.night.withValues(alpha: 0.45),
              fixedSize: const Size(44, 44),
            )
          : null,
      onPressed: () async {
        if (!await requireLogin(
          context,
          'menyimpan PB',
          destination: '/pb/${pb.id}',
          savePb: pb.id,
          title: 'Simpan ${pb.name}?',
          leading: PbAvatar(name: pb.name, pb: pb, size: 56),
        )) {
          return;
        }
        if (!context.mounted) return;
        final nowSaved = ref.read(savedProvider.notifier).toggle(pb.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                nowSaved
                    ? '${pb.name} disimpan'
                    : '${pb.name} dihapus dari tersimpan',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
      },
      icon: YbPop(
        on: saved,
        child: Icon(
          saved ? Icons.star_rounded : Icons.star_outline_rounded,
          color: saved
              ? YbColors.accent
              : (onNight ? YbColors.onNight : YbColors.ink),
          size: onNight ? 24 : 26,
        ),
      ),
    );
  }
}

/// Label sorotan di pojok foto PB: sisa slot member hampir habis, slot
/// penuh, atau ramah pemula. Kosong kalau tidak ada yang perlu disorot.
String? pbHighlight(Pb pb) {
  final left = pb.quota - pb.memberCount;
  if (pb.isFull) return 'Slot penuh';
  if (left <= 8) return 'Sisa $left slot';
  if (pb.minLevel.index <= Level.e.index) return 'Ramah pemula';
  return null;
}

/// Gradasi biru malam di atas foto PB supaya teks putih tetap terbaca.
BoxDecoration pbCoverShade() => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      for (final a in const [0.66, 0.5, 0.0, 0.13, 0.95])
        YbColors.night.withValues(alpha: a),
    ],
    stops: const [0, 0.16, 0.4, 0.5, 1],
  ),
);

/// Gradasi di pita PB yang pendek: gelap di kiri, tempat namanya, supaya garis
/// lapangan tidak tampak mencoret tulisannya.
BoxDecoration pbBandShade() => BoxDecoration(
  gradient: LinearGradient(
    colors: [
      for (final a in const [0.9, 0.82, 0.3, 0.75])
        YbBrand.courtDeep.withValues(alpha: a),
    ],
    stops: const [0, 0.5, 0.78, 1],
  ),
);

/// Gradasi di foto kecil: hanya di bawah, tempat levelnya.
BoxDecoration pbThumbShade() => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      for (final a in const [0.0, 0.66, 0.95])
        YbColors.night.withValues(alpha: a),
    ],
    stops: const [0.4, 0.72, 1],
  ),
);

/// Yang perlu diketahui tentang PB ini dalam satu tulisan pendek. Hubungan akun
/// dengan PB-nya lebih penting daripada sisa slotnya.
String? pbStatus(Pb pb, PbRelation? relation) => switch (relation) {
  PbRelation.pengurus => 'Kamu pengurus',
  PbRelation.member => 'PB-mu',
  PbRelation.menunggu => 'Menunggu diterima',
  null => pbHighlight(pb),
};

/// Hari dan jam main pertama, misalnya "Rabu 19.00".
String _when(Pb pb) => switch (pb.sessions.firstOrNull) {
  final s? => '${s.dayName} ${s.start}',
  null => 'Belum ada jadwal',
};

/// "35rb". Di kartu angkanya besar, jadi "Rp" hanya untuk pembaca layar.
/// Di layar sempit mengecil, supaya tulisan di sampingnya tetap punya tempat.
Widget _price(Pb pb, double size) {
  final full = formatRupiahShort(pb.feePerSession);
  return ConstrainedBox(
    constraints: BoxConstraints(maxWidth: size * 3),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        full.replaceFirst('Rp', ''),
        semanticsLabel: '$full per sesi',
        softWrap: false,
        style: YbText.score(size: size),
      ),
    ),
  );
}

/// Wajah member yang membuka profilnya, lalu sisanya sebagai angka. Kalau
/// belum ada yang membukanya, jumlah membernya yang ditulis.
class PbFaces extends ConsumerWidget {
  const PbFaces({super.key, required this.pb, this.size = 34, this.ring});

  final Pb pb;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(publicMembersProvider(pb.id)).value ?? const [];
    final count = '${pb.memberCount} member';
    if (members.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.groups_outlined, size: 20, color: YbColors.muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              count,
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ),
        ],
      );
    }
    return Semantics(
      label: count,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: YbFaces(
          initials: [for (final m in members) initialsOf(m.name)],
          photos: [for (final m in members) m.avatarUrl],
          total: math.max(pb.memberCount, members.length),
          max: 4,
          size: size,
          ring: ring ?? YbColors.surface,
        ),
      ),
    );
  }
}

/// Logo PB bertepi putih di atas fotonya.
class PbLogoMark extends StatelessWidget {
  const PbLogoMark({
    super.key,
    required this.pb,
    this.size = 52,
    this.zoomable = false,
  });

  final Pb pb;
  final double size;

  /// Ditekan untuk melihat logonya lebih besar.
  final bool zoomable;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2.5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(size * 0.24 + 2.5),
    ),
    child: zoomable && pb.logoPath != null
        ? SizedBox.square(
            dimension: size,
            child: ZoomablePhoto(
              paths: [pb.logoPath!],
              label: 'Perbesar logo ${pb.name}',
              child: PbAvatar(name: pb.name, pb: pb, size: size),
            ),
          )
        : PbAvatar(name: pb.name, pb: pb, size: size),
  );
}

/// Kartu besar untuk PB terdekat di Cari PB, juga pratinjau saat mendaftarkan
/// PB: foto, logo, dan nama, lalu member, iuran, dan hari mainnya.
class PbPhotoCard extends ConsumerWidget {
  const PbPhotoCard({super.key, required this.pb, this.photoHeight = 214});

  final Pb pb;
  final double photoHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = pbStatus(pb, ref.watch(pbRelationProvider(pb.id)));
    final hasFaces = ref.watch(
      publicMembersProvider(pb.id).select((m) => m.value?.isNotEmpty ?? false),
    );
    final muted = YbText.body(size: 13, color: YbColors.muted);
    return YbSharedSource(
      builder: (context, heroTag) => YbCard(
        padding: EdgeInsets.zero,
        onTap: () => openPb(context, pb.id, heroTag: heroTag),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              // Huruf HP besar: fotonya ikut meninggi, supaya nama PB tidak
              // menabrak status di atasnya.
              height: photoHeight + math.max(0, ybWithText(context, 70) - 70),
              child: YbShared(
                tag: heroTag,
                radius: const BorderRadius.vertical(
                  top: Radius.circular(YbRadius.lg),
                ),
                picture: PbCover(pb: pb, showLamps: false),
                shades: [pbCoverShade()],
                over: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (status != null)
                        Text(
                          status,
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (pb.logoPath != null) ...[
                            PbLogoMark(pb: pb),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: YbSharedMark(
                                        child: YbFitText(
                                          pb.name,
                                          minSize: 24,
                                          maxLines: 2,
                                          style: YbText.score(
                                            size: 40,
                                            color: Colors.white,
                                          ).copyWith(height: 0.95),
                                        ),
                                      ),
                                    ),
                                    if (pb.isPlus(DateTime.now())) ...[
                                      const SizedBox(width: 8),
                                      const PlusBadge(),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  pbVenue(
                                    pb,
                                    ref.watch(playerLocationProvider),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: YbText.body(
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Layar sempit: wajahnya pindah ke atas iurannya.
                  if (ybCompact(context)) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PbFaces(pb: pb),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      if (!ybCompact(context)) ...[
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: PbFaces(pb: pb),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _price(pb, 30),
                      ExcludeSemantics(child: Text(' /sesi', style: muted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        _when(pb),
                        style: YbText.body(size: 13, weight: FontWeight.w600),
                      ),
                      Text(
                        [
                          'Level ${pb.levelRange}',
                          if (hasFaces) '${pb.memberCount} member',
                        ].join(' · '),
                        style: muted,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu PB sebagai baris: foto kecil dengan levelnya, lalu nama, tempat,
/// member, hari main, dan iurannya. Dipakai di Cari PB, peta, dan PB tersimpan.
class PbRowCard extends ConsumerWidget {
  const PbRowCard({super.key, required this.pb, this.ring});

  final Pb pb;

  /// Warna latar di belakangnya, untuk sela antarwajah.
  final Color? ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = pbStatus(pb, ref.watch(pbRelationProvider(pb.id)));
    final radius = BorderRadius.circular(YbRadius.md);
    return YbSharedSource(
      builder: (context, heroTag) => InkWell(
        onTap: () => openPb(context, pb.id, heroTag: heroTag),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: radius,
                child: SizedBox(
                  width: 108,
                  height: 116,
                  child: YbShared(
                    tag: heroTag,
                    radius: radius,
                    picture: PbCover(pb: pb, showLamps: false),
                    shades: [pbThumbShade()],
                    over: Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 4, 7),
                        child: Text(
                          pb.levelRange,
                          semanticsLabel: 'Level ${pb.levelRange}',
                          textScaler: TextScaler.noScaling,
                          style: YbText.score(size: 26, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pb.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: YbText.display(size: 17),
                    ),
                    Text(
                      pbVenue(pb, ref.watch(playerLocationProvider)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    const SizedBox(height: 7),
                    PbFaces(pb: pb, size: 27, ring: ring ?? YbColors.bg),
                    const SizedBox(height: 5),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: _when(pb),
                              style: YbText.body(
                                size: 13,
                                weight: FontWeight.w600,
                              ),
                              children: [
                                if (status != null)
                                  TextSpan(
                                    text: ' · $status',
                                    style: YbText.body(
                                      size: 13,
                                      color: YbColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _price(pb, 24),
                      ],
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

/// "GOR Amerta, Bulak · 1,1 km". Kotanya ikut ditulis selama jaraknya belum
/// diketahui.
String pbVenue(Pb pb, PlayerLocation? from) {
  final km = from?.kmToPb(pb);
  if (pb.venue.isEmpty) return pbPlace(pb, from);
  return [
    [
      pb.venue,
      if (pb.district.isEmpty || km == null)
        placeLabel(pb.district, pb.area)
      else
        pb.district,
    ].where((part) => part.isNotEmpty).join(', '),
    if (km != null) formatKm(km),
  ].join(' · ');
}

/// "Mulyorejo, Surabaya · 1,1 km". Jaraknya ada kalau lokasi pemain sudah
/// diisi dan PB-nya punya titik di peta.
String pbPlace(Pb pb, PlayerLocation? from) => [
  placeLabel(pb.district, pb.area),
  if (from?.kmToPb(pb) case final km?) formatKm(km),
].join(' · ');

/// Kartu PB ringkas di slide perkenalan: foto kecil, nama, info, dan level di
/// kanan.
class PbListCard extends ConsumerWidget {
  const PbListCard({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = pb.firstSession;
    final stacked = ybStacked(context);
    final place = pbPlace(pb, ref.watch(playerLocationProvider));
    return YbSharedSource(
      builder: (context, heroTag) => YbCard(
        padding: const EdgeInsets.all(12),
        onTap: () => openPb(context, pb.id, heroTag: heroTag),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.md),
              child: SizedBox(
                width: 64,
                height: 64,
                child: YbShared(
                  tag: heroTag,
                  radius: BorderRadius.circular(YbRadius.md),
                  picture: PbCover(pb: pb, showLamps: false),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pb.name,
                    style: YbText.body(size: 16, weight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$place · ${pb.memberCount} member · ${pb.primaryType == MemberType.tetap ? 'Tetap' : 'Insidental'}',
                    style: YbText.body(size: 13, color: YbColors.muted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  // Penyambung tak terlihat, supaya "/sesi" tidak terpisah dari
                  // harganya saat turun baris.
                  Text(
                    '${s.dayName} ${s.start} · ${formatRupiahShort(pb.feePerSession)}/\u2060sesi',
                    style: YbText.body(size: 13, weight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (stacked)
                    Text(
                      'Level ${pb.levelRange}',
                      style: YbText.body(size: 13, weight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: 8),
              Text(
                pb.levelRange,
                style: YbText.display(size: 22),
                semanticsLabel: 'Level ${pb.levelRange}',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kartu PB untuk deretan "PB yang cocok buatmu" di Beranda.
class PbTallCard extends ConsumerWidget {
  const PbTallCard({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = ref.watch(preferencesProvider).matchLabel(pb);
    final left = pb.quota - pb.memberCount;
    final muted = YbText.body(size: 13, color: YbColors.muted);
    return SizedBox(
      width: math.min(304, MediaQuery.sizeOf(context).width - 56),
      child: YbSharedSource(
        builder: (context, heroTag) => YbCard(
          padding: EdgeInsets.zero,
          onTap: () => openPb(context, pb.id, heroTag: heroTag),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 178,
                child: YbShared(
                  tag: heroTag,
                  radius: const BorderRadius.vertical(
                    top: Radius.circular(YbRadius.lg),
                  ),
                  picture: PbCover(pb: pb, showLamps: false),
                  over: pb.logoPath == null
                      ? null
                      : Align(
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: PbLogoMark(pb: pb, size: 50),
                          ),
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            pb.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: YbText.display(size: 18),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          pb.levelRange,
                          semanticsLabel: 'Level ${pb.levelRange}',
                          style: YbText.score(size: 22),
                        ),
                      ],
                    ),
                    Text(
                      pbVenue(pb, ref.watch(playerLocationProvider)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                    if (match != null) ...[
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: YbColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              match,
                              style: YbText.body(
                                size: 14,
                                weight: FontWeight.w600,
                                color: YbColors.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 7),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        PbFaces(pb: pb, size: 32),
                        if (left > 0) Text('Sisa $left tempat', style: muted),
                      ],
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
