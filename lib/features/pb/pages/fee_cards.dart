import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybFitLines, ybStacked;
import '../../../core/widgets/yb_widgets.dart' show formatRupiah, joinWords;
import '../data/pb_models.dart';

/// Isi iuran per sesi dalam kalimat pendek, satu per hal. Kosong kalau belum
/// diisi pengurus.
extension FeeNotes on Pb {
  List<String> get feeNotes {
    final covered = [
      for (final item in FeeItem.values)
        if (feeCovers.contains(item)) item.label.toLowerCase(),
      if (coachFee == 0) 'pelatih',
    ];
    return [
      if (covered.isNotEmpty) 'Sudah termasuk ${joinWords(covered)}.',
      if (coachFee case final fee? when fee > 0)
        'Ada pelatih, tambah ${formatRupiah(fee)} per orang.',
    ];
  }
}

/// Iuran di Profil PB. Member tetap digambarkan sebagai kartu gantung, member
/// insidental sebagai tiket sekali main, jadi bedanya langsung terlihat.
class FeeCards extends StatelessWidget {
  const FeeCards({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final tetap = pb.memberTypes.contains(MemberType.tetap);
    final insidental = pb.memberTypes.contains(MemberType.insidental);
    final monthly = tetap ? pb.monthlyFee : null;
    final note = Text(
      [...pb.feeNotes, 'Bayarnya di luar app.'].join('\n'),
      style: YbText.body(size: 13, color: YbColors.muted),
    );
    // Sampai tepi halaman; dua kartu berbagi lebarnya, kecuali huruf HP
    // terlalu besar untuk itu.
    final full = MediaQuery.sizeOf(context).width - 32;
    final stacked = ybStacked(context);
    final cards = [
      // Hanya member tetap: dua cara bayarnya jadi satu kartu, bukan dua
      // kartu kembar.
      if (!insidental)
        _LanyardCard(
          pbName: pb.name,
          width: full,
          prices: [
            if (monthly != null) (monthly, 'per bulan'),
            (pb.feePerSession, 'per sesi'),
          ],
        )
      else ...[
        if (monthly != null)
          _LanyardCard(
            pbName: pb.name,
            width: stacked ? full : (full - _gap) / 2,
            prices: [(monthly, 'per bulan')],
          ),
        _FeeTicket(
          title: tetap && monthly == null
              ? 'Semua member'
              : 'Member insidental',
          amount: pb.feePerSession,
        ),
      ],
    ];
    // Satu kartu kecil: catatannya di samping, jadi tidak ada ruang kosong.
    if (cards.length == 1 && monthly == null && !stacked) {
      return IntrinsicHeight(
        child: Row(
          children: [
            Expanded(child: cards.single),
            const SizedBox(width: 16),
            Expanded(child: note),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cards.length == 1 || stacked)
          ...cards
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards.first),
                const SizedBox(width: _gap),
                Expanded(child: cards.last),
              ],
            ),
          ),
        const SizedBox(height: 14),
        note,
      ],
    );
  }
}

/// Jarak antara dua kartu bersebelahan.
const _gap = 14.0;

/// Tinggi tali di atas kartu gantung; tiket di sebelahnya turun setinggi ini.
const _strap = 26.0;

/// Tinggi pita nama di kartu gantung, sama dengan potongan di bawah tiket.
/// Cukup untuk dua baris, lihat [_FootText].
double _footHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(12) * 2.4 + 12;

/// Tulisan di pita itu. Nama PB yang panjang turun ke baris kedua lalu
/// mengecil, tanpa mengubah tinggi pitanya.
class _FootText extends StatelessWidget {
  const _FootText(this.text, {this.width});

  final String text;

  /// Lebar kartunya, kalau [text] bisa panjang.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final style = YbText.body(
      size: 12,
      weight: FontWeight.w700,
      color: YbColors.onAccent,
      height: 1.2,
    );
    final from = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    return SizedBox(
      height: _footHeight(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: style.copyWith(
              fontSize: switch (width) {
                null => from,
                final width => ybFitLines(
                  context,
                  text,
                  style,
                  width - 28,
                  maxLines: 2,
                  from: from,
                  min: 10,
                ),
              },
            ),
            textScaler: TextScaler.noScaling,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: YbText.body(size: 14, weight: FontWeight.w700, color: color),
  );
}

class _Price extends StatelessWidget {
  const _Price({
    required this.amount,
    required this.unit,
    required this.ink,
    required this.unitInk,
  });

