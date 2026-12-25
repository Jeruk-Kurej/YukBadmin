import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/data/load_state.dart';
import '../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../core/widgets/fit_text.dart' show YbFitText;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../admin/state/admin_providers.dart' show isAdminProvider;
import '../club/state/club_providers.dart' show membershipProvider;
import '../competition/data/competition_models.dart' show Competition;
import '../competition/state/competition_providers.dart'
    show myCompetitionsProvider;
import '../gear/state/gear_providers.dart' show ownShopProvider;
import '../manage/pages/manage_widgets.dart'
    show FieldError, confirmDestructive;
import '../manage/data/ask_server.dart' show RequestFailure;
import '../manage/state/manage_providers.dart' show myPbsProvider, nowProvider;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/pages/pb_avatar.dart';
import '../pb/state/providers.dart' show pbByIdProvider, sessionProvider;
import 'data/account_deletion.dart';
import 'hand_over_card.dart';
import 'state/account_deletion.dart';
import 'state/avatar.dart';
import 'successor_sheet.dart';

/// Hapus akun: siapa yang meneruskan tiap PB, apa yang ikut hilang, lalu satu
/// tombol di paling bawah supaya semuanya terbaca dulu.
class DeleteAccountPage extends ConsumerStatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  ConsumerState<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends ConsumerState<DeleteAccountPage> {
  /// Pemilik baru yang dipilih sendiri, per PB.
  final _picked = <String, String>{};
  bool _deleting = false;
  String? _error;

  /// Tanpa pilihan sendiri: orang yang paling berhak.
  PbSuccessor? _heir(OwnedPbPlan pb) =>
      pb.successors.where((s) => s.id == _picked[pb.id]).firstOrNull ??
      pb.successors.firstOrNull;

  Future<void> _change(OwnedPbPlan pb) async {
    final heir = await showSuccessorSheet(
      context,
      pbName: pb.name,
      successors: pb.successors,
      selected: _heir(pb)?.id,
    );
    if (heir != null && mounted) setState(() => _picked[pb.id] = heir.id);
  }

