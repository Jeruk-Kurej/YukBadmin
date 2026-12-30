import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/fit_text.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../app/theme.dart';
import '../../app/tours.dart';
import '../../core/widgets/tour.dart' show TourBanner;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../account/manager_invite_card.dart';
import '../account/state/notices.dart';
import '../club/pages/membership_empty.dart';
import '../club/data/club_models.dart';
import '../club/pages/bill_slip.dart' show DueStageLook;
import '../club/pages/session_ticket.dart';
import '../club/state/club_providers.dart';
import '../competition/widgets/competition_card.dart';
import '../content/data/content_models.dart';
import '../content/state/content_providers.dart';
import '../content/widgets/article_card.dart';
import '../manage/data/manage_models.dart'
    show DueStage, SessionEvent, lateText, lateTitle, longestLate, monthNames;
import '../manage/state/manage_providers.dart' show nowProvider;
import '../pb/data/pb_models.dart';
import '../pb/pages/pb_card.dart';
import '../pb/pages/saved_page.dart' show JoinStageTag;
import '../pb/state/my_joins.dart';
import '../pb/state/providers.dart';
import 'empty_day_card.dart';
import '../auth/guest_gate.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// P3 Beranda: ringkasan pribadi, bukan salinan Cari PB.
///
/// Member melihat jadwal hari ini, kalender mini satu minggu, dan iuran
/// yang belum dibayar (hanya kalau ada). Yang belum punya PB melihat
/// langkah memulai, status permintaan gabung, dan PB yang disimpan. Setelah
/// itu konten komunitas: lomba, tips legenda, dan fakta.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    final isMember = ref.watch(membershipProvider).isNotEmpty;
    final tourSeen = ref.watch(playerTourSeenProvider);
    final pbs = ref.watch(pbListProvider);
    const gap = SizedBox(height: 28);
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );

    // Ajakan tur diletakkan setelah bagian pribadi pertama, supaya hal
    // terpenting hari ini (tiket atau langkah memulai) tetap di layar pertama.
    final tour = [
      if (!tourSeen) ...[
        gap,
        pad(
          TourBanner(
            title: 'Baru di YukBadmin?',
            message: 'Ikuti tur singkat: cari PB, saring, dan cara gabung.',
            onStart: () => startPlayerTour(context, ref),
            onClose: () => ref.read(playerTourSeenProvider.notifier).markSeen(),
          ),
        ),
      ],
    ];

    // Bukan ListView, supaya semua bagian sudah dibangun dan bisa disorot
    // tur meski berada di bawah hero.
    return YbCollapsingTitle(
      title: 'Beranda',
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HomeHero(name: user?.firstName ?? 'pemain', member: isMember),
            const SizedBox(height: 20),
            const ManagerInviteCards(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 20),
            ),
            if (pbs.hasError && !pbs.hasValue) ...[
              pad(
                YbEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Data PB gagal dimuat',
                  message: 'Periksa koneksimu, lalu coba lagi.',
                  actionLabel: 'Coba lagi',
                  onAction: () => reloadPbs(ref),
                ),
              ),
              gap,
            ],
            if (isMember) ...[
              const _PromotionNotices(),
              pad(
                YbSectionTitle(
                  'Jadwalmu',
                  action: 'PB-ku',
                  onAction: () => context.push('/pb-ku'),
                ),
              ),
              const SizedBox(height: 8),
              // Lapisan sendiri: saat halaman digulir cukup digeser, tidak
              // digambar ulang.
              const RepaintBoundary(child: _WeekSchedule()),
              ...tour,
              // Hanya muncul saat ada tagihan; PB-ku ada di tautan judul
              // Jadwalmu, dan ringkasan kas pengurus ada di dasbor Kelola.
              const RepaintBoundary(child: _MyDuesSection()),
            ] else ...[
              RepaintBoundary(
                child: pad(const MembershipEmpty(child: _GettingStarted())),
              ),
              ...tour,
              const _JoinRequestsSection(),
              const _SavedSection(),
            ],
            // Konten komunitas setelah bagian pribadi. Seksi artikel yang
            // kosong tidak tampil (jaraknya ikut di dalam seksi); Info lomba
            // selalu ada.
            const RepaintBoundary(child: CompetitionSection()),
            for (final kind in ArticleKind.values)
              RepaintBoundary(child: _CommunitySection(kind: kind)),
          ],
        ),
      ),
    );
  }
}

