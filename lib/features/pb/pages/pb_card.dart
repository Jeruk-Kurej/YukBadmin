import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../state/pb_relation.dart';
import '../state/providers.dart';
import '../../../core/widgets/covers.dart';

YbTag memberTypeTag(MemberType type) => YbTag(
  type.label,
  tone: type == MemberType.tetap ? YbTagTone.primarySoft : YbTagTone.accent,
);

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
      onPressed: () {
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
      icon: Icon(
        saved ? Icons.star_rounded : Icons.star_outline_rounded,
        color: saved
            ? YbColors.accent
            : (onNight ? YbColors.onNight : YbColors.ink),
        size: onNight ? 24 : 26,
      ),
    );
  }
}

/// Label sorotan di pojok foto PB: sisa kuota member hampir habis, kuota
/// penuh, atau ramah pemula. Kosong kalau tidak ada yang perlu disorot.
String? pbHighlight(Pb pb) {
  final left = pb.quota - pb.memberCount;
  if (!pb.openForNewMembers) return 'Kuota penuh';
  if (left > 0 && left <= 8) return 'Kuota tinggal $left';
  if (pb.minLevel.index <= Level.e.index) return 'Ramah pemula';
  return null;
}

/// Label sorotan di atas foto PB (kartu PB dan hero Detail PB).
class PbHighlightTag extends StatelessWidget {
  const PbHighlightTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final lime = text == 'Ramah pemula';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: lime ? YbColors.accent : YbColors.night.withValues(alpha: 0.7),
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
  }
}

/// Label hubungan akun dengan PB di pojok foto: pengurus, member, atau
/// menunggu diterima. Warnanya mengikuti arti statusnya.
class PbRelationTag extends StatelessWidget {
  const PbRelationTag(this.relation, {super.key});

  final PbRelation relation;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (relation) {
      PbRelation.pengurus => (YbColors.primarySoft, YbColors.primary),
      PbRelation.member => (YbColors.successSoft, YbColors.success),
      PbRelation.menunggu => (YbColors.pendingSoft, YbColors.pending),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(YbRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(relation.icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            relation.label,
            style: YbText.body(size: 12, weight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Gradasi biru malam di atas foto PB supaya teks putih tetap terbaca.
class PbCoverShade extends StatelessWidget {
  const PbCoverShade({super.key});

  @override
  Widget build(BuildContext context) {
    final night = YbColors.night;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            night.withValues(alpha: 0.2),
            night.withValues(alpha: 0),
            night.withValues(alpha: 0.9),
          ],
          stops: const [0, 0.35, 1],
        ),
      ),
    );
  }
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
    final card = YbCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/pb/${pb.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: photoHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Tanpa lampu: posisinya bertabrakan dengan lencana dan level.
                PbCover(pb: pb, showLamps: false),
                const PbCoverShade(),
                if (relation != null)
                  Positioned(left: 12, top: 12, child: PbRelationTag(relation))
                else if (tag != null)
                  Positioned(left: 12, top: 12, child: PbHighlightTag(tag)),
                Positioned(
                  right: 14,
                  top: 10,
                  child: Semantics(
                    label: 'Level ${pb.levelRange}',
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Level',
                          style: YbText.body(size: 12, color: Colors.white70),
                        ),
                        Text(
                          pb.levelRange,
                          style: YbText.hero(size: 32, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pb.name,
                        style: YbText.hero(size: 22, color: Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${pb.district} · ${pb.area}',
                        style: YbText.body(size: 13, color: Colors.white70),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        '${s.dayName} ${s.start}',
                        style: YbText.body(size: 14, weight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Angka miring lebih lebar; di layar kecil atau teks
                    // besar diperkecil supaya tidak meluber.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatRupiahShort(pb.feePerSession),
                              style: YbText.score(size: 18),
                            ),
                            Text(
                              ' /sesi',
                              style: YbText.body(
                                size: 12,
                                color: YbColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${pb.memberCount} member · ${pb.primaryType.label}',
                  style: YbText.body(size: 13, color: YbColors.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Baris PB ringkas untuk PB tersimpan (P7): foto kecil, nama, info, dan
/// level di kanan.
class PbListCard extends StatelessWidget {
  const PbListCard({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final s = pb.firstSession;
    return YbCard(
      padding: const EdgeInsets.all(12),
      onTap: () => context.push('/pb/${pb.id}'),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(YbRadius.md),
            child: SizedBox(width: 64, height: 64, child: PbCover(pb: pb)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pb.name,
                  style: YbText.body(size: 16, weight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${pb.district} · ${pb.memberCount} member · ${pb.primaryType == MemberType.tetap ? 'Tetap' : 'Insidental'}',
                  style: YbText.body(size: 13, color: YbColors.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${s.dayName} ${s.start} · ${formatRupiahShort(pb.feePerSession)}/sesi',
                  style: YbText.body(size: 13, weight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            pb.levelRange,
            style: YbText.display(size: 22),
            semanticsLabel: 'Level ${pb.levelRange}',
          ),
        ],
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
