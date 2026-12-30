import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart' show YbPop;
import '../../../core/widgets/shared.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../../club/state/club_providers.dart' show membershipProvider;
import '../../location/data/place_name.dart';
import '../../location/data/player_location.dart';
import '../../location/state/location_providers.dart';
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
        if (!await requireLogin(context, 'menyimpan PB')) return;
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

/// Label sorotan di atas foto PB (kartu PB dan hero Detail PB). Semua
/// bergaya stiker, tetapi bentuknya beda menurut artinya:
/// - "Ramah pemula": stiker limau, miring ke kiri.
/// - "Sisa N slot": stiker putih miring ke kanan, angkanya besar.
/// - "Slot penuh": cap merah bertepi, huruf kapital, seperti stempel.
class PbHighlightTag extends StatelessWidget {
  const PbHighlightTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final left = RegExp(r'^Sisa (\d+) slot$').firstMatch(text)?.group(1);
    if (text == 'Slot penuh') return const _FullStamp();
    if (left != null) {
      return Semantics(
        label: text,
        excludeSemantics: true,
        child: Transform.rotate(
          angle: 0.04,
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 3, 10, 4),
            // Selalu putih, juga di mode gelap, supaya menonjol di foto.
            decoration: YbDepth.pop(
              YbPalette.light.surface,
              radius: YbRadius.sm,
              offset: const Offset(2, 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  'Sisa ',
                  style: YbText.body(
                    size: 12,
                    weight: FontWeight.w600,
                    color: YbPalette.light.ink,
                  ),
                ),
                Text(
                  left,
                  style: YbText.score(size: 17, color: YbPalette.light.ink),
                ),
                Text(
                  ' slot',
                  style: YbText.body(
                    size: 12,
                    weight: FontWeight.w600,
                    color: YbPalette.light.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final lime = text == 'Ramah pemula';
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: lime
          ? YbDepth.pop(
              YbColors.accent,
              radius: YbRadius.sm,
              offset: const Offset(2, 2),
            )
          : BoxDecoration(
              color: YbColors.night.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(YbRadius.sm),
            ),
      child: Text(
        text,
        style: YbText.body(
          size: 12,
          weight: FontWeight.w600,
          color: lime ? YbColors.onAccent : YbColors.onNight,
        ),
      ),
    );
    return lime ? Transform.rotate(angle: -0.05, child: label) : label;
  }
}

/// Cap "Slot penuh": tepi ganda merah dan huruf kapital, miring seperti
/// stempel yang dicapkan di foto.
class _FullStamp extends StatelessWidget {
  const _FullStamp();

  @override
  Widget build(BuildContext context) {
    final red = YbPalette.light.error;
    return Semantics(
      label: 'Slot penuh',
      excludeSemantics: true,
      child: Transform.rotate(
        angle: -0.07,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: YbPalette.light.surface,
            borderRadius: BorderRadius.circular(YbRadius.sm),
            border: Border.all(color: red, width: 1.5),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(YbRadius.sm - 2),
              border: Border.all(color: red.withValues(alpha: 0.5)),
            ),
            child: Text(
              'SLOT PENUH',
              style: YbText.body(
                size: 11,
                weight: FontWeight.w800,
                color: red,
              ).copyWith(letterSpacing: 1.2),
            ),
          ),
        ),
      ),
    );
  }
}

/// Label hubungan akun dengan PB di pojok foto: pengurus, member, atau
/// menunggu diterima. Lencana kapsul bergaya stiker yang tegak (tidak
/// miring), dengan ikon di dalam lingkaran; warnanya mengikuti arti status.
class PbRelationTag extends StatelessWidget {
  const PbRelationTag(this.relation, {super.key, this.memberType});

  final PbRelation relation;

  /// Jenis keanggotaan akun ini. Null kalau belum diketahui.
  final MemberType? memberType;

