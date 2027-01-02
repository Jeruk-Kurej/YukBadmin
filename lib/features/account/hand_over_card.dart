import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/batch_paint.dart' show dashedPath;
import '../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/yb_brand.dart' show YbNightTextButton, paintShuttle;
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart' show formatLongDate;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/pages/pb_avatar.dart';
import 'data/account_deletion.dart';

/// Papan strategi serah terima: PB yang berpindah pemilik. Kamu di kiri net,
/// pemilik barunya di kanan, dan koknya sedang menuju ke sana. Tanpa penerus,
/// koknya jatuh di sisi yang kosong.
class HandOverCard extends StatelessWidget {
  const HandOverCard({
    super.key,
    required this.plan,
    required this.pb,
    required this.initials,
    required this.photoPath,
    required this.heir,
    required this.onChange,
  });

  final OwnedPbPlan plan;

  /// Untuk fotonya. Null selama datanya belum dimuat.
  final Pb? pb;

  /// Inisial dan foto pemilik sekarang.
  final String initials;
  final String? photoPath;

  /// Null kalau tidak ada yang bisa meneruskan: PB-nya ikut terhapus.
  final PbSuccessor? heir;

  /// Null kalau tidak ada pilihan lain.
  final VoidCallback? onChange;

  static Color get _soft => YbColors.onNight.withValues(alpha: 0.78);

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.board,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _head(),
        const SizedBox(height: 14),
        _court(),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _side('Pemilik lama', 'Kamu')),
            const SizedBox(width: 12),
            Expanded(child: _side('Pemilik baru', heir?.name ?? 'Tidak ada')),
          ],
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: YbColors.onNight.withValues(alpha: 0.14)),
        _fate(context),
      ],
    ),
  );

  Widget _head() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          ExcludeSemantics(
            child: PbAvatar(
              name: plan.name,
              pb: pb,
              size: 40,
              back: YbBrand.nightRaised,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: YbFitText(
              plan.name,
              style: YbText.display(size: 19, color: YbColors.onNight),
              minSize: 16,
              maxLines: 3,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      // Selebar kartu, supaya tetap sebaris di HP kecil.
      YbOneLine(
        [
          plan.members == 0 ? 'Belum ada member' : '${plan.members} member',
          if (plan.plusUntil case final until?)
            'PB Plus sampai ${formatLongDate(until)}',
        ].join(' · '),
        style: YbText.body(size: 13, color: _soft),
      ),
    ],
  );

  Widget _court() {
    final heir = this.heir;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: _BoardPainter.height,
          child: CustomPaint(
            painter: _BoardPainter(received: heir != null),
            child: Row(
              children: [
                Expanded(
                  child: _player(
                    YbAvatar(initials, size: 46, photoPath: photoPath),
                    Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                Expanded(
                  child: heir == null
                      ? const SizedBox.shrink()
                      : _player(
                          YbAvatar(
                            heir.initials,
                            size: 46,
                            photoPath: heir.photoPath,
                            accent: true,
                          ),
                          YbColors.accent,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _player(Widget avatar, Color ring) => Center(
    child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: YbBrand.nightRaised,
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 2),
      ),
      child: avatar,
    ),
  );

  Widget _side(String label, String name) => Column(
    children: [
      Text(
        label,
        style: YbText.body(size: 13, color: _soft),
        textAlign: TextAlign.center,
      ),
      YbFitText(
        name,
        style: YbText.display(size: 17, color: YbColors.onNight),
        minSize: 14,
        maxLines: 2,
        textAlign: TextAlign.center,
      ),
    ],
  );

  /// Yang terjadi pada PB-nya, dan tombol ganti kalau ada calon lain.
  Widget _fate(BuildContext context) {
    final closes = heir == null;
    final words = Row(
      children: [
        Icon(
          closes ? YbDeleteButton.icon : Icons.check_circle_rounded,
          size: 22,
          color: closes ? YbPalette.dark.error : YbColors.accent,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: closes
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ikut terhapus beserta kasnya',
                      style: YbText.body(
                        size: 14,
                        weight: FontWeight.w700,
                        color: YbPalette.dark.error,
                      ),
                    ),
                    Text(
                      plan.members == 0
                          ? 'PB ini belum punya member.'
                          : 'Belum ada member yang punya akun.',
                      style: YbText.body(size: 13, color: _soft),
                    ),
                  ],
                )
              : Text(
                  'Member, jadwal, dan kasnya tetap jalan.',
                  style: YbText.body(size: 14, color: _soft),
                ),
        ),
      ],
    );
    final change = heir == null || onChange == null
        ? null
        : YbNightTextButton(label: 'Ganti', onPressed: onChange);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: change == null
            ? words
            : ybCompact(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [words, const SizedBox(height: 8), change],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: 12),
                  change,
                ],
              ),
      ),
    );
  }
}

