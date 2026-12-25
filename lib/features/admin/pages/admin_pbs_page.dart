import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatLongDate, initialsOf;
import '../../manage/pages/manage_widgets.dart' show openWhatsApp;
import '../../moderation/data/moderation.dart';
import '../../moderation/pages/admin_moderation.dart';
import '../../moderation/pages/moderation_widgets.dart' show formatMoment;
import '../../moderation/state/moderation_providers.dart';

enum _Group {
  cek('Perlu dicek'),
  aktif('Aktif'),
  nonaktif('Nonaktif');

  const _Group(this.label);
  final String label;

  bool has(AdminPb pb) => switch (this) {
    cek => pb.needsReview,
    aktif => !pb.suspended,
    nonaktif => pb.suspended,
  };
}

/// Tab PB mode Admin: laporan dan tinjau ulang yang menunggu, lalu semua PB.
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

  static String _status(AdminPb pb) => [
    pb.district.isEmpty ? pb.venue : pb.district,
    '${pb.members} member',
    if (pb.deleteAt != null) 'Sedang dihapus',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminPbsProvider);
    final all = [...?async.value]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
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

    return YbNightLayout(
      header: YbNightHeader(
        title: 'PB',
        back: false,
        bottom: async.hasValue
            ? Text('${all.length} PB · $review perlu dicek')
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbSegmented<_Group>(
              options: [for (final g in _Group.values) (g, g.label, null)],
              selected: group,
              onChanged: (g) => setState(() => _picked = g),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Cari PB atau tempat',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (loadFailed(async) && !async.hasValue)
              YbEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'PB gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(adminPbsProvider),
              )
            else if (!async.hasValue)
              const YbListSkeleton(itemHeight: 88)
            else if (shown.isEmpty)
              query.isNotEmpty
                  ? const YbEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Tidak ketemu',
                      message: 'Coba kata lain atau pindah kelompok.',
                    )
                  : YbEmptyState(
                      icon: Icons.groups_outlined,
                      title: switch (group) {
                        _Group.cek => 'Semua beres',
                        _Group.aktif => 'Belum ada PB',
                        _Group.nonaktif => 'Tidak ada PB nonaktif',
                      },
                      message: switch (group) {
                        _Group.cek =>
                          'Laporan pemain dan permintaan tinjau ulang muncul '
                              'di sini.',
                        _Group.aktif => 'PB yang didaftarkan muncul di sini.',
                        _Group.nonaktif =>
                          'PB yang kamu nonaktifkan muncul di sini.',
                      },
                    )
            else
              YbPagedGroup(
                key: ValueKey((group, query)),
                items: shown,
                itemBuilder: (p) => YbListRow(
                  leading: YbAvatar(
                    initialsOf(p.name),
                    size: 40,
                    photoPath: p.logoPath,
                  ),
                  title: p.name,
                  subtitle: _status(p),
                  footer: switch (p) {
                    AdminPb(moderation: Moderation(waiting: true)) =>
                      const YbStatusText(
                        'Minta ditinjau ulang',
                        tone: YbTagTone.warning,
                      ),
                    AdminPb(:final reports) when reports.isNotEmpty =>
                      YbStatusText(
                        '${reports.length} laporan',
                        tone: YbTagTone.warning,
                      ),
                    _ => null,
                  },
                  onTap: () => context.push('/admin/pb/${p.id}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Satu PB untuk admin: datanya, laporannya, lalu nonaktifkan atau aktifkan.
class AdminPbDetailPage extends ConsumerStatefulWidget {
  const AdminPbDetailPage({super.key, required this.pbId});

  final String pbId;

  @override
  ConsumerState<AdminPbDetailPage> createState() => _AdminPbDetailPageState();
}

class _AdminPbDetailPageState extends ConsumerState<AdminPbDetailPage> {
  bool _busy = false;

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
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(title: pb?.name ?? 'PB'),
        body: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
              children: [
                if (pb != null)
                  ..._content(pb)
                else if (loadFailed(async) && !async.hasValue)
                  YbEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'PB gagal dimuat',
                    message: 'Periksa koneksi internet, lalu coba lagi.',
                    actionLabel: 'Coba lagi',
                    onAction: () => ref.invalidate(adminPbsProvider),
                  )
                else if (async.hasValue)
                  const YbEmptyState(
                    icon: Icons.groups_outlined,
                    title: 'PB tidak ditemukan',
                    message: 'Mungkin sudah dihapus pemiliknya.',
                  )
                else
                  const Center(child: YbLoading()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _moderation(AdminPb pb) => AdminModerationCard(
    target: ModerationTarget.pb,
    id: pb.id,
    name: pb.name,
    suspended: pb.suspended,
  );

  List<Widget> _content(AdminPb pb) => [
    if (pb.suspended) ...[_moderation(pb), const SizedBox(height: 20)],
    YbCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbFacts([
            (
              label: 'Tempat',
              value: '${pb.venue}, ${pb.district}',
              action: null,
            ),
            (label: 'Wilayah', value: pb.area, action: null),
            (label: 'Member', value: '${pb.members}', action: null),
            (label: 'Pengurus', value: pb.managerName, action: null),
            if (pb.managerWhatsapp.isNotEmpty)
              (
                label: 'WhatsApp',
                value: displayWhatsapp(pb.managerWhatsapp),
                action: null,
              ),
            if (pb.createdAt case final at?)
              (label: 'Terdaftar', value: formatLongDate(at), action: null),
            if (pb.deleteAt case final at?)
              (label: 'Terhapus', value: formatMoment(at), action: null),
          ]),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () => context.push('/pb/${pb.id}'),
            child: const Text('Lihat halaman PB'),
          ),
          if (pb.managerWhatsapp.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _chat(pb),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
              label: const Text('Chat pengurus'),
            ),
          ],
        ],
      ),
    ),
    if (pb.reports.isNotEmpty) ...[
      const SizedBox(height: 28),
      YbSectionTitle('Laporan (${pb.reports.length})'),
      const SizedBox(height: 10),
      YbPagedGroup(
        items: pb.reports,
        itemBuilder: (r) => YbListRow(
          icon: Icons.outlined_flag_rounded,
          iconTone: YbTagTone.warning,
          title: r.reason.label,
          subtitle: r.note,
          subtitleMaxLines: null,
          footer: Text(formatMoment(r.at), style: YbText.label()),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: _busy ? null : _dismiss,
        child: const Text('Tutup laporan, PB aman'),
      ),
    ],
    if (!pb.suspended) ...[const SizedBox(height: 28), _moderation(pb)],
  ];
}
