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
    show BottomActionBar, FieldError, YbGlassBottomLayout, confirmDestructive;
import '../manage/data/ask_server.dart' show RequestFailure;
import '../manage/state/manage_providers.dart' show myPbsProvider, nowProvider;
import '../moderation/pages/moderation_widgets.dart' show GoneAndKept;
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
        body: YbGlassBottomLayout(
          bar: plan.value == null ? null : _bar(plan.value!),
          body: YbNightLayout(
            header: const YbNightHeader(
              title: 'Hapus akun',
              bottom: _Account(),
            ),
            body: Builder(
              builder: (context) => ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  ybScrollBottom(context),
                ),
                children: [
                  if (plan.value case final value?)
                    ..._content(value)
                  else if (loadFailed(plan))
                    YbEmptyState(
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
      ),
    );
  }

  /// Tombol hapus di bawah layar. Alasan kenapa belum bisa dihapus ditulis
  /// tepat di atasnya, supaya terlihat di posisi gulir mana pun.
  Widget _bar(DeletionPlan plan) {
    final note = plan.lastAdmin
        ? 'Kamu satu-satunya admin. Tunjuk admin lain dulu.'
        : _error;
    return BottomActionBar(
      form: true,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[
                FieldError(note),
                const SizedBox(height: 10),
              ],
              FilledButton.icon(
                style: YbButtons.danger,
                onPressed: _deleting || plan.lastAdmin
                    ? null
                    : () => _delete(plan, _others(plan)),
                icon: _deleting
                    ? const YbLoading(radius: 9)
                    : const Icon(YbDeleteButton.icon, size: 19),
                label: Text(_deleting ? 'Menghapus akun…' : 'Hapus akun'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _content(DeletionPlan plan) {
    final others = _others(plan);
    final owing = [
      for (final pb in others)
        if (pb.notes.any((n) => n.money)) pb,
    ];
    final rest = [
      for (final pb in others)
        if (!owing.contains(pb)) pb,
    ];
    final shop = ref.watch(ownShopProvider);
    // Lomba yang dibuat admin milik YukBadmin, jadi tetap tayang.
    final competitions = ref.watch(isAdminProvider).value == true
        ? const <Competition>[]
        : ref.watch(myCompetitionsProvider).value ?? const [];
    return [
      if (owing.isNotEmpty) ...[
        YbCard(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Bereskan dulu uangnya',
                    style: YbText.body(
                      size: 14,
                      weight: FontWeight.w700,
                      color: YbColors.warning,
                    ),
                  ),
                ),
              ),
              for (final pb in owing) _otherRow(pb, Icons.payments_outlined),
            ],
          ),
        ),
        const SizedBox(height: 26),
      ],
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
      if (rest.isNotEmpty) ...[
        const YbSectionTitle('PB yang kamu ikuti'),
        const SizedBox(height: 10),
        YbGroup(
          children: [
            for (final pb in rest) _otherRow(pb, Icons.groups_outlined),
          ],
        ),
        const SizedBox(height: 26),
      ],
      GoneAndKept(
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
          (
            Icons.payments_outlined,
            'Iuran yang sudah kamu bayar, tanpa namamu',
          ),
          if (plan.pbs.isNotEmpty || shop.hasShop)
            (Icons.receipt_long_outlined, 'Pembayaran paketmu, tanpa namamu'),
        ],
      ),
      const SizedBox(height: 20),
      Text(
        'Sekali dihapus, tidak bisa dikembalikan.',
        style: YbText.body(size: 13, color: YbColors.muted),
        textAlign: TextAlign.center,
      ),
    ];
  }

  Widget _otherRow(_OtherPb pb, IconData icon) => YbListRow(
    icon: icon,
    title: pb.name,
    subtitle: pb.notes.isEmpty
        ? 'Kamu keluar dari PB ini'
        : pb.notes.map((n) => n.text).join('\n'),
    subtitleMaxLines: null,
    onTap: pb.member && !_deleting
        ? () => context.push('/pb-ku/${pb.id}')
        : null,
  );

  /// PB lain yang akan ditinggalkan, beserta yang perlu dibereskan dulu.
  List<_OtherPb> _others(DeletionPlan plan) {
    final owned = {for (final pb in plan.pbs) pb.id};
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
          member: memberships.containsKey(id),
          notes: [
            if (helping.containsKey(id))
              (text: 'Berhenti jadi pengurus', money: false),
            if (memberships[id] case final m?) ...leavingNotes(m, now),
          ],
        ),
    ];
  }
}

typedef _OtherPb = ({
  String id,
  String name,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbFitText(
          user.name,
          style: YbText.display(size: 24, color: YbColors.onNight),
          minSize: 18,
          maxLines: 2,
          textAlign: TextAlign.start,
        ),
        YbFitText(
          user.email,
          style: YbText.body(size: 13, color: YbBrand.nightMuted),
          minSize: 12,
          maxLines: 2,
          textAlign: TextAlign.start,
        ),
      ],
    );
  }
}
