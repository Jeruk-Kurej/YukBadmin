import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart';
import '../../manage/data/manage_models.dart';
import '../../../core/widgets/yb_widgets.dart' show formatRupiahShort;
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../data/club_models.dart';
import '../state/club_providers.dart';

/// Satu sesi dari PB-ku, siap ditampilkan sebagai tiket.
typedef TicketEntry = ({Membership membership, Pb pb, SessionEvent event});

/// Semua sesi mendatang dari semua PB-ku, dari yang paling dekat.
final upcomingTicketsProvider = Provider<List<TicketEntry>>((ref) {
  final memberships = ref.watch(membershipProvider);
  final pbs = ref.watch(pbListProvider).value ?? const <Pb>[];
  final now = ref.watch(nowProvider)();
  final list = <TicketEntry>[
    for (final m in memberships)
      if (pbs.where((p) => p.id == m.pbId).firstOrNull case final pb?)
        for (final e in m.upcoming(now)) (membership: m, pb: pb, event: e),
  ]..sort((a, b) => a.event.start.compareTo(b.event.start));
  return list;
});

/// P3 "Jadwalmu": tiket semua sesi PB-ku yang bisa digeser ke samping.
class ScheduleRail extends ConsumerWidget {
  const ScheduleRail({super.key, this.limit = 8});

  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tickets = ref.watch(upcomingTicketsProvider).take(limit).toList();
    if (tickets.isEmpty) {
      final first = ref.watch(membershipProvider).firstOrNull;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: YbDepth.surface(),
          child: Row(
            children: [
              Icon(Icons.event_busy_outlined, color: YbColors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Belum ada sesi terjadwal di PB-mu.',
                  style: YbText.body(color: YbColors.muted),
                ),
              ),
              if (first != null)
                TextButton(
                  onPressed: () => context.push('/pb-ku/${first.pbId}'),
                  child: const Text('Lihat PB-ku'),
                ),
            ],
          ),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in tickets.indexed) ...[
              if (i > 0) const SizedBox(width: 12),
              SessionTicket(entry: t, width: tickets.length == 1 ? null : 300),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tiket sesi: potongan tanggal limau, garis sobekan, lalu badan biru malam
/// berisi foto PB yang sangat tipis supaya teks tetap mudah dibaca.
class SessionTicket extends ConsumerWidget {
  const SessionTicket({
    super.key,
    required this.entry,
    this.width,
    this.large = false,
  });

  final TicketEntry entry;

  /// Ukuran besar untuk sorotan di Beranda: potongan tanggal lebih lebar,
  /// jam lebih besar, dan kartu lebih tinggi.
  final bool large;

  /// Lebar tetap di deretan; null berarti mengikuti lebar layar.
  final double? width;

  static const _notch = 18.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:membership, :pb, :event) = entry;
    final memberId = membership.memberId;
    final rsvp = event.rsvps[memberId];
    final due = event.dues[memberId];
    final going = event.goingCount;
    final screen = MediaQuery.sizeOf(context).width;
    final w = width == null ? screen - 32 : width!.clamp(0, screen - 56);
    final shortPb = pb.name.replaceFirst(' Surabaya', '');
    final stub = large ? 92.0 : 72.0;

    // Belum menjawab: tanpa tombol. Seluruh tiket bisa ditekan untuk
    // menjawab ikut atau tidak di halaman PB-ku.
    final Widget? status = switch (rsvp) {
      null => null,
      Rsvp.ikut when due != null && !due.paid && due.billable => _StatusChip(
        icon: Icons.account_balance_wallet_outlined,
        text: due.awaitingCheck
            ? 'Bukti dicek'
            : 'Bayar ${formatRupiahShort(due.amount)}',
        warning: !due.awaitingCheck,
      ),
      Rsvp.ikut => const _StatusChip(
        icon: Icons.check_rounded,
        text: 'Kamu ikut',
      ),
      Rsvp.tidak => const _StatusChip(text: 'Tidak ikut', muted: true),
      Rsvp.tunggu => _StatusChip(
        icon: Icons.hourglass_top_rounded,
        text: 'Daftar tunggu ke-${event.waitPosition(memberId) ?? 1}',
        muted: true,
      ),
    };

    return Semantics(
      button: true,
      label:
          '${event.title} ${pb.name}, ${dayNames[event.start.weekday]} '
          '${event.start.day} ${monthNames[event.start.month - 1]}, '
          '${event.timeRange}, ${event.venue}. $going ikut.',
      child: SizedBox(
        width: w.toDouble(),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.push('/pb-ku/${pb.id}'),
            customBorder: _TicketShape(stub: stub, notch: _notch),
            child: Stack(
              children: [
                // Lubang tiket dipotong langsung dari bentuk kartu, jadi
                // tepinya rapi dan bayangannya ikut melengkung.
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: YbColors.night,
                    shape: _TicketShape(stub: stub, notch: _notch),
                    // Bayangan padat bergaya stiker, mengikuti lubang tiket.
                    shadows: [
                      BoxShadow(
                        color: YbDepth.popEdge,
                        offset: const Offset(3, 5),
                      ),
                    ],
                  ),
                  child: ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: _TicketShape(stub: stub, notch: _notch),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _DateStub(
                            date: event.start,
                            width: stub,
                            large: large,
                          ),
                          Expanded(
                            child: _TicketBody(
                              large: large,
                              pb: pb,
                              kicker: '${event.title} · $shortPb',
                              time: event.timeRange,
                              venue: event.venue,
                              going: going,
                              status: status,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Garis sobekan di antara potongan tanggal dan badan tiket.
                Positioned(
                  left: stub - 1,
                  top: _notch / 2 + 6,
                  bottom: _notch / 2 + 6,
                  child: const ExcludeSemantics(child: _Perforation()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bentuk tiket: persegi panjang membulat dengan dua lekukan setengah
/// lingkaran di tepi atas dan bawah, tepat di garis sobekan.
class _TicketShape extends ShapeBorder {
  const _TicketShape({required this.stub, required this.notch});

  final double stub;
  final double notch;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(YbRadius.lg)),
      );
    final x = rect.left + stub;
    final r = notch / 2;
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, rect.top), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(x, rect.bottom), radius: r));
    return Path.combine(PathOperation.difference, card, holes);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => _TicketShape(stub: stub * t, notch: notch * t);
}

class _DateStub extends StatelessWidget {
  const _DateStub({
    required this.date,
    required this.width,
    this.large = false,
  });

  final DateTime date;
  final double width;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final label = YbText.body(
      size: large ? 12 : 11,
      weight: FontWeight.w800,
      color: YbColors.onAccent,
    ).copyWith(letterSpacing: 1.2);
    return Container(
      width: width,
      color: YbColors.accent,
      padding: EdgeInsets.symmetric(vertical: large ? 20 : 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(dayShort[date.weekday]!.toUpperCase(), style: label),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${date.day}',
              style: YbText.score(
                size: large ? 44 : 34,
                color: YbColors.onAccent,
              ),
            ),
          ),
          Text(
            monthNames[date.month - 1].substring(0, 3).toUpperCase(),
            style: label,
          ),
        ],
      ),
    );
  }
}

