import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybBackIcon;
import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_art.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/data/manage_models.dart' show SessionEvent, formatLongDate;
import '../../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout, openWhatsApp;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/data/moderation.dart';
import '../../moderation/pages/admin_moderation.dart';
import '../../moderation/state/moderation_providers.dart';
import '../../payment/payment_log.dart';
import '../../pb/pages/pb_card.dart' show pbCoverShade;
import '../../pb/state/providers.dart';
import '../state/admin_pb_news.dart';
import '../state/admin_seen.dart';
import '../widgets/admin_widgets.dart';

enum _Group {
  cek('Perlu dicek'),
  aktif('Aktif'),
  nonaktif('Nonaktif');

  const _Group(this.label);
  final String label;

  bool has(AdminPb pb) => switch (this) {
    cek => pb.needsReview,
    aktif => !pb.suspended && pb.deleteAt == null,
    nonaktif => pb.suspended || pb.deleteAt != null,
  };
}

/// Tab PB mode Admin: laporan dan tinjau ulang yang menunggu, PB aktif beserta
/// yang baru berubah, lalu PB nonaktif.
class AdminPbsPage extends ConsumerStatefulWidget {
  const AdminPbsPage({super.key});

  @override
  ConsumerState<AdminPbsPage> createState() => _AdminPbsPageState();
}

class _AdminPbsPageState extends ConsumerState<AdminPbsPage> {
  final _search = TextEditingController();

