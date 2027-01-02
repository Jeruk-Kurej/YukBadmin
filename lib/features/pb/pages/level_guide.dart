import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/half_sheet.dart';
import '../data/pb_models.dart';

/// Arti tiap level: sebutan singkat, lalu keterangannya. Dipakai di mana pun
/// level muncul, karena pengguna baru belum tentu paham arti "D–B".
const levelMeanings = {
  Level.f: ('Baru mulai', 'Masih belajar pegang raket dan servis.'),
  Level.e: ('Bisa rally pendek', 'Pukulannya belum konsisten.'),
  Level.d: ('Rally sudah lancar', 'Mulai paham posisi main ganda.'),
  Level.c: ('Main rutin', 'Smash dan drop sudah cukup terarah.'),
  Level.b: ('Kuat dan konsisten', 'Sering menang di main bareng.'),
  Level.a: ('Pernah ikut lomba', 'Misalnya turnamen antar-PB.'),
  Level.s: ('Setara atlet klub', 'Termasuk yang pernah juara turnamen.'),
};

/// Arti [level] sebagai satu keterangan pendek.
String levelDescription(Level level) {
  final (name, detail) = levelMeanings[level]!;
  return '$name. $detail';
}

/// Ketujuh level berjajar, dengan level pemain menyala limau. Di atas biru
/// malam dan hanya dibaca, bukan tombol.
class LevelScale extends StatelessWidget {
  const LevelScale(this.level, {super.key});

  final Level level;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 3,
    children: [
      for (final l in Level.values)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: l == level ? YbColors.accent : YbBrand.nightRaised,
                child: const SizedBox(height: 5),
              ),
              const SizedBox(height: 6),
              Text(
                l.label,
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: YbText.score(
                  size: 17,
                  color: l == level ? YbColors.accent : YbBrand.nightMuted,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Lembar arti level. [highlight] menandai level pemain yang membukanya.
Future<void> showLevelGuide(BuildContext context, {Level? highlight}) =>
    showYbHalfSheet<void>(
      context,
      open: 0.74,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        children: [
          const YbSheetTitle('Arti level F sampai S'),
          for (final level in Level.values) ...[
            if (level != Level.f) Divider(height: 1, color: YbColors.line),
            _LevelRow(level, mine: level == highlight),
          ],
          const SizedBox(height: 14),
          Text(
            'Masih ragu? Pilih PB yang mulai dari F atau E.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      ),
    );

class _LevelRow extends StatelessWidget {
  const _LevelRow(this.level, {required this.mine});

  final Level level;

  /// Level pemain yang membuka panduan ini.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final (name, detail) = levelMeanings[level]!;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                level.label,
                textScaler: TextScaler.noScaling,
                style: YbText.score(size: 40, color: YbBrand.step),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        name,
                        style: YbText.body(size: 15, weight: FontWeight.w600),
                      ),
                      if (mine)
                        Text(
                          'Levelmu',
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w600,
                            color: YbColors.primary,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    detail,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _Steps(level),
          ],
        ),
      ),
    );
  }
}

/// Tujuh batang yang makin tinggi, menyala sampai [level].
class _Steps extends StatelessWidget {
  const _Steps(this.level);

  final Level level;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (final l in Level.values)
        Container(
          width: 4,
          height: 5 + 3.0 * l.index,
          margin: EdgeInsets.only(left: l.index == 0 ? 0 : 2),
          decoration: BoxDecoration(
            color: l.index <= level.index ? YbBrand.step : YbColors.edge,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
    ],
  );
}
