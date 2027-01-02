import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybOverlay;
import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/state/account_deletion.dart' show accountDeletionProvider;
import '../../account/state/avatar.dart' show avatarProvider;
import '../../account/successor_sheet.dart';
import '../../club/pages/club_view.dart';
import '../../competition/state/competition_providers.dart'
    show myUserKeyProvider;
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/providers.dart';
import '../../pb_plus/pb_plus_models.dart';
import '../../pb_plus/pb_plus_providers.dart';
import '../data/ask_server.dart' show RequestFailure;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import '../state/manager_invites.dart' show managerNewsProvider;
import 'manage_widgets.dart';
import '../../moderation/pages/moderation_widgets.dart' show ClosingCard;
import '../../moderation/state/moderation_providers.dart';

/// K17 Pengurus PB: pemilik dan pengurus lain yang ikut mengelola.
class ManagersPage extends ConsumerWidget {
  const ManagersPage({super.key});

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    CoManager manager,
  ) async {
    final (message, confirm, cancel) = switch (manager) {
      CoManager(active: true, :final account) => (
        ref.read(manageProvider).members.any((m) => m.account == account)
            ? 'Dia tetap jadi member, tapi tidak bisa mengubah data PB lagi.'
            : 'Dia tidak bisa mengubah data PB lagi.',
        'Keluarkan pengurus',
        'Batal',
      ),
      CoManager(declined: true) => (
        'Kamu masih bisa mengundangnya lagi.',
        'Hapus',
        'Batal',
      ),
      CoManager(account: null) => (
        'Undangan lewat nomor sudah tidak berlaku.',
        'Hapus',
        'Batal',
      ),
      _ => (
        'Undangan ini hilang dari notifikasinya.',
        'Batalkan undangan',
        'Biarkan undangan',
      ),
    };
    final ok = await confirmDestructive(
      context,
      title: '${_removal(manager)}?',
      message: message,
      confirmLabel: confirm,
      cancelLabel: cancel,
    );
    if (!ok || !context.mounted) return;
    ref.read(manageProvider.notifier).removeCoManager(manager.id);
    // Kabar jawabannya ikut hilang.
    unawaited(ref.read(managerNewsProvider.notifier).refresh());
  }

  /// Membuka lembar undangan, atau menjelaskan batas pengurus paket PB kalau
  /// sudah penuh.
  Future<void> _openInvite(BuildContext context, WidgetRef ref) async {
    // Status tidak terbaca (misalnya tanpa koneksi): undangan tetap boleh,
    // server yang menjadi penjaga terakhir.
    final status = await ref
        .read(pbPlusStatusProvider.future)
        .then<PbPlusStatus?>((v) => v, onError: (_) => null);
    if (!context.mounted) return;
    if (_full(ref.read(manageProvider), status)) {
      final plus = status!.plus;
      final open = await showDialog<bool>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.4),
        builder: (context) => YbAlertCard(
          title: Text(plus ? 'Pengurus sudah penuh' : 'Pengurus tambahan'),
          content: Text(
            plus
                ? _fullText(status)
                : 'PB Gratis hanya untuk ${status.maxManagers} pengurus. '
                      'Dengan PB Plus bisa sampai '
                      '${status.config.managersPlus}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                plus ? 'Mengerti' : 'Nanti',
                textAlign: TextAlign.center,
              ),
            ),
            if (!plus)
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Lihat paket', textAlign: TextAlign.center),
              ),
          ],
        ),
      );
      if (open == true && context.mounted) context.push('/kelola/paket');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _InviteSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final user = ref.watch(sessionProvider);
    final pb = state.pb;
    if (pb == null) return const SizedBox.shrink();
    final myKey = ref.watch(myUserKeyProvider);
    final owner =
        ref
            .watch(myPbsProvider)
            .where((p) => p.id == pb.id)
            .firstOrNull
            ?.owner ??
        true;
    // Dijaga hidup supaya status paket sudah ada saat tombol Undang ditekan.
    ref.watch(pbPlusStatusProvider);
    String? photoOf(String? account) => account == null
        ? null
        : state.members
              .where((m) => m.account == account)
              .firstOrNull
              ?.photoPath;

    final others = [
      if (!owner)
        _Person(
          initials: initialsOf(pb.manager.name),
          name: pb.manager.name,
          whatsapp: pb.manager.whatsapp,
          status: Text(
            'Pemilik',
            style: YbText.body(size: 13, weight: FontWeight.w600),
          ),
        ),
      for (final c in state.coManagers)
        if (owner || c.account != myKey)
          _Person(
            initials: c.initials,
            photo: photoOf(c.account),
            name: c.name,
            whatsapp: c.whatsapp,
            status: _status(c),
            action: owner
                ? YbDeleteButton(
                    quiet: true,
                    tooltip: _removal(c),
                    onPressed: () => _remove(context, ref, c),
                  )
                : null,
          ),
    ];

    return Scaffold(
      // Bar bawah kaca: isi lewat di baliknya.
      extendBody: true,
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Pengurus PB',
          bottom: _Me(
            initials: user?.initials ?? '?',
            photo: ref.watch(avatarProvider) ?? photoOf(myKey),
            name: user?.name ?? pb.manager.name,
            role: owner ? 'Pemilik' : 'Pengurus',
            note: state.coManagers.isEmpty ? 'Baru kamu sendiri.' : null,
          ),
        ),
        body: SafeArea(
          bottom: false,
          // Builder: jarak bawah dibaca di dalam Scaffold (sudah termasuk bar).
          child: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(20, 22, 20, ybScrollBottom(context)),
              children: [
                if (others.isNotEmpty) ...[
                  Text('Pengurus lain', style: YbText.display(size: 20)),
                  const SizedBox(height: 4),
                  YbFlatList(children: others),
                  const SizedBox(height: 26),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    'Siapa bisa apa',
                    style: YbText.display(size: 20),
                  ),
                ),
                const SizedBox(height: 18),
                const _AccessSteps(),
                const SizedBox(height: 4),
                if (!owner)
                  _Leave(pb)
                else if (pb.deleteAt case final at?)
                  ClosingCard(
                    what: 'PB ini',
                    deleteAt: at,
                    onCancel: () =>
                        ref.read(moderationDeskProvider).cancelClosePb(pb.id),
                  )
                else
                  HandOverPb(pb),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: owner
          ? BottomActionBar(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _openInvite(context, ref),
                    child: const Text('Undang pengurus'),
                  ),
                ),
              ],
            )
          : null,
    );
  }

  static Widget _status(CoManager c) => c.active
      ? const YbStatusText('Aktif', tone: YbTagTone.success)
      : c.declined
      ? const YbStatusText('Menolak ajakan', tone: YbTagTone.warning)
      : c.account == null
      ? const YbStatusText('Belum punya akun', tone: YbTagTone.neutral)
      : const YbStatusText('Menunggu jawaban', tone: YbTagTone.neutral);
}

