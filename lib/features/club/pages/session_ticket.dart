import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/ticket.dart';
import '../../../core/widgets/yb_brand.dart' show YbLogoMark;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:membership, :pb, :event) = entry;
    final memberId = membership.memberId;
    final rsvp = event.rsvps[memberId];
    final due = event.dues[memberId];
    final going = event.goingCount;
    final screen = MediaQuery.sizeOf(context).width;
    final w = width == null ? screen - 32 : width!.clamp(0, screen - 56);
    final stub = large ? 92.0 : 72.0;

    // Belum menjawab: tanpa tombol. Seluruh tiket bisa ditekan untuk
    // menjawab ikut atau tidak di halaman PB-ku.
    final Widget? status = switch (rsvp) {
      null => null,
      Rsvp.ikut when due != null && !due.paid && due.billable => _StatusChip(
        icon: Icons.account_balance_wallet_outlined,
        text: due.awaitingCheck
            ? 'Bukti dicek'
            : 'Bayar ${formatRupiahShort(due.remaining)}',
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
        child: YbTicket(
          stubWidth: stub,
          onTap: () => context.push('/pb-ku/${pb.id}'),
          stub: TicketDateStub(date: event.start, large: large),
          body: _TicketBody(
            large: large,
            pb: pb,
            title: event.title,
            time: event.timeRange,
            venue: event.venue,
            going: going,
            status: status,
          ),
        ),
      ),
    );
  }
}

/// Potongan tanggal limau: hari, tanggal besar, bulan.
class TicketDateStub extends StatelessWidget {
  const TicketDateStub({super.key, required this.date, this.large = false});

  final DateTime date;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final label = YbText.body(
      size: large ? 12 : 11,
      weight: FontWeight.w800,
      color: YbColors.onAccent,
    ).copyWith(letterSpacing: 1.2);
    return Container(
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

/// Potongan tanggal yang belum terisi: kotak putus-putus berisi kok.
class TicketEmptyStub extends StatelessWidget {
  const TicketEmptyStub({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbBrand.nightRaised,
    child: Center(
      child: CustomPaint(
        painter: _DashedBox(YbColors.accent),
        child: const SizedBox(
          width: 52,
          height: 60,
          child: Center(child: YbLogoMark(width: 36, onDark: true)),
        ),
      ),
    ),
  );
}

class _DashedBox extends CustomPainter {
  const _DashedBox(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(YbRadius.sm),
        ),
      );
    for (final m in outline.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

class _TicketBody extends StatelessWidget {
  const _TicketBody({
    this.large = false,
    required this.pb,
    required this.title,
    required this.time,
    required this.venue,
    required this.going,
    required this.status,
  });

  final bool large;
  final Pb pb;
  final String title;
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
        const Positioned.fill(child: TicketPrintFrame()),
        Padding(
          padding: large
              ? const EdgeInsets.fromLTRB(20, 20, 16, 20)
              : const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title.toUpperCase(),
                maxLines: 2,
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
              // Nama PB di barisnya sendiri dan selalu utuh, sepanjang apa pun.
              Text(
                pb.name,
                style: YbText.body(
                  size: large ? 15 : 13,
                  weight: FontWeight.w600,
                  color: YbColors.onNight,
                ),
              ),
              Text(
                venue,
                maxLines: 2,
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
