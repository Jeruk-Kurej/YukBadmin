import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/tours.dart';
import '../../core/widgets/tour.dart' show TourBanner;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../account/state/notices.dart';
import '../club/data/club_models.dart';
import '../club/pages/session_ticket.dart';
import '../club/state/club_providers.dart';
import '../competition/widgets/competition_card.dart';
import '../content/data/content_models.dart';
import '../content/state/content_providers.dart';
import '../content/widgets/article_card.dart';
import '../manage/data/manage_models.dart' show SessionEvent, monthNames;
import '../manage/state/manage_providers.dart' show manageProvider, nowProvider;
import '../pb/data/pb_models.dart';
import '../pb/pages/pb_card.dart';
import '../pb/pages/saved_page.dart' show JoinStageTag;
import '../pb/state/my_joins.dart';
import '../pb/state/providers.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// P3 Beranda: ringkasan pribadi, bukan salinan Cari PB.
///
/// Member melihat jadwal hari ini, kalender mini satu minggu, pintasan ke
/// tiap PB-ku, dan iuran yang belum dibayar. Yang belum punya PB melihat
/// langkah memulai, status permintaan gabung, dan PB yang disimpan.
/// Pengurus juga melihat ringkasan kas PB-nya.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    final isMember = ref.watch(membershipProvider).isNotEmpty;
    final tourSeen = ref.watch(playerTourSeenProvider);
    final hasPb = ref.watch(manageProvider.select((s) => s.hasPb));
    final pbs = ref.watch(pbListProvider);

    const gap = SizedBox(height: 24);
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );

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
            if (!tourSeen) ...[
              const SizedBox(height: 16),
              pad(
                TourBanner(
                  title: 'Baru di YukBadmin?',
                  message:
                      'Ikuti tur singkat: cari PB, saring, dan cara gabung.',
                  onStart: () => startPlayerTour(context, ref),
                  onClose: () =>
                      ref.read(playerTourSeenProvider.notifier).markSeen(),
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (pbs.hasError && !pbs.hasValue) ...[
              pad(
                const YbEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Data PB gagal dimuat',
                  message:
                      'Periksa koneksi internet, lalu buka lagi aplikasinya.',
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
              const _WeekSchedule(),
              gap,
              pad(const _MyPbSection()),
              gap,
              pad(const _MyDuesSection()),
            ] else ...[
              pad(const _GettingStarted()),
              const _JoinRequestsSection(),
              const _SavedSection(),
            ],
            if (hasPb) ...[gap, pad(const _ClubCashSection())],
            // Konten komunitas setelah bagian pribadi. Seksi kosong tidak
            // tampil (jaraknya ikut di dalam seksi).
            const CompetitionSection(),
            for (final kind in ArticleKind.values)
              _CommunitySection(kind: kind),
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

    final title = YbText.hero(size: 34, color: YbColors.onNight);
    final lime = title.copyWith(color: YbColors.accent);

    final (TextSpan headline, String detail) = switch (member) {
      false => (
        TextSpan(
          children: [
            const TextSpan(text: 'Yuk cari PB\n'),
            TextSpan(text: 'pertamamu.', style: lime),
          ],
        ),
        'Ikuti langkah di bawah, mulai dari mencari PB di areamu.',
      ),
      true when today.isNotEmpty => (
        TextSpan(
          children: [
            const TextSpan(text: 'Hari ini\n'),
            TextSpan(text: 'waktunya main.', style: lime),
          ],
        ),
        [
          for (final t in today)
            '${t.pb.name}, ${t.event.timeRange} di ${t.event.venue}',
        ].join('\n'),
      ),
      true => (
        TextSpan(
          children: [
            const TextSpan(text: 'Hari ini\n'),
            TextSpan(text: 'tidak ada sesi.', style: lime),
          ],
        ),
        next == null
            ? 'Belum ada sesi terjadwal di PB-mu.'
            : 'Sesi berikutnya ${dayNames[next.event.start.weekday]} '
                  '${next.event.timeRange}, ${next.pb.name}.',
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
          const SizedBox(height: 14),
          Text(
            'Halo, $name',
            style: YbText.body(
              size: 15,
              weight: FontWeight.w500,
              color: YbColors.onNight.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 4),
          Semantics(header: true, child: Text.rich(headline, style: title)),
          const SizedBox(height: 8),
          Text(
            detail,
            style: YbText.body(
              size: 14,
              color: YbColors.onNight.withValues(alpha: 0.85),
            ),
          ),
          if (!member) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              key: TourKeys.homeSearch,
              style: FilledButton.styleFrom(
                backgroundColor: YbColors.accent,
                foregroundColor: YbColors.onAccent,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                textStyle: YbText.body(size: 16, weight: FontWeight.w700),
              ),
              onPressed: () => context.go('/cari'),
              icon: const Icon(Icons.search, size: 20),
              label: const Text('Cari PB'),
            ),
          ],
          const SizedBox(height: 40),
        ],
      ),
    );
  }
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
    final afterWeek = days.last.add(const Duration(days: 1));
    final later = tickets
        .where((t) => !t.event.start.isBefore(afterWeek))
        .firstOrNull;
    final emptyWeek = days.every((d) => on(d).isEmpty);

    final emptyText = tickets.isEmpty
        ? 'Belum ada sesi terjadwal di PB-mu.'
        : emptyWeek && later != null
        ? 'Tidak ada sesi minggu ini. Sesi berikutnya '
              '${dayNames[later.event.start.weekday]} '
              '${later.event.start.day}/${later.event.start.month}.'
        : 'Tidak ada sesi di hari ${dayNames[selected.weekday]}.';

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

    // Tiket jadi sorotan utama; deretan hari yang ringkas di bawahnya
    // untuk melihat hari lain minggu ini.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: YbCard(
              child: Row(
                children: [
                  Icon(Icons.event_available_outlined, color: YbColors.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      emptyText,
                      style: YbText.body(color: YbColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final (i, t) in shown.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SessionTicket(entry: t, large: true),
            ),
          ],
        const SizedBox(height: 14),
        strip,
      ],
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
                duration: const Duration(milliseconds: 160),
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

/// Pintasan ke tiap PB-ku. Jadwal, iuran, dan anggota ada di halamannya.
class _MyPbSection extends ConsumerWidget {
  const _MyPbSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(membershipProvider);
    final pbs = ref.watch(pbListProvider).value ?? const <Pb>[];
    final now = ref.watch(nowProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('PB-ku'),
        const SizedBox(height: 8),
        YbGroup(
          children: [
            for (final m in memberships)
              if (pbs.where((p) => p.id == m.pbId).firstOrNull case final pb?)
                YbListRow(
                  icon: Icons.groups_outlined,
                  title: pb.name,
                  subtitle: _summary(m, now),
                  onTap: () => context.push('/pb-ku/${m.pbId}'),
                ),
            YbListRow(
              key: TourKeys.homeSearch,
              icon: Icons.search,
              title: 'Cari PB lain',
              subtitle: 'Buka tab Cari PB',
              onTap: () => context.go('/cari'),
            ),
          ],
        ),
      ],
    );
  }

  static String _summary(Membership m, DateTime now) {
    final next = m.upcoming(now).firstOrNull;
    final unanswered = m.unansweredCount(now);
    return [
      next == null
          ? 'Belum ada sesi terjadwal'
          : 'Berikutnya ${next.shortLabel}',
      if (unanswered > 0) '$unanswered sesi belum dijawab',
    ].join(' · ');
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
    final message =
        'Kamu telah tergabung dalam ${event.title} hari $day. Ada yang batal, '
        'jadi kamu otomatis masuk dari daftar tunggu.';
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
                  child: Text(
                    message,
                    style: YbText.body(size: 14, weight: FontWeight.w500),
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

/// Iuranku: total iuran yang belum lunas di semua PB-ku.
class _MyDuesSection extends ConsumerWidget {
  const _MyDuesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(membershipProvider);
    final unpaid = [for (final m in memberships) ...m.unpaidDues()];
    final total = unpaid.fold(0, (sum, d) => sum + d.$2.amount);
    final checking = unpaid.where((d) => d.$2.awaitingCheck).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSectionTitle(
          'Iuranku',
          action: 'Riwayat',
          onAction: () => context.push('/riwayat'),
        ),
        const SizedBox(height: 8),
        YbGroup(
          children: [
            if (unpaid.isEmpty)
              const YbListRow(
                icon: Icons.check_circle_outline,
                iconTone: YbTagTone.success,
                title: 'Semua iuran lunas',
                subtitle: 'Tagihan baru muncul di sini setelah kamu ikut sesi.',
              )
            else
              YbListRow(
                icon: Icons.receipt_long_outlined,
                iconTone: YbTagTone.warning,
                title: '${formatRupiah(total)} belum lunas',
                subtitle: [
                  '${unpaid.length} sesi',
                  if (checking > 0) '$checking bukti menunggu dicek',
                ].join(' · '),
                onTap: () => context.push('/riwayat'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Kas PB-mu: ringkasan iuran PB yang diurus pengguna.
class _ClubCashSection extends ConsumerWidget {
  const _ClubCashSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manage = ref.watch(manageProvider);
    final pb = manage.pb!;
    final collected = manage.events.fold(0, (s, e) => s + e.collected);
    final outstanding = manage.events.fold(0, (s, e) => s + e.outstanding);
    final percent = manage.paidPercent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Kas PB-mu'),
        const SizedBox(height: 8),
        YbGroup(
          children: [
            YbListRow(
              icon: Icons.account_balance_wallet_outlined,
              title: pb.name,
              subtitle: percent == null
                  ? 'Belum ada iuran tercatat.'
                  : 'Terkumpul ${formatRupiah(collected)} · '
                        'belum dibayar ${formatRupiah(outstanding)}',
              trailing: percent == null
                  ? null
                  : Text(
                      '$percent% lunas',
                      style: YbText.body(
                        size: 13,
                        weight: FontWeight.w700,
                        color: YbColors.primary,
                      ),
                    ),
              chevron: true,
              onTap: () => context.go('/kelola/iuran'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Tiga langkah untuk pemain yang belum punya PB.
class _GettingStarted extends ConsumerWidget {
  const _GettingStarted();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final saved = ref.watch(savedProvider);
    final joins = ref.watch(myJoinsProvider);
    final steps = [
      (
        done: prefs.level != null || prefs.weekdays.isNotEmpty,
        title: 'Atur preferensi main',
        hint: 'Level, area, dan hari main membantu mencari PB yang cocok.',
        onTap: () => context.push('/preferensi/ubah'),
      ),
      (
        done: saved.isNotEmpty,
        title: 'Simpan PB yang cocok',
        hint: 'Tekan ikon simpan di halaman PB supaya mudah dibandingkan.',
        onTap: () => context.go('/cari'),
      ),
      (
        done: joins.isNotEmpty,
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
                onTap: s.onTap,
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
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: done ? YbColors.primary : YbColors.bg,
          shape: BoxShape.circle,
        ),
        child: done
            ? Icon(Icons.check_rounded, size: 18, color: YbColors.onPrimary)
            : Text('$number', style: YbText.body(weight: FontWeight.w700)),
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
                      : Icons.chat_bubble_outline,
                  title: j.pb.name,
                  subtitle: j.source == JoinSource.app
                      ? 'Permintaan di app'
                      : 'Lewat WhatsApp',
                  trailing: JoinStageTag(progress: j),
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
        onPressed: () => context.push('/notifikasi'),
      ),
    );
  }
}