  /// Null sampai dipilih sendiri: yang perlu dicek dulu, kalau ada.
  _Group? _picked;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _place(AdminPb pb) =>
      pb.district.isEmpty ? pb.venue : pb.district;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminPbsProvider);
    final now = ref.watch(nowProvider)();
    final seen = ref.watch(adminSeenProvider);
    final payments = ref.watch(paymentLogProvider).value ?? const [];
    final plus = {
      for (final pb in ref.watch(pbListProvider).value ?? const [])
        pb.id: pb.plusUntil,
    };
    final all = [...?async.value]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final news = {
      for (final p in all)
        if (_Group.aktif.has(p)) p.id: ?pbNews(p, payments, plus[p.id], now),
    };
    bool fresh(AdminPb p) => switch (news[p.id]) {
      final n? when n.isNews => isAdminNews(
        seen,
        AdminSeen.pb(p.id),
        n.at,
        now,
      ),
      _ => false,
    };
    final review = all.where((p) => p.needsReview).length;
    final group = _picked ?? (review > 0 ? _Group.cek : _Group.aktif);
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if (group.has(p) &&
            '${p.name} ${p.district} ${p.venue} ${p.managerName}'
                .toLowerCase()
                .contains(query))
          p,
    ];

    Widget section(
      String title,
      List<AdminPb> items,
      AdminRow Function(AdminPb) row, {
      String? note,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionTitle(title, note: note),
        YbPagedGroup(
          key: ValueKey((title, query)),
          items: items,
          itemBuilder: row,
        ),
      ],
    );

    void open(AdminPb p) => context.push('/admin/pb/${p.id}');

    final reported = shown.where((p) => p.reports.isNotEmpty).toList()
      ..sort((a, b) => b.reports.first.at.compareTo(a.reports.first.at));
    final appeals = shown.where((p) => p.moderation?.waiting ?? false).toList()
      ..sort((a, b) => _appealed(b).compareTo(_appealed(a)));
    final changed = shown.where((p) => news[p.id] != null).toList()
      ..sort((a, b) => _order(news[a.id]!, news[b.id]!));
    final quiet = shown.where((p) => news[p.id] == null).toList();
    final suspended = shown.where((p) => p.suspended).toList()
      ..sort((a, b) => _since(b).compareTo(_since(a)));
    final closing =
        shown.where((p) => !p.suspended && p.deleteAt != null).toList()
          ..sort((a, b) => a.deleteAt!.compareTo(b.deleteAt!));

    final sections = [
      if (group == _Group.cek) ...[
        if (reported.isNotEmpty)
          section(
            'Laporan pemain',
            reported,
            (p) => AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: _place(p),
              flag: AdminFlag.reported,
              status: '${p.reports.length} laporan baru',
              tone: YbTagTone.error,
              time: agoText(p.reports.first.at, now),
              onTap: () => open(p),
            ),
          ),
        if (appeals.isNotEmpty)
          section(
            'Minta ditinjau ulang',
            appeals,
            (p) => AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: '${_place(p)} · Nonaktif',
              flag: AdminFlag.appeal,
              status: 'Sudah diperbaiki',
              tone: YbTagTone.warning,
              time: agoText(_appealed(p), now),
              onTap: () => open(p),
            ),
          ),
      ],
      if (group == _Group.aktif) ...[
        if (changed.isNotEmpty)
          section('Ada yang berubah', note: '7 hari terakhir', changed, (p) {
            final n = news[p.id]!;
            return AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: _place(p),
              news: fresh(p),
              flag: n.isNews ? null : AdminFlag.ending,
              status: n.label(now),
              tone: switch (n.kind) {
                PbNewsKind.upgraded || PbNewsKind.renewed => YbTagTone.success,
                PbNewsKind.registered => YbTagTone.primarySoft,
                PbNewsKind.ending => YbTagTone.warning,
              },
              time: n.isNews ? agoText(n.at, now) : n.dateText(),
              onTap: () => open(p),
            );
          }),
        if (quiet.isNotEmpty)
          section(
            changed.isEmpty ? 'Semua PB' : 'Lainnya',
            quiet,
            (p) => AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: _place(p),
              time: '${p.members} member',
              onTap: () => open(p),
            ),
          ),
      ],
      if (group == _Group.nonaktif) ...[
        if (suspended.isNotEmpty)
          section('Dinonaktifkan admin', suspended, (p) {
            final waiting = p.moderation?.waiting ?? false;
            return AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: switch (p.moderation) {
                final m? => 'Sejak ${formatLongDate(m.at)}',
                null => _place(p),
              },
              flag: waiting ? AdminFlag.appeal : null,
              status: waiting ? 'Minta ditinjau ulang' : null,
              tone: YbTagTone.warning,
              time: waiting ? agoText(_appealed(p), now) : null,
              onTap: () => open(p),
            );
          }),
        if (closing.isNotEmpty)
          section(
            'Akan dihapus pemiliknya',
            closing,
            (p) => AdminRow(
              name: p.name,
              photoPath: p.logoPath,
              subtitle: _place(p),
              flag: AdminFlag.closing,
              status: formatLongDate(p.deleteAt!),
              tone: YbTagTone.error,
              time: inDaysText(p.deleteAt!, now),
              onTap: () => open(p),
            ),
          ),
      ],
    ];

    return YbNightLayout(
      header: YbNightHeader(
        title: 'PB',
        back: false,
        flush: true,
        bottom: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbNightSearch(
              controller: _search,
              hint: 'Cari PB atau tempat',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            YbNightSegmented<_Group>(
              options: [for (final g in _Group.values) (g, g.label)],
              badges: {_Group.cek: review},
              news: {if (all.any(fresh)) _Group.aktif},
              selected: group,
              onChanged: (g) => setState(() => _picked = g),
            ),
          ],
        ),
      ),
      body: loadFailed(async) && !async.hasValue
          ? YbOffline(
              title: 'PB gagal dimuat',
              onRetry: () => ref.invalidate(adminPbsProvider),
            )
          : async.hasValue && shown.isEmpty && query.isEmpty
          ? YbCourtEmpty(
              title: switch (group) {
                _Group.cek => 'Semua beres',
                _Group.aktif => 'Belum ada PB',
                _Group.nonaktif => 'Tidak ada PB nonaktif',
              },
              message: switch (group) {
                _Group.cek =>
                  'Laporan pemain dan permintaan tinjau ulang muncul di sini.',
                _Group.aktif => 'PB yang didaftarkan muncul di sini.',
                _Group.nonaktif => 'PB yang kamu nonaktifkan muncul di sini.',
              },
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, ybScrollBottom(context)),
              children: [
                if (!async.hasValue)
                  const YbListSkeleton(itemHeight: 88)
                else if (shown.isEmpty)
                  const YbEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Tidak ketemu',
                    message: 'Coba kata lain atau pindah kelompok.',
                  )
                else
                  for (final (i, s) in sections.indexed) ...[
                    if (i > 0) const SizedBox(height: 26),
                    s,
                  ],
              ],
            ),
    );
  }

  static DateTime _appealed(AdminPb p) =>
      p.moderation!.appealAt ?? p.moderation!.at;
  static DateTime _since(AdminPb p) => p.moderation?.at ?? DateTime(0);

  /// Yang baru terjadi dulu, lalu yang paling cepat habis.
  static int _order(PbEvent a, PbEvent b) => a.isNews != b.isNews
      ? (a.isNews ? -1 : 1)
      : a.isNews
      ? b.at.compareTo(a.at)
      : a.at.compareTo(b.at);
}

