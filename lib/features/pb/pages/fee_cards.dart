import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart' show formatRupiah;
import '../data/pb_models.dart';

/// Iuran di Profil PB. Member tetap digambarkan sebagai kartu gantung, member
/// insidental sebagai tiket sekali pakai, jadi bedanya langsung terlihat.
class FeeCards extends StatelessWidget {
  const FeeCards({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final tetap = pb.memberTypes.contains(MemberType.tetap);
    final insidental = pb.memberTypes.contains(MemberType.insidental);
    final cards = [
      if (tetap && pb.monthlyFee != null)
        _LanyardCard(
          pbName: pb.name,
          amount: pb.monthlyFee!,
          unit: 'per bulan',
        ),
      if (insidental)
        _TornTicket(amount: pb.feePerSession, unit: 'per sesi')
      else
        _LanyardCard(
          pbName: pb.name,
          amount: pb.feePerSession,
          unit: 'per sesi',
        ),
    ];
    final note = Text(
      'Sewa lapangan sudah termasuk. Pembayaran di luar app.',
      style: YbText.body(size: 13, color: YbColors.muted),
    );
    if (cards.length == 1) {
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
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards.first),
              const SizedBox(width: 14),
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

/// Tinggi tali di atas kartu gantung; tiket di sebelahnya turun setinggi ini.
const _strap = 26.0;

class _FeeText extends StatelessWidget {
  const _FeeText({
    required this.type,
    required this.amount,
    required this.unit,
    required this.ink,
    required this.amountInk,
  });

  final Color ink;
  final Color amountInk;
  final MemberType type;
  final int amount;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          type == MemberType.tetap ? 'Member tetap' : 'Member insidental',
          style: YbText.body(size: 14, weight: FontWeight.w700, color: ink),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatRupiah(amount),
            style: YbText.score(size: 30, color: amountInk),
          ),
        ),
        Text(unit, style: YbText.body(size: 13, color: ink)),
      ],
    );
  }
}

class _LanyardCard extends StatelessWidget {
  const _LanyardCard({
    required this.pbName,
    required this.amount,
    required this.unit,
  });

  final String pbName;
  final int amount;
  final String unit;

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
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: _FeeText(
                    type: MemberType.tetap,
                    ink: YbColors.onNight,
                    amountInk: YbColors.accent,
                    amount: amount,
                    unit: unit,
                  ),
                ),
              ),
              Container(
                color: YbColors.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: ExcludeSemantics(
                  child: Text(
                    pbName,
                    style: YbText.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: YbColors.onAccent,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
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

class _TornTicket extends StatelessWidget {
  const _TornTicket({required this.amount, required this.unit});

  final int amount;
  final String unit;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: _strap),
      child: ClipPath(
        clipper: const _TornClipper(),
        child: CustomPaint(
          painter: const _TornPainter(),
          foregroundPainter: const _TornEdge(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 10, 26),
            child: _FeeText(
              type: MemberType.insidental,
              ink: YbColors.onAccent,
              amountInk: YbColors.onAccent,
              amount: amount,
              unit: unit,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tiket limau yang bawahnya bekas sobekan.
class _TornClipper extends CustomClipper<Path> {
  const _TornClipper();

  static const _teeth = 9;
  static const _depth = 8.0;

  @override
  Path getClip(Size size) {
    const r = Radius.circular(YbRadius.md);
    final step = size.width / _teeth;
    final path = Path()
      ..moveTo(0, r.y)
      ..arcToPoint(Offset(r.x, 0), radius: r)
      ..lineTo(size.width - r.x, 0)
      ..arcToPoint(Offset(size.width, r.y), radius: r)
      ..lineTo(size.width, size.height - _depth);
    for (var i = 0; i < _teeth; i++) {
      final x = size.width - i * step;
      path
        ..lineTo(x - step / 2, size.height)
        ..lineTo(x - step, size.height - _depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_TornClipper old) => false;
}

class _TornPainter extends CustomPainter {
  const _TornPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = YbColors.accent);
    // Pita tua di atas dan garis lipatan, seperti tiket masuk.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 8),
      Paint()..color = YbColors.night,
    );
    final dash = Paint()
      ..color = YbPalette.light.ink.withValues(alpha: 0.3)
      ..strokeWidth = 1.5;
    for (var x = 12.0; x < size.width - 12; x += 8) {
      canvas.drawLine(
        Offset(x, size.height - 17),
        Offset(x + 4, size.height - 17),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(_TornPainter old) => false;
}

/// Garis tepi tiket, mengikuti bentuk sobekannya.
class _TornEdge extends CustomPainter {
  const _TornEdge();

  // Separuh garis terpotong bentuk tiketnya, jadi yang tampak 1,5.
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    const _TornClipper().getClip(size),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = YbDepth.popEdge,
  );

  @override
  bool shouldRepaint(_TornEdge old) => false;
}
