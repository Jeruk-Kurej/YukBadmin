import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/court_scene.dart' show YbCourtScene;
import '../../core/widgets/covers.dart' show PbCover;
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/mascot.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../app/theme.dart';
import '../../app/tours.dart';
import '../../core/widgets/tour.dart' show TourBanner;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../account/manager_invite_card.dart';
import '../account/notice_frame.dart' show NoticeBell;
import '../account/state/notices.dart';
import '../club/pages/membership_empty.dart';
import '../club/data/club_models.dart';
import '../club/pages/bill_slip.dart' show DueStageLook;
import '../club/pages/session_reply.dart';
import '../club/pages/session_ticket.dart';
import '../club/state/club_providers.dart';
import '../competition/widgets/competition_card.dart';
import '../content/data/content_models.dart';
import '../content/state/content_providers.dart';
import '../content/widgets/article_card.dart';
import '../manage/data/manage_models.dart'
    show
        DueStage,
        Rsvp,
        SessionEvent,
        formatFullDate,
        formatLongDate,
        lateText,
        lateTitle,
        longestLate,
        monthNames;
import '../manage/state/manage_providers.dart' show nowProvider;
import '../pb/data/pb_models.dart';
import '../location/state/location_providers.dart' show playerLocationProvider;
import '../pb/pages/pb_avatar.dart';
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
/// Member langsung melihat kapan main lagi, siapa yang ikut, dan tombol
/// menjawabnya; lalu iuran yang belum dibayar (hanya kalau ada), kalender
/// seminggu, dan PB-nya. Yang belum punya PB melihat PB yang cocok dan langkah
/// memulai. Setelah itu konten komunitas: lomba, tips legenda, dan fakta.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    final isMember = ref.watch(membershipProvider).isNotEmpty;
    final tourSeen = ref.watch(playerTourSeenProvider);
    final pbs = ref.watch(pbListProvider);
    final next = ref.watch(upcomingTicketsProvider).firstOrNull;
    const gap = SizedBox(height: 28);
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: child,
    );

    // Ajakan tur diletakkan setelah bagian pribadi pertama, supaya hal
    // terpenting hari ini tetap di layar pertama.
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
            if (isMember) const RepaintBoundary(child: _DueBand()),
            const SizedBox(height: 16),
            const ManagerInviteCards(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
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
              // Lapisan sendiri: saat halaman digulir cukup digeser, tidak
              // digambar ulang.
              if (next != null) ...[
                RepaintBoundary(child: _WeekSchedule(next: next)),
                const SizedBox(height: 18),
              ],
              const _MyPbs(),
              ...tour,
              if (next == null) const RepaintBoundary(child: _SuitedSection()),
            ] else ...[
              const RepaintBoundary(child: _SuitedSection(top: 4)),
              RepaintBoundary(
                child: pad(const MembershipEmpty(child: _GettingStarted())),
              ),
              ...tour,
              const _JoinRequestsSection(),
              const _SavedSection(),
            ],
            // Konten komunitas setelah bagian pribadi. Seksi artikel yang
            // kosong tidak tampil (jaraknya ikut di dalam seksi); Info lomba
            // selalu ada. Yang belum punya PB melihat lomba lebih dulu.
            if (!isMember) const RepaintBoundary(child: CompetitionSection()),
            const RepaintBoundary(
              child: _CommunitySection(kind: ArticleKind.tips),
            ),
            if (isMember) const RepaintBoundary(child: CompetitionSection()),
            for (final kind in ArticleKind.values)
              if (kind != ArticleKind.tips)
                RepaintBoundary(child: _CommunitySection(kind: kind)),
          ],
        ),
      ),
    );
  }
}

/// Foto PB di puncak Beranda, memudar ke biru malam tempat tulisannya.
class _HeroPhoto extends StatelessWidget {
  const _HeroPhoto({required this.pb});