/// Satu PB untuk admin: keadaannya, laporan atau riwayatnya, lalu nonaktifkan
/// atau aktifkan.
class AdminPbDetailPage extends ConsumerStatefulWidget {
  const AdminPbDetailPage({super.key, required this.pbId});

  final String pbId;

  @override
  ConsumerState<AdminPbDetailPage> createState() => _AdminPbDetailPageState();
}

class _AdminPbDetailPageState extends ConsumerState<AdminPbDetailPage> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(adminSeenProvider.notifier).mark(AdminSeen.pb(widget.pbId));
      }
    });
  }

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _dismiss() async {
    setState(() => _busy = true);
    try {
      await ref.read(moderationDeskProvider).dismissReports(widget.pbId);
      if (mounted) _say('Laporan ditutup. PB tetap tampil.');
    } on RequestFailure catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chat(AdminPb pb) async {
    final ok = await openWhatsApp(
      pb.managerWhatsapp,
      'Halo ${pb.managerName}, kami dari tim YukBadmin mau bertanya soal '
      '${pb.name}.',
    );
    if (!ok && mounted) _say('WhatsApp tidak bisa dibuka di perangkat ini.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminPbsProvider);
    final pb = async.value?.where((p) => p.id == widget.pbId).firstOrNull;
    if (pb == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'PB'),
          body: loadFailed(async) && !async.hasValue
              ? YbOffline(
                  title: 'PB gagal dimuat',
                  onRetry: () => ref.invalidate(adminPbsProvider),
                )
              : async.hasValue
              ? const YbCourtEmpty(
                  title: 'PB tidak ditemukan',
                  message: 'Mungkin sudah dihapus pemiliknya.',
                )
              : const Center(child: YbLoading()),
        ),
      );
    }
    // Laporan menunggu jawaban, jadi tombolnya selalu terlihat.
    final answer = pb.reports.isNotEmpty && !pb.suspended;
    return Scaffold(
      body: YbCollapsingTitle(
        title: pb.name,
        back: true,
        darkTop: true,
        child: YbGlassBottomLayout(
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: [
                _Cover(pb: pb),
                ?_band(pb),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _content(pb),
                  ),
                ),
              ],
            ),
          ),
          bar: answer
              ? BottomActionBar(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : _dismiss,
                        child: const YbFitLabel('Tutup laporan, PB aman'),
                      ),
                    ),
                  ],
                )
              : null,
        ),
      ),
    );
  }

  DateTime? _plusUntil(AdminPb pb) =>
      ref.watch(pbByIdProvider(pb.id)).value?.plusUntil;

  /// Hal terpenting soal PB ini sekarang.
  Widget? _band(AdminPb pb) {
    final now = ref.watch(nowProvider)();
    if (pb.suspended) return null;
    if (pb.reports.isNotEmpty) {
      return AdminBand(
        icon: Icons.outlined_flag_rounded,
        title: '${pb.reports.length} laporan baru',
        subtitle: 'Cek isinya, lalu pilih tindakan di bawah',
        tone: YbTagTone.error,
      );
    }
    if (pb.deleteAt case final at?) {
      return AdminBand(
        icon: Icons.delete_outline_rounded,
        title: 'Akan dihapus pemiliknya',
        subtitle: '${formatLongDate(at)} · ${inDaysText(at, now)}',
        tone: YbTagTone.error,
      );
    }
    final until = _plusUntil(pb);
    final news = pbNews(
      pb,
      ref.watch(paymentLogProvider).value ?? const [],
      until,
      now,
    );
    if (news == null) return null;
    return AdminBand(
      icon: switch (news.kind) {
        PbNewsKind.ending => Icons.schedule_rounded,
        PbNewsKind.registered => Icons.add_rounded,
        _ => Icons.check_rounded,
      },
      title: news.title(now),
      subtitle: switch (news.kind) {
        PbNewsKind.ending => 'Sampai ${formatLongDate(news.at)}',
        PbNewsKind.registered => 'Baru, ${_when(news.at, now)}',
        _ => [
          _sentence(_when(news.at, now)),
          if (until != null) 'sampai ${formatLongDate(until)}',
        ].join(' · '),
      },
      tone: switch (news.kind) {
        PbNewsKind.ending => YbTagTone.warning,
        PbNewsKind.registered => YbTagTone.primarySoft,
        _ => YbTagTone.success,
      },
    );
  }

  /// "hari ini, 11.20" atau tanggalnya.
  static String _when(DateTime at, DateTime now) =>
      switch (calendarDays(at, now)) {
        0 => 'hari ini, ${SessionEvent.hmOf(at)}',
        1 => 'kemarin, ${SessionEvent.hmOf(at)}',
        _ => formatLongDate(at),
      };

  static String _sentence(String s) => s[0].toUpperCase() + s.substring(1);

  Widget _moderation(AdminPb pb) => AdminModerationCard(
    target: ModerationTarget.pb,
    id: pb.id,
    name: pb.name,
    suspended: pb.suspended,
  );

  Widget _chatButton(AdminPb pb, {bool icon = false}) => icon
      ? FilledButton.icon(
          style: YbButtons.blue,
          onPressed: () => _chat(pb),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
          label: const YbFitLabel('Chat pengurus'),
        )
      : FilledButton(
          style: YbButtons.blue,
          onPressed: () => _chat(pb),
          child: const YbFitLabel('Chat pengurus'),
        );

  List<Widget> _content(AdminPb pb) {
    final now = ref.watch(nowProvider)();
    final history = pbHistory(
      pb,
      ref.watch(paymentLogProvider).value ?? const [],
    );
    final reports = pb.reports;
    final view = OutlinedButton(
      onPressed: () => context.push('/pb/${pb.id}'),
      child: const YbFitLabel('Lihat halaman PB'),
    );
    final chat = pb.managerWhatsapp.isNotEmpty;
    return [
      if (pb.suspended) ...[
        const SizedBox(height: 12),
        _moderation(pb),
        const SizedBox(height: 12),
      ],
      if (reports.isNotEmpty) ...[
        YbPagedGroup(
          flat: true,
          items: reports,
          itemBuilder: (r) => AdminEvent(
            color: YbBrand.dueVeryLate,
            title: r.reason.label,
            note: switch (r.note) {
              final n? => '“$n”',
              null => null,
            },
            time: agoText(r.at, now),
          ),
        ),
        if (pb.suspended) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _busy ? null : _dismiss,
            child: const Text('Tutup laporan'),
          ),
        ],
        const SizedBox(height: 22),
        const YbSectionTitle('Data PB'),
      ],
      YbFacts([
        (
          label: 'Tempat',
          value: [
            pb.venue,
            // Nama gedungnya sering sudah menyebut kecamatannya.
            for (final t in {pb.district, pb.area})
              if (t.isNotEmpty && !pb.venue.contains(t)) t,
          ].join(', '),
          action: null,
        ),
        (label: 'Member', value: '${pb.members}', action: null),
        (label: 'Pengurus', value: pb.managerName, action: null),
      ]),
      const SizedBox(height: 14),
      if (reports.isEmpty)
        chat ? YbButtonRow([view, _chatButton(pb)]) : view
      else ...[
        if (chat) _chatButton(pb, icon: true),
        Center(
          child: TextButton(
            onPressed: () => context.push('/pb/${pb.id}'),
            child: const Text('Lihat halaman PB'),
          ),
        ),
      ],
      if (reports.isEmpty && history.isNotEmpty) ...[
        const SizedBox(height: 26),
        const YbSectionTitle('Riwayat'),
        YbPagedGroup(
          flat: true,
          items: history,
          itemBuilder: (e) => AdminEvent(
            color: e.payment == null ? YbColors.control : YbColors.success,
            title: e.title(now),
            note: switch (e.payment) {
              final p? => '${plusLength(p.kind)}, ${formatRupiah(p.amount)}',
              null => 'Oleh ${pb.managerName}',
            },
            time: calendarDays(e.at, now) == 0
                ? 'Hari ini'
                : formatLongDate(e.at),
          ),
        ),
      ],
      if (!pb.suspended) ...[const SizedBox(height: 12), _moderation(pb)],
    ];
  }
}

/// Sampul PB dengan nama besar di atasnya.
class _Cover extends ConsumerWidget {
  const _Cover({required this.pb});

  final AdminPb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // PB yang dinonaktifkan tidak ada di daftar pemain.
    final full = ref.watch(pbByIdProvider(pb.id)).value;
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 132 + (ybWithText(context, 40) - 40),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: full == null
                ? CourtArt(
                    seed: pb.id.codeUnits.fold<int>(0, (a, b) => a + b),
                    showLamps: false,
                  )
                : PbCover(pb: full, showLamps: false),
          ),
          DecoratedBox(decoration: pbCoverShade()),
          Positioned(
            left: 20,
            top: top + 8,
            child: YbNightIconButton(
              icon: ybBackIcon,
              tooltip: 'Kembali',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 12,
            child: Semantics(
              header: true,
              child: YbFitText(
                pb.name,
                style: YbText.score(size: 40, color: Colors.white),
                minSize: 24,
                maxLines: 2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
