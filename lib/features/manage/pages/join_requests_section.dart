import 'dart:async';

import '../../../core/widgets/motion.dart';
import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/select_mark.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/join_request.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/join_request_providers.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart' show FieldError, confirmDestructive;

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

/// "Permintaan gabung (n)" di atas daftar member (K5).
class JoinRequestsSection extends ConsumerWidget {
  const JoinRequestsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingJoinRequestsProvider);
    if (pending.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbSectionTitle('Permintaan gabung (${pending.length})'),
          const SizedBox(height: 10),
          YbPagedGroup(
            items: pending,
            itemBuilder: (r) => YbCollapse(
              key: ValueKey(r.id),
              builder: (context, remove) => YbListRow(
                leading: YbAvatar(initialsOf(r.name), size: 40),
                title: r.name,
                subtitle:
                    '${displayWhatsapp(r.whatsapp)}${r.level == null ? '' : ' · Level ${r.level!.label}'}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Tolak ${r.name}',
                      onPressed: () =>
                          confirmDeclineJoin(context, ref, r, remove),
                      icon: Icon(Icons.close_rounded, color: YbColors.muted),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () => showAcceptJoinSheet(context, r),
                      child: const Text('Terima'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bertanya dulu, lalu menolak permintaan [r]. [remove] menghilangkan barisnya
/// dengan gerakan, kalau ada.
Future<void> confirmDeclineJoin(
  BuildContext context,
  WidgetRef ref,
  JoinRequest r, [
  Future<void> Function(FutureOr<void> Function() commit)? remove,
]) async {
  final ok = await confirmDestructive(
    context,
    title: 'Tolak permintaan ${r.name}?',
    message: 'Pemain akan melihat permintaannya ditolak dan bisa mengirim ulang setelah bertanya ke kamu.',
    confirmLabel: 'Tolak',
  );
  if (!ok || !context.mounted) return;
  final requests = ref.read(joinRequestsProvider.notifier);
  Future<void> decline() async {
    try {
      await requests.decline(r);
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(joinRequestError(error))));
      }
      // Bisa jadi pengurus lain sudah memutuskan lebih dulu.
      await requests.refresh();
    }
  }

  await (remove == null ? decline() : remove(decline));
}

Future<void> showAcceptJoinSheet(BuildContext context, JoinRequest r) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (_) => _AcceptSheet(request: r),
    );

class _AcceptSheet extends ConsumerStatefulWidget {
  const _AcceptSheet({required this.request});

  final JoinRequest request;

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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Terima ${r.name}', style: YbText.display(size: 22)),
            const SizedBox(height: 4),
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
              Row(
                children: [
                  for (final t in MemberType.values) ...[
                    Expanded(
                      child: YbChoiceChip(
                        label: t.label,
                        selected: _type == t,
                        onTap: () => setState(() => _type = t),
                      ),
                    ),
                    if (t != MemberType.values.last) const SizedBox(width: 8),
                  ],
                ],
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
          ],
        ),
      ),
    );
  }
}