  final Pb? pb;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      fit: StackFit.expand,
      children: [
        switch (pb) {
          final pb? => PbCover(pb: pb, showLamps: false),
          null => const YbCourtScene(horizon: 0.3),
        },
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.2, 0.42, 0.56, 1],
              colors: [
                for (final a in const [0.95, 0.7, 0.13, 0.13, 1.0])
                  YbColors.night.withValues(alpha: a),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Hero Beranda: foto PB, kapan main lagi, siapa yang ikut, dan tombol
/// menjawabnya. Yang belum punya PB mendapat satu tombol ke tab Cari PB.
class _HomeHero extends ConsumerWidget {
  const _HomeHero({required this.name, required this.member});

  final String name;
  final bool member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    final next = ref.watch(upcomingTicketsProvider).firstOrNull;
    final pbs = ref.watch(pbListProvider).value ?? const <Pb>[];
    final memberships = ref.watch(membershipProvider);
    Pb? mine() =>
        pbs.where((p) => memberships.any((m) => m.pbId == p.id)).firstOrNull;
    final photo =
        next?.pb ??
        mine() ??
        pbs.where((p) => p.photoPaths.isNotEmpty).firstOrNull;

    // Di layar kecil hurufnya mengecil, supaya tetap dua baris dan tidak ada
    // kata yang patah.
    final title = YbText.hero(size: 44, color: YbColors.onNight, height: 1.02);
    Widget lines(String first, String second) => LayoutBuilder(
      builder: (context, box) => Text(
        '$first\n$second',
        style: title.copyWith(
          fontSize: ybFitSize(
            context,
            [first, second],
            title,
            box.maxWidth,
            min: 26,
          ),
        ),
        textScaler: TextScaler.noScaling,
      ),
    );

    // Selama PB-ku belum diketahui, jangan menyebut belum punya PB.
    final known = ref.watch(membershipLoadProvider) == MembershipLoad.ready;
    final soft = YbText.body(color: const Color(0xFFB9C8D6));

    Widget when(SessionEvent e) {
      final days = _dateOnly(e.start).difference(_dateOnly(now)).inDays;
      final day = dayNames[e.start.weekday]!;
      return switch (days) {
        <= 0 => lines('Hari ini kita', 'main, $name!'),
        1 => lines('Besok kita', 'main, $name!'),
        < 7 => lines('$day kita', 'main, $name!'),
        _ => lines('Main lagi', '$day depan'),
      };
    }

    final search = FilledButton.icon(
      // Tur member menyorot tab, bukan tombol ini.
      key: member ? null : TourKeys.homeSearch,
      onPressed: () => context.go('/cari'),
      icon: const Icon(Icons.search_rounded, size: 20),
      label: Text(member ? 'Cari PB lain' : 'Cari PB'),
    );

    final body = switch ((member, next)) {
      (true, final next?) => [
        Semantics(header: true, child: when(next.event)),
        const SizedBox(height: 14),
        _HeroWhen(entry: next),
        const SizedBox(height: 14),
        SessionReply(
          key: ValueKey('${next.pb.id}|${next.event.id}'),
          entry: next,
        ),
      ],
      (true, null) => [
        Semantics(header: true, child: lines('Minggu ini', 'belum ada main')),
        const SizedBox(height: 10),
        Text(
          memberships.length == 1 && mine() != null
              ? '${mine()!.name} belum membuat jadwal baru.'
              : 'PB-mu belum membuat jadwal baru.',
          style: soft,
        ),
        const SizedBox(height: 16),
        search,
      ],
      (false, _) => [
        Semantics(
          header: true,
          child: known
              ? lines('Yuk cari PB', 'pertamamu')
              : lines('Yuk main', 'badminton'),
        ),
        const SizedBox(height: 10),
        Text(
          known
              ? 'Halo, $name. Ini PB yang main di dekatmu.'
              : 'Jadwalmu muncul setelah data PB termuat.',
          style: soft,
        ),
        const SizedBox(height: 16),
        search,
      ],
    };

    return YbArcHero(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: -MediaQuery.paddingOf(context).top,
            height: 330,
            child: _HeroPhoto(pb: photo),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          child: YbLogo(size: 38, onDark: true),
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    _PlayerBell(),
                  ],
                ),
                const SizedBox(height: 128),
                ...body,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Jam mulai yang besar, tanggal lengkapnya, dan di PB mana.
class _HeroWhen extends StatelessWidget {
  const _HeroWhen({required this.entry});

  final TicketEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry.event;
    final stacked = ybStacked(context);
    final clock = Semantics(
      label: 'Jam ${e.timeRange}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          e.timeRange.split('–').first,
          textScaler: TextScaler.noScaling,
          style: YbText.score(size: 74, color: YbColors.onNight),
        ),
      ),
    );
    final text = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          formatFullDate(e.start),
          textAlign: stacked ? null : TextAlign.right,
          style: YbText.body(weight: FontWeight.w600, color: YbColors.onNight),
        ),
        Text(
          '${entry.pb.name}, ${e.venue}',
          textAlign: stacked ? null : TextAlign.right,
          style: YbText.body(size: 13, color: const Color(0xFFB9C8D6)),
        ),
      ],
    );
    return InkWell(
      onTap: () => context.push('/pb-ku/${entry.pb.id}'),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [clock, text],
            )
          : LayoutBuilder(
              builder: (context, box) => Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Jamnya mengecil kalau layarnya sempit, supaya tanggalnya
                  // tetap kebagian tempat.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
                    child: clock,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: text,
                    ),
                  ),
                ],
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