/// Arti tong sampah di baris [c].
String _removal(CoManager c) => c.active
    ? 'Keluarkan ${c.name}'
    : c.pending && c.account != null
    ? 'Batalkan undangan ${c.name}'
    : 'Hapus ${c.name} dari daftar';

/// Pemilik dihitung sebagai satu pengurus. Yang menolak tidak memakan tempat.
bool _full(ManageState state, PbPlusStatus? status) =>
    status != null &&
    1 + state.coManagers.where((c) => !c.declined).length >= status.maxManagers;

String _fullText(PbPlusStatus status) =>
    'PB Plus bisa punya sampai ${status.maxManagers} pengurus. '
    'Keluarkan satu dulu kalau mau mengundang yang lain.';

/// Akun ini sendiri di kepala halaman, dengan perannya di PB ini.
class _Me extends StatelessWidget {
  const _Me({
    required this.initials,
    required this.photo,
    required this.name,
    required this.role,
    required this.note,
  });

  final String initials;
  final String? photo;
  final String name;
  final String role;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final soft = YbText.body(size: 14, color: YbBrand.nightMuted);
    final plain = Container(
      alignment: Alignment.center,
      color: YbColors.accent,
      // Kotaknya tidak ikut membesar, jadi hurufnya juga tidak.
      child: Text(
        initials,
        textScaler: TextScaler.noScaling,
        style: YbText.score(size: 27, color: YbColors.onAccent),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: SizedBox.square(
                  dimension: 64,
                  child: photo == null
                      ? plain
                      : YbPhoto(path: photo, fallback: plain, thumb: true),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  YbFitText(
                    name,
                    style: YbText.display(size: 22, color: YbColors.onNight),
                    minSize: 18,
                    maxLines: 2,
                  ),
                  Text.rich(
                    TextSpan(
                      text: role,
                      style: YbText.body(
                        size: 14,
                        weight: FontWeight.w600,
                        color: YbColors.accent,
                      ),
                      children: [TextSpan(text: ' · kamu', style: soft)],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (note case final note?) ...[
          const SizedBox(height: 14),
          Text(note, style: soft),
        ],
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Satu orang di daftar pengurus.
class _Person extends StatelessWidget {
  const _Person({
    required this.initials,
    this.photo,
    required this.name,
    required this.whatsapp,
    required this.status,
    this.action,
  });

  final String initials;
  final String? photo;
  final String name;
  final String whatsapp;
  final Widget status;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        YbAvatar(initials, size: 36, photoPath: photo),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: YbText.body(size: 15, weight: FontWeight.w600)),
              Text(
                whatsapp.isEmpty
                    ? 'Nomor WhatsApp belum diisi'
                    : displayWhatsapp(whatsapp),
                style: YbText.label(),
              ),
              status,
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// Menyerahkan PB tanpa menghapus akun. Hanya tampil untuk pemilik.
class HandOverPb extends ConsumerStatefulWidget {
  const HandOverPb(this.pb, {super.key});

  final Pb pb;

  @override
  ConsumerState<HandOverPb> createState() => _HandOverState();
}

class _HandOverState extends ConsumerState<HandOverPb> {
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    final Pb(:id, :name) = widget.pb;
    final service = ref.read(accountDeletionProvider);
    // Halaman ini tertutup begitu PB-nya berpindah.
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final people = await service.successors(id);
      if (!mounted) return;
      if (people.isEmpty) {
        _error = 'Belum ada member yang punya akun.';
        return;
      }
      setState(() => _busy = false);
      final heir = await showSuccessorSheet(
        context,
        pbName: name,
        successors: people,
      );
      if (heir == null || !mounted) return;
      final me = ref.read(myUserKeyProvider);
      final member = ref
          .read(manageProvider)
          .members
          .any((m) => me != null && m.account == me);
      final ok = await confirmDestructive(
        context,
        title: 'Serahkan $name ke ${heir.name}?',
        message: _goodbye(member: member),
        confirmLabel: 'Serahkan',
      );
      if (!ok || !mounted) return;
      setState(() => _busy = true);
      await service.transfer(id, heir.id);
      router.go('/beranda');
      messenger.showSnackBar(
        SnackBar(content: Text('$name sekarang milik ${heir.name}.')),
      );
    } on RequestFailure catch (error) {
      _error = error.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      YbGroup(
        look: YbCardLook.edged,
        children: [
          YbListRow(
            icon: Icons.swap_horiz_rounded,
            title: 'Serahkan PB',
            subtitle: 'Jadikan orang lain pemiliknya.',
            subtitleMaxLines: null,
            onTap: _busy ? null : _start,
            trailing: _busy ? const YbLoading(radius: 10) : null,
          ),
        ],
      ),
      if (_error case final error?) FieldError(error),
    ],
  );
}

/// Yang tidak bisa lagi dilakukan setelah melepas sebuah PB.
String _goodbye({required bool member}) => member
    ? 'Kamu tetap jadi member, tapi tidak bisa mengubah data PB ini lagi.'
    : 'Kamu tidak bisa mengubah data PB ini lagi.';

/// Berhenti jadi pengurus undangan.
class _Leave extends ConsumerStatefulWidget {
  const _Leave(this.pb);

  final Pb pb;

  @override
  ConsumerState<_Leave> createState() => _LeaveState();
}

class _LeaveState extends ConsumerState<_Leave> {
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    final Pb(:id, :name) = widget.pb;
    final desk = ref.read(managerNewsProvider.notifier);
    // Halaman ini tertutup begitu PB-nya dilepas.
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final me = ref.read(myUserKeyProvider);
    final ok = await confirmDestructive(
      context,
      title: 'Berhenti jadi pengurus $name?',
      message: _goodbye(
        member: ref.read(manageProvider).members.any((m) => m.account == me),
      ),
      confirmLabel: 'Berhenti',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await desk.leave(id);
      router.go('/beranda');
      messenger.showSnackBar(
        SnackBar(content: Text('Kamu tidak lagi mengurus $name.')),
      );
    } on RequestFailure catch (error) {
      _error = error.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      YbGroup(
        look: YbCardLook.edged,
        children: [
          YbListRow(
            icon: Icons.logout_rounded,
            title: 'Berhenti jadi pengurus',
            onTap: _busy ? null : _start,
            trailing: _busy ? const YbLoading(radius: 10) : null,
          ),
        ],
      ),
      if (_error case final error?) FieldError(error),
    ],
  );
}

/// Hak tiap peran, bertingkat: yang di atas punya semua hak di bawahnya.
class _AccessSteps extends StatelessWidget {
  const _AccessSteps();

  static const _roles = [
    (
      Icons.star_outline_rounded,
      'Pemilik',
      'Semua hak pengurus, ditambah:',
      ['Undang dan keluarkan pengurus', 'Serahkan atau hapus PB'],
    ),
    (
      Icons.group_outlined,
      'Pengurus',
      'Semua hak member, ditambah:',
      ['Atur member dan jadwal', 'Catat kehadiran dan iuran', 'Ubah profil PB'],
    ),
    (
      Icons.person_outline_rounded,
      'Member',
      'Hak dasar:',
      ['Lihat jadwal dan iuran sendiri'],
    ),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, (icon, role, intro, rights)) in _roles.indexed)
        Stack(
          children: [
            // Garis ke tingkat di bawahnya.
            if (i < _roles.length - 1)
              Positioned(
                left: 24.5,
                top: 58,
                bottom: 6,
                width: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: YbColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: i == 0 ? YbColors.night : YbColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 25,
                  color: i == 0 ? YbColors.accent : YbColors.primary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 68, bottom: 22),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(role, style: YbText.display(size: 19)),
                    const SizedBox(height: 2),
                    Text(intro, style: YbText.label()),
                    const SizedBox(height: 8),
                    for (final right in rights)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              size: 19,
                              color: YbColors.success,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(right, style: YbText.body(size: 14)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

/// K18 Undang pengurus: member yang punya akun, masing-masing dengan tombolnya
/// sendiri. Undangannya masuk ke halaman Notifikasi orang itu.
class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet();

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  static const _pageSize = 10;
  int _page = 0;

  /// Diambil sekali, supaya barisnya tidak bergeser selagi mengundang.
  late final List<Member> _people;
  String? _sending;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = ref.read(manageProvider);
    final me = ref.read(myUserKeyProvider);
    final active = {
      for (final c in state.coManagers)
        if (c.active) c.account,
    };
    _people = [
      for (final m in state.members)
        if (m.account != null && m.account != me && !active.contains(m.account))
          m,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> _invite(Member member) async {
    final status = ref.read(pbPlusStatusProvider).value;
    if (_full(ref.read(manageProvider), status)) {
      setState(() => _error = _fullText(status!));
      return;
    }
    setState(() {
      _sending = member.id;
      _error = null;
    });
    try {
      await ref.read(managerNewsProvider.notifier).invite(member);
    } on RequestFailure catch (error) {
      _error = error.message;
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final helpers = ref.watch(manageProvider).coManagers;
    final declined = {
      for (final c in helpers)
        if (c.declined) c.account,
    };
    final waiting = {
      for (final c in helpers)
        if (c.pending) c.account,
    };
    final pageCount = ybPageCount(_people.length, _pageSize);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbSheetTitle(
              'Undang pengurus',
              subtitle: _people.isEmpty
                  ? null
                  : 'Undangannya muncul di Beranda mereka.',
            ),
            if (_people.isEmpty) ...[
              const SizedBox(height: 4),
              const YbEmptyState(
                icon: Icons.person_search_outlined,
                title: 'Belum ada member yang punya akun',
                message: 'Minta rekanmu gabung PB ini lewat app dulu.',
              ),
            ] else ...[
              if (_error case final error?) FieldError(error),
              const SizedBox(height: 6),
              YbGroup(
                children: [
                  for (final m in ybPageSlice(_people, _page, _pageSize))
                    YbListRow(
                      key: ValueKey('undang-${m.name}'),
                      leading: YbAvatar(
                        m.initials,
                        size: 36,
                        photoPath: m.photoPath,
                      ),
                      title: m.name,
                      subtitle: declined.contains(m.account)
                          ? 'Menolak ajakan'
                          : (m.whatsapp ?? '').isEmpty
                          ? m.typeShort
                          : displayWhatsapp(m.whatsapp!),
                      tag: _InviteButton(
                        sent: waiting.contains(m.account),
                        sending: _sending == m.id,
                        onPressed: _sending == null ? () => _invite(m) : null,
                      ),
                    ),
                ],
              ),
              if (pageCount > 1) ...[
                const SizedBox(height: 14),
                Center(
                  child: YbPager(
                    page: _page,
                    pageCount: pageCount,
                    onChanged: (p) => setState(() => _page = p),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Tombol undang satu member. Tempatnya tetap sama besar selama dan setelah
/// dikirim, supaya baris lain tidak bergeser.
class _InviteButton extends StatelessWidget {
  const _InviteButton({
    required this.sent,
    required this.sending,
    required this.onPressed,
  });

  final bool sent;
  final bool sending;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Stack(
    // Di layar kecil tombolnya ada di bawah nama, jadi rata kiri dengannya.
    alignment: ybCompact(context)
        ? Alignment.centerLeft
        : Alignment.centerRight,
    children: [
      Visibility(
        visible: !sent && !sending,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: OutlinedButton(
          style: YbButtons.small,
          onPressed: onPressed,
          child: const Text('Undang'),
        ),
      ),
      // Selalu ikut diukur, supaya lebarnya sama sebelum dan sesudah dikirim.
      Visibility(
        visible: sent,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Text('Menunggu jawaban', style: YbText.label()),
      ),
      if (sending)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: YbLoading(radius: 10),
        ),
    ],
  );
}

/// K20 Lihat sebagai member: pilih member untuk dipratinjau.
class MemberPreviewPickPage extends ConsumerWidget {
  const MemberPreviewPickPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = [...ref.watch(manageProvider).members]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Lihat sebagai member'),
        body: SafeArea(
          child: members.isEmpty
              ? YbCourtEmpty(
                  title: 'Belum ada member',
                  message: 'Tambah member dulu, lalu lihat PB dari sisinya.',
                  actionLabel: 'Tambah member',
                  onAction: () => context.push('/member/baru'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    Text(
                      'Hanya melihat jadwal dan iurannya.',
                      style: YbText.body(color: YbColors.muted),
                    ),
                    const SizedBox(height: 8),
                    YbPagedGroup(
                      flat: true,
                      items: members,
                      itemBuilder: (m) => YbListRow(
                        flat: true,
                        leading: YbAvatar(
                          m.initials,
                          size: 36,
                          photoPath: m.photoPath,
                        ),
                        title: m.name,
                        subtitle: m.typeShort,
                        onTap: () =>
                            context.push('/kelola/lihat-member/${m.id}'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Halaman PB dari sisi satu member. Pengurus hanya melihat: menjawab dan
/// membayar tetap urusan membernya sendiri.
class MemberPreviewPage extends ConsumerWidget {
  const MemberPreviewPage({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final pb = state.pb;
    final member = state.memberById(memberId);
    if (pb == null || member == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Lihat sebagai member'),
          body: YbCourtEmpty(
            title: 'Member ini sudah tidak ada',
            message: 'Mungkin sudah dikeluarkan. Pilih member lain.',
            actionLabel: 'Kembali',
            onAction: () => context.pop(),
          ),
        ),
      );
    }
    final first = member.name.split(' ').first;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LookingBand(first),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: YbNightLayout(
                header: YbNightHeader(
                  title: 'Sebagai $first',
                  trailing: YbNightTextButton(
                    label: 'Info PB',
                    onPressed: () => context.push('/pb/${pb.id}'),
                  ),
                ),
                body: Builder(
                  builder: (context) => ListView(
                    padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                    children: [
                      ClubMemberPreview(
                        pb: pb,
                        memberId: member.id,
                        events: state.events,
                        now: ref.watch(nowProvider)(),
                        system: state.duesSystem,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pita biru muda di paling atas layar selama melihat PB sebagai member.
class _LookingBand extends StatelessWidget {
  const _LookingBand(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: ybOverlay(lightStatus: YbColors.isDark, lightNav: YbColors.isDark),
    child: ColoredBox(
      color: YbColors.primarySoft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 8,
          20,
          12,
        ),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined, size: 21, color: YbColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Hanya melihat. $name sendiri yang menjawab dan membayar.',
                style: YbText.body(size: 13),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