class _TicketBody extends StatelessWidget {
  const _TicketBody({
    this.large = false,
    required this.pb,
    required this.kicker,
    required this.time,
    required this.venue,
    required this.going,
    required this.status,
  });

  final bool large;
  final Pb pb;
  final String kicker;
  final String time;
  final String venue;
  final int going;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final soft = YbColors.onNight.withValues(alpha: 0.78);
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: YbColors.night)),
        // Foto PB sangat tipis; tanpa foto, garis lapangan samar.
        Positioned.fill(
          child: ExcludeSemantics(
            child: Opacity(
              opacity: 0.34,
              child: YbPhoto(
                path: pb.photoPaths.firstOrNull,
                fallback: const CustomPaint(painter: _CourtLines()),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  YbColors.night.withValues(alpha: 0.94),
                  YbColors.night.withValues(alpha: 0.55),
                ],
              ),
            ),
          ),
        ),
        // Bingkai limau tercetak di dalam badan tiket, seperti tiket
        // pertandingan. Varian tema stiker yang berbeda dari tepi kartu lain.
        Positioned.fill(
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(YbRadius.sm),
                  border: Border.all(
                    color: YbColors.accent.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: large
              ? const EdgeInsets.fromLTRB(20, 20, 16, 20)
              : const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                kicker.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YbText.body(
                  size: 11,
                  weight: FontWeight.w700,
                  color: soft,
                ).copyWith(letterSpacing: 0.8),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  time,
                  style: YbText.score(
                    size: large ? 36 : 26,
                    color: YbColors.onNight,
                  ),
                ),
              ),
              Text(
                venue,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YbText.body(size: large ? 15 : 13, color: soft),
              ),
              SizedBox(height: large ? 16 : 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.groups_rounded, size: 18, color: soft),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          going == 0 ? 'Belum ada' : '$going ikut',
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w600,
                            color: YbColors.onNight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ?status,
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.text,
    this.icon,
    this.warning = false,
    this.muted = false,
  });

  final String text;
  final IconData? icon;
  final bool warning;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final fg = warning
        ? YbColors.night
        : muted
        ? YbColors.onNight.withValues(alpha: 0.7)
        : YbColors.accent;
    final bg = warning
        ? YbColors.accent
        : YbColors.onNight.withValues(alpha: muted ? 0.10 : 0.14);
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              style: YbText.body(size: 12, weight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Garis putus-putus vertikal seperti sobekan tiket.
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(2, double.infinity), painter: _Dashes());
}

class _Dashes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = YbColors.night.withValues(alpha: 0.35)
      ..strokeWidth = 2;
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawLine(
        Offset(1, y),
        Offset(1, (y + 4).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => false;
}

/// Garis lapangan badminton putih, cadangan kalau PB belum punya foto.
class _CourtLines extends CustomPainter {
  const _CourtLines();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final r = Rect.fromLTWH(6, 6, size.width - 12, size.height - 12);
    canvas.drawRect(r, p);
    final cx = r.center.dx;
    canvas.drawLine(
      Offset(cx, r.top),
      Offset(cx, r.bottom),
      p..strokeWidth = 2.4,
    );
    p.strokeWidth = 1.4;
    final serviceGap = r.width * 0.16;
    for (final x in [
      cx - serviceGap,
      cx + serviceGap,
      r.left + 10,
      r.right - 10,
    ]) {
      canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), p);
    }
    for (final y in [r.top + 10, r.bottom - 10]) {
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y), p);
    }
    canvas.drawLine(
      Offset(r.left + 10, r.center.dy),
      Offset(cx - serviceGap, r.center.dy),
      p,
    );
    canvas.drawLine(
      Offset(cx + serviceGap, r.center.dy),
      Offset(r.right - 10, r.center.dy),
      p,
    );
  }

  @override
  bool shouldRepaint(_CourtLines oldDelegate) => false;
}