/// Kalender tujuh hari mulai hari ini. Hari yang ada sesinya terisi gelap;
/// mengetuk hari menampilkan sesinya di bawah. Sesi [next] sudah tampil besar
/// di atas, jadi bawaannya sesi sesudahnya.
class _WeekSchedule extends ConsumerStatefulWidget {
  const _WeekSchedule({required this.next});

  final TicketEntry next;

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
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(start.year, start.month, start.day + i),
    ];
    List<TicketEntry> on(DateTime day) =>
        tickets.where((t) => _sameDay(t.event.start, day)).toList();

    final several = ref.watch(membershipProvider).length > 1;
    final picked = _picked;
    final shown = picked == null
        ? tickets.skip(1).take(1).toList()
        : on(picked);

    return YbFresh(
      on: picked ?? start,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final (i, day) in days.indexed)
                  Expanded(
                    child: _DayCell(
                      day: day,
                      today: i == 0,
                      count: on(day).length,
                      selected: picked != null && _sameDay(day, picked),
                      onTap: () => setState(() => _picked = day),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final t in shown)
                  YbFreshRow(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: _SessionRow(entry: t, showPb: several),
                    ),
                  ),
                if (picked != null && shown.isEmpty)
                  YbFreshRow(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: EmptyDayCard(
                        date: picked,
                        onTap: () {
                          // Saringan lama dibuang supaya hasilnya tidak kosong
                          // tanpa sebab yang jelas.
                          ref
                              .read(filterProvider.notifier)
                              .set(PbFilter(weekday: picked.weekday));
                          context.go('/cari');
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu sesi di bawah kalender: kapan, lalu jawabannya atau tombol menjawab.
class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.entry, required this.showPb});

  final TicketEntry entry;

  /// Nama PB-nya hanya perlu kalau ikut lebih dari satu.
  final bool showPb;

  @override
  Widget build(BuildContext context) {
    final e = entry.event;
    void open() => context.push('/pb-ku/${entry.pb.id}');
    final answer = switch (e.rsvps[entry.membership.memberId]) {
      Rsvp.ikut => 'Kamu ikut',
      Rsvp.tidak => 'Tidak ikut',
      Rsvp.tunggu => 'Daftar tunggu',
      null => null,
    };
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${dayNames[e.start.weekday]}, ${e.title.toLowerCase()}',
          style: YbText.body(weight: FontWeight.w600),
        ),
        Text(
          '${formatLongDate(e.start)}, ${e.timeRange}',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        if (showPb)
          Text(
            entry.pb.name,
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
      ],
    );
    final Widget end = answer == null
        ? OutlinedButton(
            style: YbButtons.small,
            onPressed: open,
            child: const Text('Jawab'),
          )
        : Text(
            answer,
            style: YbText.body(
              size: 14,
              weight: FontWeight.w600,
              color: answer == 'Kamu ikut' ? YbColors.success : YbColors.muted,
            ),
          );
    return InkWell(
      onTap: open,
      child: Row(
        children: [
          Expanded(child: text),
          const SizedBox(width: 12),
          end,
        ],
      ),
    );
  }
}