  final int amount;
  final String unit;
  final Color ink;
  final Color unitInk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          formatRupiah(amount),
          style: YbText.score(size: 30, color: ink),
          softWrap: false,
        ),
      ),
      Text(unit, style: YbText.body(size: 13, color: unitInk)),
    ],
  );
}

class _LanyardCard extends StatelessWidget {
  const _LanyardCard({
    required this.pbName,
    required this.width,
    required this.prices,
  });

  final String pbName;

  /// Lebar kartunya, untuk mengatur ukuran nama di pita. LayoutBuilder tidak
  /// bisa dipakai: kartunya ada di dalam IntrinsicHeight.
  final double width;

  /// Satu atau dua harga: (rupiah, satuan).
  final List<(int, String)> prices;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: CustomPaint(
      painter: const _StrapPainter(),
      child: Padding(
        padding: const EdgeInsets.only(top: _strap),
        child: Container(
          decoration: BoxDecoration(
            color: YbColors.night,
            borderRadius: BorderRadius.circular(YbRadius.md),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(YbRadius.md),
            border: Border.all(color: YbDepth.popEdge, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              // Lubang tempat tali dikaitkan.
              Center(
                child: Container(
                  width: 38,
                  height: 9,
                  decoration: BoxDecoration(
                    color: YbColors.bg,
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Title('Member tetap', YbColors.onNight),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final (i, (amount, unit)) in prices.indexed)
                          Expanded(
                            child: Container(
                              padding: EdgeInsets.only(left: i > 0 ? 14 : 0),
                              decoration: i > 0
                                  ? BoxDecoration(
                                      border: Border(
                                        left: BorderSide(
                                          color: YbColors.onNight.withValues(
                                            alpha: 0.24,
                                          ),
                                        ),
                                      ),
                                    )
                                  : null,
                              child: _Price(
                                amount: amount,
                                unit: unit,
                                ink: YbColors.accent,
                                unitInk: YbColors.onNight,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ColoredBox(
                color: YbColors.accent,
                child: ExcludeSemantics(child: _FootText(pbName, width: width)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Dua sisi tali yang bertemu di lubang kartu.
class _StrapPainter extends CustomPainter {
  const _StrapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final paint = Paint()
      ..color = YbBrand.limeDot
      ..strokeWidth = 9;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, _strap + 1));
    canvas.drawLine(Offset(cx - 26, -8), Offset(cx - 4, _strap + 14), paint);
    canvas.drawLine(Offset(cx + 26, -8), Offset(cx + 4, _strap + 14), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StrapPainter old) => false;
}

/// Tiket limau sekali main: potongannya di bawah, dibatasi garis
/// putus-putus dan dua lekukan, seperti [YbTicket] yang diputar tegak.
class _FeeTicket extends StatelessWidget {
  const _FeeTicket({required this.title, required this.amount});

  final String title;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final foot = _footHeight(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: _strap),
        child: ClipPath(
          clipper: _TicketClipper(foot),
          child: CustomPaint(
            foregroundPainter: _TicketEdge(foot),
            child: ColoredBox(
              color: YbColors.accent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Title(title, YbColors.onAccent),
                        const SizedBox(height: 4),
                        _Price(
                          amount: amount,
                          unit: 'per sesi',
                          ink: YbColors.onAccent,
                          unitInk: YbColors.onAccent,
                        ),
                      ],
                    ),
                  ),
                  const _FootText('Sekali main'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper(this.foot);

  /// Tinggi potongan di bawah garis putus-putus.
  final double foot;

  @override
  Path getClip(Size size) {
    final y = size.height - foot;
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(YbRadius.md),
        ),
      ),
      Path()
        ..addOval(Rect.fromCircle(center: Offset(0, y), radius: 8))
        ..addOval(Rect.fromCircle(center: Offset(size.width, y), radius: 8)),
    );
  }

  @override
  bool shouldReclip(_TicketClipper old) => old.foot != foot;
}

/// Garis putus-putus dan garis tepi tiket.
class _TicketEdge extends CustomPainter {
  const _TicketEdge(this.foot);

  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - foot;
    final dash = Paint()
      ..color = YbColors.onAccent.withValues(alpha: 0.45)
      ..strokeWidth = 1.5;
    for (var x = 14.0; x < size.width - 14; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
    }
    // Separuh garis terpotong bentuk tiketnya, jadi yang tampak 1,5.
    canvas.drawPath(
      _TicketClipper(foot).getClip(size),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = YbDepth.popEdge,
    );
  }

  @override
  bool shouldRepaint(_TicketEdge old) => old.foot != foot;
}
