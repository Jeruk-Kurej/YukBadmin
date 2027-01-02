import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/select_mark.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/data/activity_feed.dart' show ageText;
import '../../pb/data/join_request.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/join_request_providers.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart' show AttentionBand, FieldError, confirmDestructive;

/// Catatan member yang mungkin sama dengan pengirim permintaan: nomor
/// WhatsApp sama lebih dulu, lalu nama depan sama. Hanya member yang belum
/// tertaut ke akun.
List<Member> suggestedMatches(JoinRequest r, List<Member> members) {
  final first = r.name.trim().toLowerCase().split(RegExp(r'\s+')).first;
  final open = members.where((m) => m.account == null);
  return [
    ...open.where((m) => m.whatsapp != null && m.whatsapp == r.whatsapp),
    ...open.where(
      (m) =>
          (m.whatsapp == null || m.whatsapp != r.whatsapp) &&
          first.isNotEmpty &&
          m.name.trim().toLowerCase().split(RegExp(r'\s+')).first == first,
    ),
  ];
}

/// Yang minta gabung, di atas daftar member: satu pita per orang.
class JoinRequestsSection extends ConsumerStatefulWidget {
  const JoinRequestsSection({super.key});

  @override
  ConsumerState<JoinRequestsSection> createState() =>
      _JoinRequestsSectionState();
}

class _JoinRequestsSectionState extends ConsumerState<JoinRequestsSection> {
  /// Yang tampil sebelum "Lihat semua" ditekan.
  static const _few = 3;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingJoinRequestsProvider);
    if (pending.isEmpty) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final shown = _all ? pending : pending.take(_few).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in shown)
          _RequestBand(key: ValueKey(r.id), request: r, now: now),
        if (shown.length < pending.length)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: YbTextLink(
              label: 'Lihat ${pending.length - shown.length} permintaan lagi',
              onPressed: () => setState(() => _all = true),
            ),
          ),
      ],
    );
  }
}

class _RequestBand extends StatelessWidget {
  const _RequestBand({super.key, required this.request, required this.now});

  final JoinRequest request;
  final DateTime now;

  @override
  Widget build(BuildContext context) => AttentionBand(
    icon: Icons.person_outline_rounded,
    title: '${request.name} mau gabung',
    subtitle: ageText(request.createdAt, now),
    action: 'Jawab',
    actionLabel: 'Jawab permintaan ${request.name}',
    onPressed: () => showAcceptJoinSheet(context, request, answer: true),
  );
}

/// Bertanya dulu, lalu menolak permintaan [r]. True kalau jadi ditolak.
Future<bool> confirmDeclineJoin(
  BuildContext context,
  WidgetRef ref,
  JoinRequest r,
) async {
  final ok = await confirmDestructive(
    context,
    title: 'Tolak permintaan ${r.name}?',
    message:
        'Pemain akan melihat permintaannya ditolak dan bisa mengirim ulang '
        'setelah bertanya ke kamu.',
    confirmLabel: 'Tolak',
  );
  if (!ok || !context.mounted) return false;
  final requests = ref.read(joinRequestsProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await requests.decline(r);
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(joinRequestError(error))));
    // Bisa jadi pengurus lain sudah memutuskan lebih dulu.
    await requests.refresh();
  }
  return true;
}