/// Satu hari di kalender: nama hari dan tanggalnya, terisi gelap kalau ada
/// sesi.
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
    final busy = count > 0;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$name ${day.day}, ${count == 0 ? 'tidak ada sesi' : '$count sesi'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 30,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dayShort[day.weekday]!,
                  style: YbText.body(
                    size: 12,
                    weight: today ? FontWeight.w600 : FontWeight.w400,
                    color: today ? YbColors.ink : YbColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              AnimatedContainer(
                duration: YbMotion.of(
                  context,
                  const Duration(milliseconds: 160),
                ),
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: busy ? YbBrand.chipNight : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: selected
                      ? Border.all(
                          color: busy ? YbColors.accent : YbColors.ink,
                          width: 2,
                        )
                      : today
                      ? Border.all(color: YbColors.primary, width: 1.5)
                      : null,
                ),
                child: Text(
                  '${day.day}',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(
                    size: 21,
                    color: busy ? YbColors.accent : YbColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PB-ku, satu baris per PB. Lebih dari dua diringkas jadi satu.
class _MyPbs extends ConsumerWidget {
  const _MyPbs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = {for (final m in ref.watch(membershipProvider)) m.pbId};
    final mine = (ref.watch(pbListProvider).value ?? const <Pb>[])
        .where((p) => ids.contains(p.id))
        .toList();
    if (mine.isEmpty) return const SizedBox.shrink();
    final several = mine.length > 2;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: YbGroup(
        children: [
          if (several)
            YbListRow(
              icon: Icons.groups_outlined,
              title: 'PB-ku',
              subtitle: 'Jadwal dan iuran di ${mine.length} PB',
              onTap: () => context.push('/pb-ku'),
            )
          else
            for (final pb in mine)
              YbListRow(
                leading: PbAvatar(name: pb.name, pb: pb),
                title: pb.name,
                subtitle: 'Semua jadwal dan iuranku',
                onTap: () => context.push('/pb-ku/${pb.id}'),
              ),
        ],
      ),
    );
  }
}

/// "PB yang cocok buatmu": yang levelnya atau harinya cocok dulu, tanpa PB
/// yang sudah diikuti.
class _SuitedSection extends ConsumerWidget {
  const _SuitedSection({this.top = 28});

  final double top;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final from = ref.watch(playerLocationProvider);
    final joined = {for (final m in ref.watch(membershipProvider)) m.pbId};
    final list = [
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        // PB tanpa jadwal belum bisa ditawarkan: belum ada hari mainnya.
        if (!joined.contains(pb.id) && !pb.isFull && pb.sessions.isNotEmpty)
          (pb, prefs.scoreFor(pb), from?.kmToPb(pb) ?? double.infinity),
    ]..sort((a, b) => a.$2 != b.$2 ? b.$2 - a.$2 : a.$3.compareTo(b.$3));
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: YbSectionTitle(
              prefs.level == null && prefs.weekdays.isEmpty
                  ? 'PB di dekatmu'
                  : 'PB yang cocok buatmu',
              action: 'Lihat semua',
              onAction: () => context.go('/cari'),
            ),
          ),
          const SizedBox(height: 10),
          _PbRow([for (final e in list.take(6)) e.$1]),
        ],
      ),
    );
  }
}

/// Kartu PB yang digeser ke samping, sama tinggi.
class _PbRow extends StatelessWidget {
  const _PbRow(this.pbs);