/// Lapangan dilihat dari atas dengan jalur koknya, seperti coretan pelatih.
class _BoardPainter extends CustomPainter {
  const _BoardPainter({required this.received});

  /// Ada yang menerima koknya di sisi kanan.
  final bool received;

  static const height = 104.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = size.center(Offset.zero);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(YbRadius.md),
      ),
      Paint()..color = YbBrand.nightRaised,
    );

    // Garis tepi, garis tunggal, garis servis, dan garis tengah.
    final court = Rect.fromLTRB(10, 10, w - 10, h - 10);
    final serve = court.width * 0.15;
    canvas.drawPath(
      Path()
        ..addRect(court)
        ..addRect(court.deflate(8))
        ..moveTo(center.dx - serve, court.top)
        ..lineTo(center.dx - serve, court.bottom)
        ..moveTo(center.dx + serve, court.top)
        ..lineTo(center.dx + serve, court.bottom)
        ..moveTo(court.left, center.dy)
        ..lineTo(center.dx - serve, center.dy)
        ..moveTo(center.dx + serve, center.dy)
        ..lineTo(court.right, center.dy),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    // Net.
    canvas.drawLine(
      Offset(center.dx, 3),
      Offset(center.dx, h - 3),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    final right = Offset(w * 0.75, center.dy);
    final way = Path()..moveTo(w * 0.25 + 22, center.dy - 24);
    if (received) {
      way.quadraticBezierTo(center.dx, -6, right.dx - 26, right.dy - 22);
    } else {
      way.quadraticBezierTo(center.dx + 6, -6, right.dx - 8, right.dy - 8);
      // Tempat pemilik barunya, tetapi tidak ada orangnya.
      canvas.drawPath(
        dashedPath(
          Path()..addOval(Rect.fromCircle(center: right, radius: 27)),
          dash: 5,
          step: 9.4,
        ),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    final line = way.computeMetrics().single;
    void dots(double from, double to, double alpha) => canvas.drawPath(
      dashedPath(line.extractPath(from, to), dash: 0.1, step: 7),
      Paint()
        ..color = (received ? YbColors.accent : Colors.white).withValues(
          alpha: alpha,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    if (received) {
      final now = line.length * 0.75;
      final at = line.getTangentForOffset(now)!;
      dots(0, now - 14, 0.9);
      dots(now + 16, line.length, 0.45);
      _shuttle(canvas, at.position, 36, at.vector.direction);
    } else {
      dots(0, line.length - 14, 0.5);
      _shuttle(canvas, right, 38, 0.62);
    }
  }

  /// Kok berpusat di [at] yang gabusnya menghadap ke [heading].
  static void _shuttle(Canvas canvas, Offset at, double width, double heading) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    // Di gambar aslinya gabusnya menghadap ke kiri bawah.
    canvas.rotate(heading - 148 * math.pi / 180);
    canvas.translate(-width * 0.54, -width * 0.42);
    paintShuttle(canvas, width);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoardPainter old) => old.received != received;
}