  Future<void> _delete(DeletionPlan plan, List<_OtherPb> others) async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus akunmu selamanya?',
      message: [
        for (final pb in plan.pbs)
          switch (_heir(pb)) {
            final heir? => '${pb.name} diteruskan ke ${heir.name}.',
            null => '${pb.name} ikut terhapus beserta kasnya.',
          },
        if (others.isNotEmpty)
          'Kamu keluar dari ${others.length == 1 ? others.single.name : '${others.length} PB yang kamu ikuti'}.',
        'Ini tidak bisa dibatalkan.',
      ].join(' '),
      confirmLabel: 'Hapus akun',
    );
    if (!ok || !mounted) return;
    // Halaman ini sudah tertutup saat akunnya selesai dihapus.
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref
          .read(accountDeletionProvider)
          .delete(
            successors: {
              for (final pb in plan.pbs)
                if (_heir(pb) case final heir?) pb.id: heir.id,
            },
            closing: {
              for (final pb in plan.pbs)
                if (pb.closes) pb.id,
            },
          );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Akunmu sudah dihapus. Sampai ketemu di lapangan!'),
        ),
      );
    } on Object catch (error) {
      // Kalau akunnya sudah terhapus, halaman ini sudah tertutup.
      if (!mounted) return;
      // Anggota PB-nya bisa sudah berubah sejak halaman ini dibuka.
      ref.invalidate(deletionPlanProvider);
      setState(() {
        _deleting = false;
        _error = error is RequestFailure
            ? error.message
            : 'Akunmu belum terhapus. Coba lagi sebentar lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(deletionPlanProvider);
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Hapus akun', bottom: _Account()),
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context)),
              children: [
                if (plan.value case final value?)
                  ..._content(value)
                else if (loadFailed(plan))
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.cloud_off_outlined,
                    title: 'Belum bisa diperiksa',
                    message: '${plan.error}',
                    actionLabel: 'Coba lagi',
                    onAction: () => ref.invalidate(deletionPlanProvider),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: YbLoading()),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(DeletionPlan plan) {
    final owned = {for (final pb in plan.pbs) pb.id};
    final others = _others(owned);
    final shop = ref.watch(ownShopProvider);
    // Lomba yang dibuat admin milik YukBadmin, jadi tetap tayang.
    final competitions = ref.watch(isAdminProvider).value == true
        ? const <Competition>[]
        : ref.watch(myCompetitionsProvider).value ?? const [];
    return [
      if (plan.pbs.isNotEmpty) ...[
        const YbSectionTitle('PB milikmu'),
        for (final pb in plan.pbs)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: HandOverCard(
              plan: pb,
              pb: ref.watch(pbByIdProvider(pb.id)).value,
              initials: ref.watch(sessionProvider)?.initials ?? '',
              photoPath: ref.watch(avatarProvider),
              heir: _heir(pb),
              onChange: _deleting || pb.successors.length < 2
                  ? null
                  : () => _change(pb),
            ),
          ),
        const SizedBox(height: 28),
      ],
      if (others.isNotEmpty) ...[
        const YbSectionTitle('PB yang kamu ikuti'),
        const SizedBox(height: 10),
        YbGroup(
          look: YbCardLook.edged,
          children: [
            for (final pb in others)
              YbListRow(
                leading: ExcludeSemantics(
                  child: PbAvatar(name: pb.name, pb: pb.pb, size: 40),
                ),
                title: pb.name,
                subtitle: pb.notes.isEmpty ? 'Kamu keluar dari PB ini' : null,
                footer: pb.notes.isEmpty ? null : _notes(pb.notes),
                onTap: pb.member && !_deleting
                    ? () => context.push('/pb-ku/${pb.id}')
                    : null,
              ),
          ],
        ),
        if (others.any((pb) => pb.notes.any((n) => n.money))) ...[
          const SizedBox(height: 10),
          Text(
            'Sebaiknya bereskan uangnya dulu.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        ],
        const SizedBox(height: 28),
      ],
      const YbSectionTitle('Datamu'),
      const SizedBox(height: 10),
      _YourData(
        gone: [
          (Icons.person_outline_rounded, 'Nama, foto, dan preferensi mainmu'),
          if (shop.shop case final s?)
            (
              Icons.storefront_outlined,
              shop.products.isEmpty
                  ? s.name
                  : '${s.name} dan ${shop.products.length} produk',
            ),
          if (competitions.isNotEmpty)
            (
              Icons.emoji_events_outlined,
              competitions.length == 1
                  ? competitions.single.title
                  : '${competitions.length} lomba yang kamu ajukan',
            ),
          (Icons.star_outline_rounded, 'PB tersimpan, permintaan gabung'),
        ],
        kept: [
          (Icons.payments_outlined, 'Iuran yang sudah kamu bayar'),
          if (owned.isNotEmpty || shop.hasShop)
            (Icons.receipt_long_outlined, 'Pembayaran paketmu'),
        ],
      ),
      const SizedBox(height: 28),
      if (plan.lastAdmin)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: FieldError('Kamu satu-satunya admin. Tunjuk admin lain dulu.'),
        )
      else ...[
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FieldError(error),
          ),
        Text(
          'Sekali dihapus, tidak bisa dikembalikan.',
          style: YbText.body(size: 14, color: YbColors.muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: YbColors.error,
          side: BorderSide(color: YbColors.error),
        ),
        onPressed: _deleting || plan.lastAdmin
            ? null
            : () => _delete(plan, others),
        icon: _deleting
            ? const YbLoading(radius: 9)
            : const Icon(YbDeleteButton.icon, size: 20),
        label: Text(_deleting ? 'Menghapus akun…' : 'Hapus akun'),
      ),
    ];
  }

  /// PB lain yang akan ditinggalkan, beserta yang perlu dibereskan dulu.
  List<_OtherPb> _others(Set<String> owned) {
    final now = ref.watch(nowProvider)();
    final memberships = {
      for (final m in ref.watch(membershipProvider)) m.pbId: m,
    };
    final helping = {
      for (final p in ref.watch(myPbsProvider))
        if (!p.owner) p.id: p.name,
    };
    return [
      for (final id in {...helping.keys, ...memberships.keys}.difference(owned))
        (
          id: id,
          name:
              ref.watch(pbByIdProvider(id)).value?.name ?? helping[id] ?? 'PB',
          pb: ref.watch(pbByIdProvider(id)).value,
          member: memberships.containsKey(id),
          notes: [
            if (helping.containsKey(id))
              (text: 'Berhenti jadi pengurus', money: false),
            if (memberships[id] case final m?) ...leavingNotes(m, now),
          ],
        ),
    ];
  }

  Widget _notes(List<LeavingNote> notes) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final note in notes)
        if (note.money)
          YbStatusText(note.text, tone: YbTagTone.warning)
        else
          Text(note.text, style: YbText.body(size: 13, color: YbColors.muted)),
    ],
  );
}

typedef _OtherPb = ({
  String id,
  String name,
  Pb? pb,
  bool member,
  List<LeavingNote> notes,
});

/// Akun yang akan dihapus, di kepala halaman, supaya tidak salah akun.
class _Account extends ConsumerWidget {
  const _Account();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    // Sudah keluar: halamannya sedang ditutup.
    if (user == null) return const SizedBox.shrink();
    return Row(
      children: [
        YbAvatar(user.initials, photoPath: ref.watch(avatarProvider)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              YbFitText(
                user.name,
                style: YbText.display(size: 19, color: YbColors.onNight),
                minSize: 16,
                maxLines: 2,
              ),
              YbFitText(
                user.email,
                style: YbText.body(
                  size: 14,
                  color: YbColors.onNight.withValues(alpha: 0.78),
                ),
                minSize: 12,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

typedef _DataRow = (IconData, String);

/// Yang ikut terhapus di atas, yang tetap ada di bawah, dengan net di
/// antaranya.
class _YourData extends StatelessWidget {
  const _YourData({required this.gone, required this.kept});

  final List<_DataRow> gone;
  final List<_DataRow> kept;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _part('Ikut terhapus', gone),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: YbDepth.popEdge, width: 1.5),
            ),
          ),
          child: SizedBox(
            height: 14,
            child: YbNetPattern(
              color: YbDepth.popEdge.withValues(alpha: 0.35),
              cell: 7,
            ),
          ),
        ),
        _part('Tetap ada, tanpa namamu', kept),
      ],
    ),
  );

  Widget _part(String title, List<_DataRow> rows) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: YbText.display(size: 17)),
        ),
        for (final (icon, text) in rows)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 21, color: YbColors.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: YbText.body())),
              ],
            ),
          ),
      ],
    ),
  );
}