  final List<Pb> pbs;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, pb) in pbs.indexed) ...[
            if (i > 0) const SizedBox(width: 14),
            PbTallCard(pb: pb),
          ],
        ],
      ),
    ),
  );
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
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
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

/// Pita iuran yang belum lunas di semua PB-ku, tepat di bawah hero. Tidak
/// tampil kalau semua sudah lunas. Warnanya mengikuti iuran yang paling lama
/// lewat batas bayar.
class _DueBand extends ConsumerWidget {
  const _DueBand();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(membershipProvider);
    final unpaid = [
      for (final m in memberships)
        for (final d in m.unpaidDues()) (m, d.$2),
    ];
    if (unpaid.isEmpty) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final waiting = unpaid.every((d) => d.$2.awaitingCheck);
    final owed = waiting
        ? unpaid
        : unpaid.where((d) => !d.$2.awaitingCheck).toList();
    final total = owed.fold(0, (sum, d) => sum + d.$2.remaining);
    final deadlines = [for (final m in memberships) ...m.deadlines()];
    final late = longestLate(deadlines, now);
    final stage = DueStage.of(late);
    final note = waiting
        ? 'Menunggu dicek pengurus'
        : late != null
        ? owed.length == 1 && late > 0
              ? 'Iuran ${lateText(late)}'
              : lateTitle(late, several: owed.length > 1)
        : deadlines.isEmpty
        ? 'Iuran belum dibayar'
        : 'Bayar sebelum ${deadlines.reduce((a, b) => b.lateFrom.isBefore(a.lateFrom) ? b : a).label}';
    final pbs = {for (final d in owed) d.$1.pbId};
    void open() =>
        context.push(pbs.length == 1 ? '/pb-ku/${pbs.first}' : '/riwayat');
    final fill = waiting ? YbPalette.light.primarySoft : stage.fill;
    final ink = waiting ? YbColors.onAccent : stage.ink;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: YbRollingText(
            formatRupiah(total),
            style: YbText.score(size: 28, color: ink),
          ),
        ),
        Text(
          owed.length > 1 ? '$note · ${owed.length} sesi' : note,
          style: YbText.body(size: 13, weight: FontWeight.w600, color: ink),
        ),
      ],
    );
    return Semantics(
      container: true,
      child: Material(
        color: fill,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: 12),
                FilledButton(
                  style: YbButtons.night.merge(YbButtons.small),
                  onPressed: open,
                  child: Text(waiting ? 'Lihat' : 'Bayar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiga langkah untuk pemain yang belum punya PB, tersambung garis putus-putus.
class _GettingStarted extends ConsumerWidget {
  const _GettingStarted();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider) == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 20),
        child: _GuestStart(),
      );
    }
    final done = _startStepsDone(ref);
    final steps = [
      (
        done: done[0],
        title: 'Atur preferensi main',
        hint: 'Level, lokasi, dan hari main.',
        action: 'Mulai',
        onTap: () => context.push('/preferensi/ubah'),
      ),
      (
        done: done[1],
        title: 'Simpan PB yang cocok',
        hint: 'Tekan bintang di halaman PB.',
        action: 'Cari',
        onTap: () => context.go('/cari'),
      ),
      (
        done: done[2],
        title: 'Minta gabung',
        hint: 'Dari halaman PB.',
        action: 'Lihat',
        onTap: () => context.push('/tersimpan'),
      ),
    ];
    final doneCount = steps.where((s) => s.done).length;
    final current = steps.indexWhere((s) => !s.done);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Langkah memulai',
                        style: YbText.display(size: 18),
                      ),
                    ),
                    Text(
                      '$doneCount dari ${steps.length} selesai',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ),
            const ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.only(right: 10),
                child: Mascot(
                  pose: MascotPose.tunjukBawah,
                  height: 112,
                  flip: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final (i, s) in steps.indexed) ...[
          if (i > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: CustomPaint(
                size: const Size(_StepMark.size, 30),
                painter: _StepPath(YbBrand.step, mirrored: i.isEven),
              ),
            ),
          _StepRow(
            number: i + 1,
            title: s.title,
            hint: s.done ? 'Sudah' : s.hint,
            done: s.done,
            action: i == current ? s.action : null,
            onTap: s.onTap,
          ),
        ],
      ],
    );
  }
}