  @override
  Widget build(BuildContext context) {
    if (relation == PbRelation.member) return _MemberSticker(memberType);
    final (bg, fg) = switch (relation) {
      PbRelation.pengurus => (YbColors.primarySoft, YbColors.primary),
      PbRelation.member => (YbColors.successSoft, YbColors.success),
      PbRelation.menunggu => (YbColors.pendingSoft, YbColors.pending),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
      decoration: YbDepth.pop(bg, radius: YbRadius.pill, offset: Offset.zero),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            child: Icon(relation.icon, size: 14, color: bg),
          ),
          const SizedBox(width: 6),
          Text(
            relation.label,
            style: YbText.body(size: 12, weight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Warna penanda member: hijau untuk tetap, kuning untuk insidental.
Color memberEdge(MemberType? type) =>
    type == MemberType.insidental ? YbBrand.amber : YbColors.success;

/// Stiker member, susunannya sama dengan "Sisa N slot": kata kecil lalu kata
/// yang ditonjolkan. Jenisnya ditulis, jadi tidak hanya dibedakan warna.
class _MemberSticker extends StatelessWidget {
  const _MemberSticker(this.type);

  final MemberType? type;

  @override
  Widget build(BuildContext context) {
    // Warna mode terang, juga di mode gelap, supaya menonjol di foto.
    final light = YbPalette.light;
    final incidental = type == MemberType.insidental;
    final fill = incidental ? light.warningSoft : light.successSoft;
    final ink = incidental ? light.warning : light.success;
    final edge = incidental ? YbBrand.amber : light.success;
    final (small, big) = switch (type) {
      MemberType.tetap => ('Member ', 'tetap'),
      MemberType.insidental => ('Member ', 'insidental'),
      null => ('Kamu ', 'member'),
    };
    return Semantics(
      label: type == null ? 'Kamu member' : 'Kamu member $big',
      excludeSemantics: true,
      child: Transform.rotate(
        angle: 0.04,
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 3, 10, 4),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(YbRadius.sm),
            border: Border.all(color: edge, width: 1.5),
            boxShadow: [BoxShadow(color: edge, offset: const Offset(2, 2))],
          ),
          child: Text.rich(
            TextSpan(
              text: small,
              style: YbText.body(size: 12, weight: FontWeight.w600, color: ink),
              children: [
                TextSpan(
                  text: big,
                  style: YbText.body(
                    size: 15,
                    weight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradasi biru malam di atas foto PB supaya teks putih tetap terbaca.
BoxDecoration pbCoverShade() => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      YbColors.night.withValues(alpha: 0.2),
      YbColors.night.withValues(alpha: 0),
      YbColors.night.withValues(alpha: 0.9),
    ],
    stops: const [0, 0.35, 1],
  ),
);

/// Level PB di pojok foto. Alas biru malamnya menjaga tulisan putih tetap
/// terbaca walau fotonya terang.
class PbLevelBadge extends StatelessWidget {
  const PbLevelBadge({super.key, required this.range, this.size = 32});

  final String range;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Level $range',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      decoration: BoxDecoration(
        color: YbColors.night.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('Level', style: YbText.body(size: 12, color: YbColors.onNight)),
          Text(
            range,
            style: YbText.hero(size: size, color: YbColors.onNight),
          ),
        ],
      ),
    ),
  );
}

/// Kartu PB berfoto (Final Design v4): nama di atas foto, level di pojok
/// kanan atas, lalu jadwal, iuran, dan jumlah member di bawah foto.
class PbPhotoCard extends ConsumerWidget {
  const PbPhotoCard({
    super.key,
    required this.pb,
    this.width,
    this.photoHeight = 190,
  });

  final Pb pb;

  /// Lebar tetap untuk deretan mendatar. Kosong = selebar induknya.
  final double? width;
  final double photoHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = pb.firstSession;
    final tag = pbHighlight(pb);
    // Hubungan akun dengan PB ini lebih penting daripada sorotan kuota.
    final relation = ref.watch(pbRelationProvider(pb.id));
    final memberType = ref.watch(
      membershipProvider.select(
        (list) => list.where((m) => m.pbId == pb.id).firstOrNull?.type,
      ),
    );
    final stacked = ybStacked(context);
    final time = Text(
      '${s.dayName} ${s.start}',
      style: YbText.body(size: 14, weight: FontWeight.w600),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final price = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatRupiahShort(pb.feePerSession),
          style: YbText.score(size: 18),
          softWrap: false,
        ),
        Text(' /sesi', style: YbText.body(size: 12, color: YbColors.muted)),
      ],
    );
    // Kartu foto bergaya stiker: tepi dan bayangan padat, garis tegas di
    // antara foto dan info seperti stiker foto yang ditempel.
    Widget build(BuildContext context, String heroTag) => YbCard(
      look: YbCardLook.edged,
      edgeColor: relation == PbRelation.member ? memberEdge(memberType) : null,
      padding: EdgeInsets.zero,
      onTap: () => openPb(context, pb.id, heroTag: heroTag),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            // Huruf HP besar: fotonya ikut meninggi, supaya nama PB tidak
            // menabrak stiker dan level di atasnya.
            height: photoHeight + math.max(0, ybWithText(context, 70) - 70),
            foregroundDecoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: YbDepth.popEdge, width: 1.5),
              ),
            ),
            child: YbShared(
              tag: heroTag,
              radius: const BorderRadius.vertical(
                top: Radius.circular(YbRadius.lg),
              ),
              // Tanpa lampu: posisinya bertabrakan dengan lencana dan level.
              picture: PbCover(pb: pb, showLamps: false),
              shades: [pbCoverShade()],
              over: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    left: 12,
                    right: 8,
                    top: 8,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Layar kecil: stikernya mengecil, tidak tertimpa level.
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, right: 8),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.topLeft,
                              child: relation != null
                                  ? PbRelationTag(
                                      relation,
                                      memberType: memberType,
                                    )
                                  : tag != null
                                  ? PbHighlightTag(tag)
                                  : const SizedBox(),
                            ),
                          ),
                        ),
                        PbLevelBadge(range: pb.levelRange),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: YbSharedMark(
                                child: YbFitText(
                                  pb.name,
                                  minSize: 17,
                                  maxLines: 2,
                                  style: YbText.hero(
                                    size: 22,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            if (pb.isPlus(DateTime.now())) ...[
                              const SizedBox(width: 8),
                              const PlusBadge(),
                            ],
                          ],
                        ),
                        YbFitText(
                          pbPlace(pb, ref.watch(playerLocationProvider)),
                          style: YbText.body(size: 13, color: YbColors.onNight),
                          minSize: 13,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked) ...[
                  time,
                  FittedBox(fit: BoxFit.scaleDown, child: price),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: time),
                      const SizedBox(width: 8),
                      // Di layar kecil diperkecil supaya tidak meluber, tetap
                      // rapat ke tepi kanan.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: price,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 4),
                Text(
                  // "Terima", supaya tidak terbaca sebagai status akun ini
                  // yang tertulis di label foto.
                  '${pb.memberCount} member · Terima ${pb.memberTypes.length > 1
                      ? 'tetap dan insidental'
                      : pb.primaryType == MemberType.tetap
                      ? 'member tetap'
                      : 'insidental'}',
                  style: YbText.body(size: 13, color: YbColors.muted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return SizedBox(
      width: width,
      child: YbSharedSource(builder: build),
    );
  }
}

/// "Mulyorejo, Surabaya · 1,1 km". Jaraknya ada kalau lokasi pemain sudah
/// diisi dan PB-nya punya titik di peta.
String pbPlace(Pb pb, PlayerLocation? from) => [
  placeLabel(pb.district, pb.area),
  if (from?.kmToPb(pb) case final km?) formatKm(km),
].join(' · ');

/// Baris PB ringkas untuk PB tersimpan (P7): foto kecil, nama, info, dan
/// level di kanan.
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

/// Kartu PB untuk deretan "PB dekat kamu" di beranda.
class PbTallCard extends StatelessWidget {
  const PbTallCard({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) =>
      PbPhotoCard(pb: pb, width: 280, photoHeight: 180);
}