/// Lembar menerima [r]. [answer]: dibuka dari tombol Jawab, jadi menolaknya
/// juga dari sini.
Future<void> showAcceptJoinSheet(
  BuildContext context,
  JoinRequest r, {
  bool answer = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (_) => _AcceptSheet(request: r, answer: answer),
);

class _AcceptSheet extends ConsumerStatefulWidget {
  const _AcceptSheet({required this.request, required this.answer});

  final JoinRequest request;
  final bool answer;

  @override
  ConsumerState<_AcceptSheet> createState() => _AcceptSheetState();
}

class _AcceptSheetState extends ConsumerState<_AcceptSheet> {
  /// Null berarti member baru.
  String? _existing;
  var _type = MemberType.insidental;
  var _saving = false;
  var _initialized = false;

  static const _pageSize = 10;
  int _page = 0;

  /// Alasan gagal, ditulis di lembar ini karena snackbar tertutup lembarnya.
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    // Menautkan ke catatan yang sudah ada tidak menambah member.
    final allowed =
        _existing != null || await ensureCanAddMembers(context, ref);
    if (!mounted) return;
    if (!allowed) return setState(() => _saving = false);
    try {
      await ref
          .read(joinRequestsProvider.notifier)
          .accept(widget.request, existingMemberId: _existing, type: _type);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _existing == null
                ? '${widget.request.name} ditambahkan sebagai member.'
                : '${widget.request.name} ditautkan ke catatan member yang sudah ada.',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = joinRequestError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final members = ref.watch(manageProvider.select((s) => s.members));
    final suggested = suggestedMatches(r, members);
    final others = [
      for (final m in members)
        if (m.account == null && !suggested.contains(m)) m,
    ];
    final pageCount = ybPageCount(others.length, _pageSize);
    if (_page >= pageCount) _page = pageCount - 1;
    // Pilihan bisa berada di halaman lain, jadi namanya ditulis.
    final picked = pageCount > 1
        ? others.where((m) => m.id == _existing).firstOrNull
        : null;
    if (!_initialized) {
      // Saran teratas dipilih lebih dulu supaya nama tidak dobel.
      _existing = suggested.firstOrNull?.id;
      _initialized = true;
    }

    Widget option(String? id, String title, String subtitle) => MergeSemantics(
      child: Semantics(
        checked: _existing == id,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          onTap: () => setState(() => _existing = id),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SelectMark(selected: _existing == id, single: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: YbText.body(weight: FontWeight.w600)),
                      Text(
                        subtitle,
                        style: YbText.body(size: 13, color: YbColors.muted),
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

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbSheetTitle(
              widget.answer ? '${r.name} mau gabung' : 'Terima ${r.name}',
              subtitle:
                  '${r.level == null ? '' : 'Level ${r.level!.label}, '}'
                  '${displayWhatsapp(r.whatsapp)}',
            ),
            const SizedBox(height: 8),
            Text(
              'Sudah pernah kamu catat? Pilih catatannya supaya riwayat hadir dan iurannya ikut tertaut dan namanya tidak dobel.',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
            const SizedBox(height: 12),
            if (suggested.isNotEmpty) ...[
              Text('Mungkin sama', style: YbText.label()),
              for (final m in suggested)
                option(
                  m.id,
                  m.name,
                  [
                    m.typeShort,
                    if (m.whatsapp == r.whatsapp) 'nomor WhatsApp sama',
                  ].join(' · '),
                ),
              const SizedBox(height: 8),
            ],
            option(null, 'Tambah sebagai member baru', 'Belum pernah dicatat'),
            if (_existing == null) ...[
              const SizedBox(height: 4),
              YbSegmented<MemberType>(
                options: const [
                  (MemberType.tetap, 'Tetap', null),
                  (MemberType.insidental, 'Insidental', null),
                ],
                selected: _type,
                onChanged: (t) => setState(() => _type = t),
              ),
            ],
            if (others.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Pilih dari member lain (${others.length})',
                  style: YbText.body(size: 15),
                ),
                subtitle: picked == null
                    ? null
                    : Text(
                        'Dipilih: ${picked.name}',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                children: [
                  for (final m in ybPageSlice(others, _page, _pageSize))
                    option(m.id, m.name, m.typeShort),
                  if (pageCount > 1) ...[
                    const SizedBox(height: 8),
                    YbPager(
                      page: _page,
                      pageCount: pageCount,
                      onChanged: (p) => setState(() => _page = p),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 16),
            if (_error != null) FieldError(_error!),
            FilledButton(
              onPressed: _saving ? null : _accept,
              child: Text(_saving ? 'Menyimpan…' : 'Terima'),
            ),
            if (widget.answer) ...[
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: YbColors.quiet,
                  foregroundColor: YbColors.ink,
                ),
                onPressed: _saving
                    ? null
                    : () async {
                        final done = await confirmDeclineJoin(context, ref, r);
                        if (done && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                child: const Text('Tolak'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