/// Hero Beranda: logo, sapaan, lalu keadaan hari ini. Yang belum punya PB
/// mendapat satu tombol ke tab Cari PB.
class _HomeHero extends ConsumerWidget {
  const _HomeHero({required this.name, required this.member});

  final String name;
  final bool member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    final tickets = ref.watch(upcomingTicketsProvider);
    final today = tickets.where((t) => _sameDay(t.event.start, now)).toList();
    final next = tickets.firstOrNull;

    // Judul hero sebesar papan skor: dua baris rapat, baris kedua limau.
    final title = YbText.hero(size: 46, color: YbColors.onNight, height: 1.0);
    // Di layar kecil hurufnya mengecil, supaya tetap dua baris dan tidak ada
    // kata yang patah.
    Widget lines(String first, String second) => LayoutBuilder(
      builder: (context, box) => Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$first\n'),
            TextSpan(
              text: second,
              style: TextStyle(color: YbColors.accent),
            ),
          ],
        ),
        style: title.copyWith(
          fontSize: ybFitSize(
            context,
            [first, second],
            title,
            box.maxWidth,
            min: 28,
          ),
        ),
        textScaler: TextScaler.noScaling,
      ),
    );

    // Selama PB-ku belum diketahui, jangan menyebut belum punya PB.
    final known = ref.watch(membershipLoadProvider) == MembershipLoad.ready;

    final (Widget headline, String label) = switch (member) {
      false when !known => (
        lines('Yuk main', 'badminton.'),
        'Jadwalmu muncul setelah data PB termuat',
      ),
      false => (
        lines('Yuk cari PB', 'pertamamu.'),
        'Cari PB, simpan, lalu minta gabung',
      ),
      true when today.isNotEmpty => (
        lines('Hari ini', 'waktunya main.'),
        'Hari ini, ${today.first.event.timeRange}',
      ),
      true when next != null => (
        lines('Main lagi', '${dayNames[next.event.start.weekday]}.'),
        'Sesi berikutnya, ${next.event.timeRange}',
      ),
      true => (
        lines('Belum ada', 'sesi terjadwal.'),
        'Jadwal muncul setelah pengurus membuat sesi',
      ),
    };

    return YbArcHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              // Di layar sempit dengan teks besar, logo mengecil supaya
              // lonceng tetap muat.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: YbLogo(size: 42, onDark: true),
                  ),
                ),
              ),
              SizedBox(width: 12),
              _NoticeBell(),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Halo, $name',
            style: YbText.body(
              size: 15,
              weight: FontWeight.w600,
              color: YbColors.onNight.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(header: true, child: headline),
          const SizedBox(height: 10),
          Text(
            label,
            style: YbText.body(
              size: 14,
              weight: FontWeight.w500,
              color: YbColors.onNight.withValues(alpha: 0.8),
            ),
          ),
          if (member) ...[
            const SizedBox(height: 18),
            const _MemberScoreboard(),
          ],
          if (!member || next == null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              // Tur member menyorot tab, bukan tombol ini.
              key: member ? null : TourKeys.homeSearch,
              style: FilledButton.styleFrom(
                backgroundColor: YbColors.accent,
                foregroundColor: YbColors.onAccent,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                textStyle: YbText.body(size: 16, weight: FontWeight.w700),
              ),
              onPressed: () => context.go('/cari'),
              icon: const Icon(Icons.search_rounded, size: 20),
              label: const Text('Cari PB'),
            ),
          ],
          const SizedBox(height: 22),
        ],
      ),
    );
  }
}

/// Papan skor hero untuk member: sesi minggu ini, sesi yang belum dijawab,
/// dan iuran yang belum lunas. Tiap angka membuka halaman yang mengurusnya.
class _MemberScoreboard extends ConsumerWidget {
  const _MemberScoreboard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    final memberships = ref.watch(membershipProvider);
    final tickets = ref.watch(upcomingTicketsProvider);
    final weekEnd = _dateOnly(now).add(const Duration(days: 7));
    final thisWeek = tickets
        .where((t) => t.event.start.isBefore(weekEnd))
        .length;
    final unanswered = memberships.fold(
      0,
      (sum, m) => sum + m.unansweredCount(now),
    );
    final unpaid = memberships.fold(
      0,
      (sum, m) => sum + m.unpaidDues().fold(0, (s, d) => s + d.$2.remaining),
    );
    return _Scoreboard(
      cells: [
        (
          value: '$thisWeek',
          label: 'sesi 7 hari',
          hot: false,
          onTap: () => context.push('/pb-ku'),
        ),
        (
          value: '$unanswered',
          label: 'belum dijawab',
          hot: unanswered > 0,
          onTap: () => context.push('/pb-ku'),
        ),
        (
          value: unpaid == 0 ? 'Lunas' : formatRupiahShort(unpaid),
          label: unpaid == 0 ? 'iuran' : 'belum lunas',
          hot: unpaid > 0,
          onTap: () => context.push('/riwayat'),
        ),
      ],
    );
  }
}

