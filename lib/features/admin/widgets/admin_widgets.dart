import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/yb_brand.dart' show YbNewDot;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show formatLongDate, initialsOf;

/// "Baru saja", "4 jam lalu", "Kemarin", "3 hari lalu", lalu tanggalnya.
String agoText(DateTime at, DateTime now) {
  final gap = now.difference(at);
  if (gap.inMinutes < 60) return 'Baru saja';
  final days = calendarDays(at, now);
  if (days == 0 || gap.inHours < 12) return '${gap.inHours} jam lalu';
  if (days == 1) return 'Kemarin';
  return days < 7 ? '$days hari lalu' : formatLongDate(at);
}

/// Selisih tanggal, tanpa melihat jamnya.
int calendarDays(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "hari ini", "besok", atau "5 hari lagi".
String inDaysText(DateTime at, DateTime now) => switch (calendarDays(now, at)) {
  <= 0 => 'hari ini',
  1 => 'besok',
  final n => '$n hari lagi',
};

/// Kotak inisial atau logo di awal baris.
class AdminMark extends StatelessWidget {
  const AdminMark({
    super.key,
    required this.name,
    this.photoPath,
    this.size = 42,
  });

  final String name;
  final String? photoPath;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: SizedBox.square(
        dimension: size,
        child: YbPhoto(
          path: photoPath,
          thumb: true,
          fallback: ColoredBox(
            color: YbBrand.mark,
            child: Center(
              child: Text(
                initialsOf(name),
                textScaler: TextScaler.noScaling,
                style: YbText.score(size: size * 0.42, color: YbBrand.markInk),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lencana di pojok kiri atas [AdminMark]: kenapa baris ini perlu dilihat.
enum AdminFlag {
  reported(Icons.outlined_flag_rounded),
  appeal(Icons.undo_rounded),
  ending(Icons.schedule_rounded),
  closing(Icons.delete_outline_rounded);

  const AdminFlag(this.icon);
  final IconData icon;

  bool get serious => this == reported || this == closing;
}

/// Satu baris di daftar admin.
class AdminRow extends StatelessWidget {
  const AdminRow({
    super.key,
    required this.name,
    required this.subtitle,
    this.photoPath,
    this.status,
    this.tone = YbTagTone.neutral,
    this.pill = true,
    this.time,
    this.amount,
    this.flag,
    this.news = false,
    required this.onTap,
  });

  final String name;
  final String subtitle;
  final String? photoPath;

  /// Keadaannya, di bawah keterangan: pil berwarna, atau teks saja.
  final String? status;
  final YbTagTone tone;
  final bool pill;

  /// Di ujung kanan: kapan, atau jumlahnya.
  final String? time;

  /// Angka besar di atas [time].
  final String? amount;
  final AdminFlag? flag;

  /// Bertitik biru.
  final bool news;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final muted = YbText.body(size: 12.5, color: YbColors.muted);
    // Di layar sempit atau huruf besar, waktunya turun ke bawah.
    final stacked = ybCompact(context) || ybNarrow(context);
    final end = [
      if (amount case final amount?)
        Text(amount, style: YbText.score(size: 21), softWrap: false),
      if (time case final time?)
        Text(
          time,
          textAlign: stacked ? TextAlign.start : TextAlign.end,
          style: muted,
        ),
    ];
    return Semantics(
      button: onTap != null,
      hint: news ? 'Ada yang baru' : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
          child: Row(
            children: [
              Padding(
                // Dengan pil di bawahnya, kotaknya sejajar dengan namanya.
                padding: EdgeInsets.only(
                  bottom: pill && status != null ? 28 : 0,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AdminMark(name: name, photoPath: photoPath),
                    if (flag case final flag?)
                      Positioned(left: -11, top: -11, child: _Flag(flag))
                    else if (news)
                      Positioned(
                        right: -5,
                        top: -5,
                        child: YbNewDot(ring: YbColors.surface),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    YbFitText(
                      name,
                      style: YbText.body(size: 15.5, weight: FontWeight.w600),
                      minSize: 12,
                      maxLines: 2,
                    ),
                    Text(
                      subtitle,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (status case final status?) ...[
                      SizedBox(height: pill ? 5 : 1),
                      pill
                          ? YbTag(status, tone: tone, pill: true)
                          : YbStatusText(status, tone: tone, size: 13.5),
                    ],
                    if (stacked && end.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: end,
                      ),
                    ],
                  ],
                ),
              ),
              if (!stacked && end.isNotEmpty) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 92),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: end,
                  ),
                ),
              ],
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: YbColors.control,
                ),
              ] else
                const SizedBox(width: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.flag);

  final AdminFlag flag;

  @override
  Widget build(BuildContext context) => Container(
    width: 25,
    height: 25,
    decoration: BoxDecoration(
      color: flag.serious ? YbBrand.dueVeryLate : YbBrand.dueBar,
      shape: BoxShape.circle,
      border: Border.all(color: YbColors.surface, width: 2),
    ),
    child: Icon(
      flag.icon,
      size: 13,
      color: flag.serious ? Colors.white : YbColors.onAccent,
    ),
  );
}

/// Judul bagian dengan keterangan pendek di ujung kanannya.
class AdminSectionTitle extends StatelessWidget {
  const AdminSectionTitle(this.text, {super.key, this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          YbSectionTitle(text),
          if (note case final note?)
            Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
        ],
      ),
    ),
  );
}

/// Pita keadaan selebar layar di bawah kepala halaman detail.
class AdminBand extends StatelessWidget {
  const AdminBand({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tone,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final YbTagTone tone;

  @override
  Widget build(BuildContext context) {
    final (back, badge, ink) = switch (tone) {
      YbTagTone.error => (
        YbColors.errorSoft,
        YbBrand.dueVeryLate,
        Colors.white,
      ),
      YbTagTone.success => (YbColors.successSoft, YbBrand.court, Colors.white),
      YbTagTone.warning => (
        YbColors.warningSoft,
        YbBrand.dueBar,
        YbColors.onAccent,
      ),
      _ => (YbColors.primarySoft, YbBrand.nightGlow, Colors.white),
    };
    return Container(
      color: back,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: MergeSemantics(
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: badge, shape: BoxShape.circle),
              child: Icon(icon, size: 22, color: ink),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: YbText.display(size: 17, height: 1.25)),
                  Text(
                    subtitle,
                    style: YbText.body(size: 13.5, color: YbColors.muted),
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

/// Kejadian bertitik warna: laporan pemain, atau riwayat satu PB.
class AdminEvent extends StatelessWidget {
  const AdminEvent({
    super.key,
    required this.color,
    required this.title,
    this.note,
    required this.time,
  });

  final Color color;
  final String title;
  final String? note;
  final String time;

  @override
  Widget build(BuildContext context) {
    final when = Text(
      time,
      style: YbText.body(size: 12.5, color: YbColors.muted),
    );
    final stacked = ybCompact(context) || ybNarrow(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 10,
              height: 10,
              margin: EdgeInsets.only(top: ybWithText(context, 6)),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  if (note case final note?)
                    Text(
                      note,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  if (stacked) when,
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: when,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Gambar di layar kosong admin: piala, toko, atau dompet.
enum AdminArt { trophy, shop, wallet }

class AdminEmptyArt extends StatelessWidget {
  const AdminEmptyArt(this.art, {super.key});

  final AdminArt art;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: const Size(264, 215), painter: _ArtPainter(art)),
  );
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.art);

  final AdminArt art;

  static const _white = Color(0xFFF5F6F3);

  @override
  void paint(Canvas canvas, Size size) {
    // Ukuran gambar aslinya 160 × 130.
    final scale = size.width / 160;
    canvas.scale(scale);
    final lime = YbPalette.light.accent;
    void box(double x, double y, double w, double h, double r, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          Paint()..color = color,
        );
    void shape(Path path, Color color) =>
        canvas.drawPath(path, Paint()..color = color);

    switch (art) {
      case AdminArt.trophy:
        canvas.drawPath(
          Path()
            ..moveTo(44, 26)
            ..lineTo(20, 26)
            ..relativeCubicTo(0, 28, 12, 40, 32, 42)
            ..moveTo(116, 26)
            ..lineTo(140, 26)
            ..relativeCubicTo(0, 28, -12, 40, -32, 42),
          Paint()
            ..color = lime
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..strokeCap = StrokeCap.round,
        );
        shape(
          Path()
            ..moveTo(42, 14)
            ..lineTo(118, 14)
            ..lineTo(118, 48)
            ..relativeCubicTo(0, 26, -15, 42, -38, 42)
            ..cubicTo(57, 90, 42, 74, 42, 48)
            ..close(),
          lime,
        );
        shape(
          Path()
            ..moveTo(42, 14)
            ..lineTo(62, 14)
            ..lineTo(62, 48)
            ..relativeCubicTo(0, 20, 5, 34, 18, 42)
            ..relativeCubicTo(-23, 0, -38, -16, -38, -42)
            ..close(),
          Colors.white.withValues(alpha: 0.35),
        );
        box(72, 88, 16, 18, 0, YbBrand.limeDot);
        box(48, 104, 64, 22, 6, _white);
      case AdminArt.shop:
        box(24, 56, 112, 70, 6, _white);
        shape(
          Path()..addPolygon(const [
            Offset(28, 16),
            Offset(132, 16),
            Offset(148, 52),
            Offset(12, 52),
          ], true),
          YbBrand.nightRaised,
        );
        for (var i = 0; i < 4; i++) {
          final x = 12.0 + 34 * i;
          shape(
            Path()
              ..moveTo(x, 52)
              ..lineTo(x + 34, 52)
              ..lineTo(x + 34, 60)
              ..arcToPoint(Offset(x, 60), radius: const Radius.circular(17))
              ..close(),
            i.isEven ? lime : _white,
          );
        }
        box(38, 86, 34, 40, 4, YbBrand.sky);
        box(84, 86, 40, 24, 4, YbBrand.nightRaised);
      case AdminArt.wallet:
        box(18, 34, 118, 88, 14, YbBrand.featherBlue);
        canvas
          ..save()
          ..translate(78, 38)
          ..rotate(-0.105)
          ..translate(-78, -38);
        box(40, 12, 76, 52, 6, lime);
        canvas.restore();
        canvas.drawCircle(
          const Offset(78, 36),
          11,
          Paint()..color = YbBrand.limeDot,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTWH(18, 62, 118, 60),
            topRight: const Radius.circular(14),
            bottomRight: const Radius.circular(14),
            bottomLeft: const Radius.circular(14),
          ),
          Paint()..color = _white,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTWH(92, 80, 52, 24),
            topLeft: const Radius.circular(12),
            bottomLeft: const Radius.circular(12),
          ),
          Paint()..color = YbBrand.nightRaised,
        );
        canvas.drawCircle(const Offset(108, 92), 5, Paint()..color = lime);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.art != art;
}
