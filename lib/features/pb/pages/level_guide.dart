import 'package:flutter/material.dart';

import '../../../app/platform.dart';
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
  Level.a: (
    'Pernah ikut lomba',
    'Misalnya turnamen antar-PB atau antar-kampus.',
  ),
  Level.s: ('Setara atlet klub', 'Termasuk yang pernah juara turnamen.'),
};

/// Arti [level] sebagai satu keterangan pendek.
String levelDescription(Level level) {
  final (name, detail) = levelMeanings[level]!;
  return '$name. $detail';
}

/// Urutan level F sampai S sebagai huruf yang makin besar, di atas latar biru
/// malam. Level [from] sampai [to] berwarna limau dan bergaris bawah. Hurufnya
/// sengaja tanpa kotak, supaya terbaca sebagai urutan dan bukan tombol.
class LevelScale extends StatelessWidget {
  const LevelScale({super.key, required this.from, Level? to, this.size = 32})
    : to = to ?? from;

  final Level from;
  final Level to;

  /// Ukuran huruf S; huruf F sekitar setengahnya.
  final double size;

  @override
  Widget build(BuildContext context) {
    const levels = Level.values;
    final before = from.index;
    final after = levels.length - 1 - to.index;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (final level in levels)
                Expanded(
                  child: Text(
                    level.label,
                    textAlign: TextAlign.center,
                    style: YbText.hero(
                      size: size * (0.56 + 0.44 * level.index / 6),
                      color:
                          level.index >= from.index && level.index <= to.index
                          ? YbColors.accent
                          : YbColors.onNight.withValues(alpha: 0.6),
                    ).copyWith(height: 1.05),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              if (before > 0) Spacer(flex: before),
              Expanded(
                flex: levels.length - before - after,
                child: Container(
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: YbColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (after > 0) Spacer(flex: after),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tombol kecil "Apa arti level?" yang membuka penjelasan.
class LevelHelpButton extends StatelessWidget {
  const LevelHelpButton({super.key, this.label = 'Apa arti level?'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 44),
        foregroundColor: YbColors.primaryDark,
      ),
      onPressed: () => showLevelGuide(context),
      icon: const Icon(Icons.help_outline_rounded, size: 18),
      label: Text(
        label,
        style: YbText.body(
          size: 13,
          color: YbColors.primaryDark,
          weight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Judul "Level" dengan ikon tanda tanya tepat di sampingnya. Tekan ikon
/// untuk membuka penjelasan level dalam lembar setengah layar.
class LevelHeading extends StatelessWidget {
  const LevelHeading({super.key, this.color, this.iconColor});

  final Color? color;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Level',
            style: YbText.body(size: 13, color: color ?? YbColors.muted),
          ),
        ),
        IconButton(
          tooltip: 'Apa arti level?',
          onPressed: () => showLevelGuide(context),
          constraints: BoxConstraints(minWidth: ybMinTap, minHeight: ybMinTap),
          icon: Icon(
            Icons.help_outline_rounded,
            size: 18,
            color: iconColor ?? YbColors.primary,
          ),
        ),
      ],
    );
  }
}

/// Lembar arti level. [highlight] menandai level pemain yang membukanya.
Future<void> showLevelGuide(
  BuildContext context, {
  Level? highlight,
}) => showYbHalfSheet<void>(
  context,
  builder: (context, controller) => ListView(
    controller: controller,
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    children: [
      Semantics(
        header: true,
        child: Text('Arti level F sampai S', style: YbText.display(size: 21)),
      ),
      const SizedBox(height: 12),
      const _RangeExample(),
      const SizedBox(height: 8),
      for (final level in Level.values) ...[
        // Tanpa garis di sekitar baris yang diberi warna.
        if (level != Level.f)
          Divider(
            height: 1,
            color:
                level == highlight || Level.values[level.index - 1] == highlight
                ? Colors.transparent
                : YbColors.line,
          ),
        _LevelRow(level, mine: level == highlight),
      ],
      const SizedBox(height: 12),
      Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: YbColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Masih ragu? Pilih PB yang rentangnya mulai dari F atau E. '
              'Rentang level diisi sendiri oleh pengurus PB.',
              style: YbText.label(),
            ),
          ),
        ],
      ),
    ],
  ),
);

/// Cara membaca rentang level sebuah PB, dengan contoh "D–B".
class _RangeExample extends StatelessWidget {
  const _RangeExample();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    decoration: BoxDecoration(
      color: YbColors.night,
      borderRadius: BorderRadius.circular(YbRadius.lg),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ExcludeSemantics(
          child: LevelScale(from: Level.d, to: Level.b, size: 42),
        ),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(
            text: 'Kalau PB menulis ',
            children: [
              TextSpan(
                text: 'D–B',
                style: YbText.body(
                  weight: FontWeight.w700,
                  color: YbColors.accent,
                ),
              ),
              const TextSpan(
                text: ', yang biasa main di sana level D sampai B.',
              ),
            ],
          ),
          style: YbText.body(color: YbColors.onNight),
        ),
      ],
    ),
  );
}

class _LevelRow extends StatelessWidget {
  const _LevelRow(this.level, {required this.mine});

  final Level level;

  /// Level pemain yang membuka panduan ini.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final (name, detail) = levelMeanings[level]!;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: mine
            ? BoxDecoration(
                color: YbColors.primarySoft,
                borderRadius: BorderRadius.circular(YbRadius.md),
              )
            : null,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  level.label,
                  textAlign: TextAlign.center,
                  style: YbText.hero(
                    size: 24.0 + 2 * level.index,
                    color: YbColors.primary,
                  ).copyWith(height: 1),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: YbText.body(size: 16, weight: FontWeight.w700),
                  ),
                  Text(detail, style: YbText.body(color: YbColors.muted)),
                ],
              ),
            ),
            if (mine) ...[
              const SizedBox(width: 10),
              Text(
                'Levelmu',
                style: YbText.body(
                  size: 13,
                  weight: FontWeight.w700,
                  color: YbColors.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