typedef _ScoreCell = ({
  String value,
  String label,
  bool hot,
  VoidCallback? onTap,
});

/// Panel angka di hero, seperti papan skor lapangan: angka besar Barlow
/// Condensed dipisah garis tipis. Angka yang perlu ditindak berwarna limau.
class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.cells});

  final List<_ScoreCell> cells;

  @override
  Widget build(BuildContext context) {
    final divider = Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 12),
      color: YbColors.onNight.withValues(alpha: 0.14),
    );
    return Material(
      color: YbBrand.nightRaised,
      borderRadius: BorderRadius.circular(YbRadius.md),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) {
          // Semua keterangan sama besar, dan mengecil sedikit kalau huruf HP
          // yang besar membuat salah satu katanya tidak muat.
          final label = ybFitSize(
            context,
            [for (final c in cells) ...c.label.split(' ')],
            _ScoreCellView.labelStyle,
            (box.maxWidth - cells.length + 1) / cells.length -
                _ScoreCellView.padding.horizontal,
            min: 12,
          );
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in cells.indexed) ...[
                  if (i > 0) divider,
                  Expanded(
                    child: _ScoreCellView(cell: c, labelSize: label),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ScoreCellView extends StatelessWidget {
  const _ScoreCellView({required this.cell, required this.labelSize});

  final _ScoreCell cell;

  /// Dalam piksel layar, sudah mengikuti ukuran huruf HP.
  final double labelSize;

  static const padding = EdgeInsets.fromLTRB(12, 12, 8, 12);

  static TextStyle get labelStyle => YbText.body(
    size: 12,
    weight: FontWeight.w600,
    color: YbColors.onNight.withValues(alpha: 0.72),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: cell.onTap != null,
      label: '${cell.value} ${cell.label}',
      excludeSemantics: true,
      onTap: cell.onTap,
      child: InkWell(
        onTap: cell.onTap,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Tinggi tetap: angka yang dikecilkan supaya muat tetap
              // sejajar dengan angka lain, dan label di bawahnya rata.
              SizedBox(
                height: 36,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: YbRollingText(
                    cell.value,
                    style: YbText.score(
                      size: 36,
                      color: cell.hot ? YbColors.accent : YbColors.onNight,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                cell.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: labelStyle.copyWith(fontSize: labelSize),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status tiga langkah memulai: preferensi, simpan PB, minta gabung.
List<bool> _startStepsDone(WidgetRef ref) {
  final prefs = ref.watch(preferencesProvider);
  return [
    prefs.level != null || prefs.weekdays.isNotEmpty,
    ref.watch(savedProvider).isNotEmpty,
    ref.watch(myJoinsProvider).isNotEmpty,
  ];
}

/// Kalender mini tujuh hari mulai hari ini. Hari yang ada sesinya diberi
/// titik; mengetuk hari menampilkan tiket sesi di hari itu.
class _WeekSchedule extends ConsumerStatefulWidget {
  const _WeekSchedule();

  @override
  ConsumerState<_WeekSchedule> createState() => _WeekScheduleState();
}

class _WeekScheduleState extends ConsumerState<_WeekSchedule> {
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider)();
    final tickets = ref.watch(upcomingTicketsProvider);
    final start = _dateOnly(now);
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    List<TicketEntry> on(DateTime day) =>
        tickets.where((t) => _sameDay(t.event.start, day)).toList();

    // Bawaan: hari terdekat yang ada sesinya, atau hari ini.
    final selected =
        _picked ??
        days.where((d) => on(d).isNotEmpty).firstOrNull ??
        days.first;
    final shown = on(selected);

    final strip = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final (i, day) in days.indexed)
            Expanded(
              child: _DayCell(
                day: day,
                today: i == 0,
                count: on(day).length,
                selected: _sameDay(day, selected),
                onTap: () => setState(() => _picked = day),
              ),
            ),
        ],
      ),
    );

    // Deretan hari di atas: pilih hari dulu, isinya muncul di bawahnya. Posisi
    // harinya tetap walau tinggi tiket dan kartu kosong berbeda.
    return YbFresh(
      on: selected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          strip,
          const SizedBox(height: 10),
          if (shown.isEmpty)
            YbFreshRow(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: EmptyDayCard(
                  date: selected,
                  onTap: () {
                    // Saringan lama dibuang supaya hasilnya tidak kosong tanpa
                    // sebab yang jelas.
                    ref
                        .read(filterProvider.notifier)
                        .set(PbFilter(weekday: selected.weekday));
                    context.go('/cari');
                  },
                ),
              ),
            )
          else
            for (final (i, t) in shown.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              YbFreshRow(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SessionTicket(entry: t, large: true),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Satu hari di kalender mini: nama hari, tanggal, dan titik kalau ada sesi.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final DateTime day;
  final bool today;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = today ? 'Hari ini' : dayNames[day.weekday]!;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$name ${day.day}, ${count == 0 ? 'tidak ada sesi' : '$count sesi'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: ConstrainedBox(
          // Tetap 44 pt lebih supaya mudah ditekan walau tampil ringkas.
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dayShort[day.weekday]!,
                  style: YbText.body(
                    size: 11,
                    weight: FontWeight.w600,
                    color: today ? YbColors.primary : YbColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // Gaya kalender iOS: tanggal dalam lingkaran, terisi saat
              // dipilih, bergaris saat hari ini.
              AnimatedContainer(
                duration: YbMotion.of(
                  context,
                  const Duration(milliseconds: 160),
                ),
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? YbColors.primary : Colors.transparent,
                  shape: BoxShape.circle,
                  border: today && !selected
                      ? Border.all(color: YbColors.primary, width: 1.5)
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: YbText.score(
                      size: 16,
                      color: selected
                          ? YbColors.onPrimary
                          : today
                          ? YbColors.primary
                          : YbColors.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: count == 0 ? Colors.transparent : YbColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pemberitahuan untuk member yang otomatis masuk dari daftar tunggu.
/// Tekan untuk membuka PB-nya; tombol silang menutupnya.
class _PromotionNotices extends ConsumerWidget {
  const _PromotionNotices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(promotionNoticesProvider);
    if (notices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, n) in notices.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            _PromotionCard(pbId: n.pbId, event: n.event),
          ],
        ],
      ),
    );
  }
}

class _PromotionCard extends ConsumerWidget {
  const _PromotionCard({required this.pbId, required this.event});

  final String pbId;
  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = event.start;
    final day =
        '${dayNames[d.weekday]}, ${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
    return Material(
      color: YbColors.successSoft,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/pb-ku/$pbId'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.celebration_outlined,
                  size: 22,
                  color: YbColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kamu masuk dari daftar tunggu',
                        style: YbText.body(size: 15, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${event.title} · $day',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tutup pemberitahuan',
                onPressed: () => ref
                    .read(seenPromotionsProvider.notifier)
                    .dismiss(pbId, event.id),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: YbColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Iuranku: total iuran yang belum lunas di semua PB-ku. Tidak tampil kalau
/// semua sudah lunas. Warna kartunya mengikuti iuran yang paling lama lewat
/// batas bayar.
class _MyDuesSection extends ConsumerWidget {
  const _MyDuesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(membershipProvider);
    final unpaid = [for (final m in memberships) ...m.unpaidDues()];
    // Kalau semua lunas, papan skor hero sudah menulis "Lunas".
    if (unpaid.isEmpty) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final total = unpaid.fold(0, (sum, d) => sum + d.$2.remaining);
    final checking = unpaid.where((d) => d.$2.awaitingCheck).length;
    final deadlines = [for (final m in memberships) ...m.deadlines()];
    final late = longestLate(deadlines, now);
    final stage = DueStage.of(late);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbSectionTitle(
            'Iuranku',
            action: 'Riwayat',
            onAction: () => context.push('/riwayat'),
          ),
          const SizedBox(height: 8),
          _BigFigureCard(
            semanticLabel:
                '${formatRupiah(total)} belum lunas'
                '${late == null ? '' : ', ${lateText(late)}'}',
            label: late == null
                ? 'Belum lunas'
                : lateTitle(late, several: deadlines.length > 1),
            fill: stage.fill,
            ink: stage.ink,
            figure: formatRupiah(total),
            // Selalu dua baris, supaya kartunya sama tinggi di semua keadaan.
            caption: checking > 0
                ? '${unpaid.length} sesi\n$checking bukti menunggu dicek'
                : '${unpaid.length > 1 ? '${unpaid.length} sesi, batas bayar paling awal' : 'Batas bayar'}\n'
                      '${deadlines.reduce((a, b) => b.lateFrom.isBefore(a.lateFrom) ? b : a).label}',
            onTap: () => context.push('/riwayat'),
          ),
        ],
      ),
    );
  }
}

/// Kartu sorotan satu angka besar bergaya stiker ([YbDepth.pop]): isi
/// berwarna, angka papan skor, keterangan, dan ilustrasi raket serta kok di
/// kanan. Seluruh kartu ditekan.
class _BigFigureCard extends StatelessWidget {
  const _BigFigureCard({
    required this.semanticLabel,
    required this.figure,
    required this.caption,
    required this.onTap,
    required this.fill,
    required this.ink,
    this.label,
  });

  final String semanticLabel;

  /// Label status kecil di atas angka, misalnya "Belum lunas".
  final String? label;
  final String figure;
  final String caption;
  final VoidCallback onTap;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    // Tulisan putih di latar merah perlu lebih pekat supaya tetap terbaca.
    final darkInk = ink == YbColors.onAccent;
    final soft = ink.withValues(alpha: darkInk ? 0.72 : 0.88);
    return Semantics(
      button: true,
      label: '$semanticLabel. ${caption.replaceAll('\n', ' ')}',
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        // Ruang untuk bayangan padat yang bergeser ke kanan bawah.
        margin: const EdgeInsets.only(right: 3, bottom: 5),
        decoration: YbDepth.pop(fill),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned(
                  right: -6,
                  top: 10,
                  bottom: -24,
                  width: 120,
                  child: YbRacketArt(color: ink),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 110, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (label != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            // Bukan warna tepi: di mode gelap tepinya terang
                            // dan tulisan lime di atasnya hilang.
                            color: darkInk ? YbColors.night : ink,
                            borderRadius: BorderRadius.circular(YbRadius.pill),
                          ),
                          child: Text(
                            label!,
                            style: YbText.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: fill,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: YbRollingText(
                          figure,
                          style: YbText.score(size: 44, color: ink),
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final line in caption.split('\n'))
                        YbOneLine(
                          line,
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w500,
                            color: soft,
                          ),
                        ),
                    ],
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

/// Tiga langkah untuk pemain yang belum punya PB.
class _GettingStarted extends ConsumerWidget {
  const _GettingStarted();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider) == null) return const _GuestStart();
    final done = _startStepsDone(ref);
    final steps = [
      (
        done: done[0],
        title: 'Atur preferensi main',
        hint: 'Level, lokasi, dan hari main membantu mencari PB yang cocok.',
        onTap: () => context.push('/preferensi/ubah'),
      ),
      (
        done: done[1],
        title: 'Simpan PB yang cocok',
        hint: 'Tekan ikon simpan di halaman PB supaya mudah dibandingkan.',
        onTap: () => context.go('/cari'),
      ),
      (
        done: done[2],
        title: 'Minta gabung',
        hint: 'Hubungi pengurus atau kirim permintaan dari halaman PB.',
        onTap: () => context.push('/tersimpan'),
      ),
    ];
    final doneCount = steps.where((s) => s.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSectionTitle('Langkah memulai ($doneCount/${steps.length})'),
        const SizedBox(height: 8),
        YbGroup(
          children: [
            for (final (i, s) in steps.indexed)
              YbListRow(
                leading: _StepMark(number: i + 1, done: s.done),
                title: s.title,
                subtitle: s.done ? 'Sudah' : s.hint,
                subtitleMaxLines: null,
                onTap: s.onTap,
              ),
          ],
        ),
      ],
    );
  }
}

/// Langkah awal untuk tamu: yang bisa dilakukan tanpa akun, lalu ajakan masuk.
class _GuestStart extends StatelessWidget {
  const _GuestStart();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Jelajahi YukBadmin'),
        const SizedBox(height: 8),
        YbGroup(
          children: [
            YbListRow(
              icon: Icons.search_rounded,
              title: 'Cari PB',
              subtitle: 'Lihat yang terdekat, lalu saring level dan harinya.',
              onTap: () => context.go('/cari'),
            ),
            YbListRow(
              icon: Icons.storefront_outlined,
              title: 'Lihat perlengkapan',
              subtitle: 'Raket, sepatu, dan shuttlecock.',
              onTap: () => context.go('/perlengkapan'),
            ),
            YbListRow(
              icon: Icons.login_rounded,
              title: 'Masuk untuk bergabung',
              subtitle: 'Gabung PB, bayar iuran, dan ikut lomba.',
              onTap: () => context.push('/masuk'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Nomor langkah, atau centang kalau langkahnya sudah dikerjakan.
class _StepMark extends StatelessWidget {
  const _StepMark({required this.number, required this.done});

  final int number;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: done ? 'Langkah $number selesai' : 'Langkah $number',
      excludeSemantics: true,
      // Cap bulat bergaya stiker: putih bernomor, limau bercentang setelah
      // selesai. Jarak kanan bawah untuk bayangan padatnya.
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: YbDepth.pop(
          done ? YbColors.accent : YbColors.surface,
          circle: true,
          offset: Offset.zero,
        ),
        child: done
            ? const Icon(
                Icons.check_rounded,
                size: 20,
                color: YbColors.onAccent,
              )
            : Text(
                '$number',
                // Lingkarannya tidak ikut membesar.
                textScaler: TextScaler.noScaling,
                style: YbText.score(size: 20),
              ),
      ),
    );
  }
}

/// Status permintaan gabung yang sudah dikirim, kalau ada.
class _JoinRequestsSection extends ConsumerWidget {
  const _JoinRequestsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final joins = ref.watch(myJoinsProvider);
    if (joins.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbSectionTitle(
            'Status gabung',
            action: 'Semua',
            onAction: () => context.push('/tersimpan'),
          ),
          const SizedBox(height: 8),
          YbGroup(
            children: [
              for (final j in joins)
                YbListRow(
                  icon: j.source == JoinSource.app
                      ? Icons.group_add_outlined
                      : Icons.chat_bubble_outline_rounded,
                  title: j.pb.name,
                  subtitle: j.source == JoinSource.app
                      ? 'Permintaan di app'
                      : 'Lewat WhatsApp',
                  tag: JoinStageTag(progress: j),
                  chevron: true,
                  onTap: () => context.push('/pb/${j.pb.id}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// PB yang disimpan pemain, untuk dibandingkan lagi.
class _SavedSection extends ConsumerWidget {
  const _SavedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedPbProvider).value ?? const <Pb>[];
    if (saved.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: YbSectionTitle(
              'PB tersimpan',
              action: 'Semua',
              onAction: () => context.push('/tersimpan'),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, pb) in saved.indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    PbTallCard(pb: pb),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Jarak lalu [ArticleCarouselSection]; tidak memakan tempat kalau kosong.
class _CommunitySection extends ConsumerWidget {
  const _CommunitySection({required this.kind});

  final ArticleKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final empty =
        ref.watch(visibleArticlesProvider(kind)).value?.isEmpty ?? true;
    if (empty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: ArticleCarouselSection(kind: kind),
    );
  }
}

/// Lonceng di kanan atas Beranda menuju Notifikasi. Angkanya jumlah
/// notifikasi yang perlu tindakan.
class _NoticeBell extends ConsumerWidget {
  const _NoticeBell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref
        .watch(playerNoticesProvider)
        .where((n) => n.needsAction)
        .length;
    return Badge(
      isLabelVisible: count > 0,
      backgroundColor: YbColors.accent,
      textColor: YbColors.onAccent,
      offset: const Offset(-2, 2),
      label: Text(count > 9 ? '9+' : '$count'),
      child: YbNightIconButton(
        icon: count > 0
            ? Icons.notifications_rounded
            : Icons.notifications_none_rounded,
        tooltip: count > 0 ? 'Notifikasi, $count perlu tindakan' : 'Notifikasi',
        onPressed: () async {
          if (!await requireLogin(context, 'melihat notifikasi')) return;
          if (context.mounted) context.push('/notifikasi');
        },
      ),
    );
  }
}