/// Satu langkah memulai. [action] hanya ada di langkah yang sekarang.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.hint,
    required this.done,
    required this.action,
    required this.onTap,
  });

  final int number;
  final String title;
  final String hint;
  final bool done;
  final String? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final button = action == null
        ? null
        : FilledButton(
            style: YbButtons.blue.merge(YbButtons.small),
            onPressed: onTap,
            child: Text(action!),
          );
    // Huruf besar: tombolnya turun ke bawah judul, supaya kata tidak patah.
    final below = ybNarrow(context);
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          _StepMark(number: number, done: done, current: action != null),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: YbText.display(size: 17, height: 1.2)),
                const SizedBox(height: 2),
                Text(hint, style: YbText.body(size: 13, color: YbColors.muted)),
                if (below && button != null) ...[
                  const SizedBox(height: 8),
                  button,
                ],
              ],
            ),
          ),
          if (!below && button != null) ...[const SizedBox(width: 10), button],
        ],
      ),
    );
  }
}

/// Garis titik-titik berkelok yang menyambung dua langkah.
class _StepPath extends CustomPainter {
  const _StepPath(this.color, {required this.mirrored});

  final Color color;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final bend = mirrored ? 12.0 : -12.0;
    final line = Path()
      ..moveTo(x, 4)
      ..cubicTo(
        x + bend,
        size.height * 0.4,
        x - bend,
        size.height * 0.6,
        x,
        size.height - 4,
      );
    final paint = Paint()..color = color;
    for (final part in line.computeMetrics()) {
      for (var at = 0.0; at <= part.length; at += 7) {
        final spot = part.getTangentForOffset(at);
        if (spot != null) canvas.drawCircle(spot.position, 1.5, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StepPath old) =>
      old.color != color || old.mirrored != mirrored;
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

/// Nomor langkah: gelap untuk yang sekarang, centang limau kalau sudah.
class _StepMark extends StatelessWidget {
  const _StepMark({
    required this.number,
    required this.done,
    required this.current,
  });

  final int number;
  final bool done;
  final bool current;

  static const size = 62.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: done ? 'Langkah $number selesai' : 'Langkah $number',
    excludeSemantics: true,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? YbColors.accent
            : current
            ? YbBrand.chipNight
            : Colors.transparent,
        border: done || current
            ? null
            : Border.all(color: YbBrand.step, width: 2),
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 32, color: YbColors.onAccent)
          : Text(
              '$number',
              // Lingkarannya tidak ikut membesar.
              textScaler: TextScaler.noScaling,
              style: YbText.score(
                size: 42,
                color: current ? YbColors.accent : YbBrand.step,
              ),
            ),
    ),
  );
}

/// Status permintaan gabung yang sudah dikirim, kalau ada.
class _JoinRequestsSection extends ConsumerWidget {
  const _JoinRequestsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final joins = ref.watch(myJoinsProvider);
    if (joins.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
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
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: YbSectionTitle(
              'PB tersimpan',
              action: 'Semua',
              onAction: () => context.push('/tersimpan'),
            ),
          ),
          const SizedBox(height: 8),
          _PbRow(saved),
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

/// Lonceng di kanan atas Beranda menuju Notifikasi.
class _PlayerBell extends ConsumerWidget {
  const _PlayerBell();

  @override
  Widget build(BuildContext context, WidgetRef ref) => NoticeBell(
    count: ref.watch(playerNoticesProvider).where((n) => n.needsAction).length,
    onPressed: () async {
      if (!await requireLogin(context, 'melihat notifikasi')) return;
      if (context.mounted) context.push('/notifikasi');
    },
  );
}
