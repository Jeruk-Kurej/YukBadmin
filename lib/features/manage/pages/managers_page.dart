import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../../core/widgets/fit_text.dart';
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
    final note = state.coManagers.isEmpty
        ? 'Baru kamu sendiri. Ajak rekan supaya lebih ringan.'
        : owner && state.coManagers.any((c) => c.pending && c.account != null)
        ? 'Mereka tinggal menekan Terima di Beranda.'
        : null;
    // Dijaga hidup supaya status paket sudah ada saat tombol Undang ditekan.
    ref.watch(pbPlusStatusProvider);
    String? photoOf(String? account) => account == null
        ? null
        : state.members
              .where((m) => m.account == account)
              .firstOrNull
              ?.photoPath;

    /// Baris untuk akun ini sendiri.
    Widget me(String role, String whatsapp) => _Person(
      initials: user?.initials ?? '?',
      photo: ref.watch(avatarProvider) ?? photoOf(myKey),
      name: user?.name ?? pb.manager.name,
      whatsapp: whatsapp,
      you: true,
      status: Text(
        'Kamu · $role',
        style: YbText.body(size: 14, weight: FontWeight.w600),
      ),
    );

    return Scaffold(
      // Bar bawah kaca: isi lewat di baliknya.
      extendBody: true,
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Pengurus PB'),
        body: SafeArea(
          bottom: false,
          // Builder: jarak bawah dibaca di dalam Scaffold (sudah termasuk bar).
          child: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
              children: [
                YbGroup(
                  look: YbCardLook.edged,
                  children: [
                    if (owner)
                      me('Pemilik', pb.manager.whatsapp)
                    else
                      _Person(
                        initials: initialsOf(pb.manager.name),
                        name: pb.manager.name,
                        whatsapp: pb.manager.whatsapp,
                        status: Text(
                          'Pemilik',
                          style: YbText.body(size: 14, weight: FontWeight.w600),
                        ),
                      ),
                    for (final c in state.coManagers)
                      if (!owner && c.account == myKey)
                        me('Pengurus', c.whatsapp)
                      else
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
                  ],
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      note,
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ),
                const SizedBox(height: 28),
                const YbSectionTitle('Siapa bisa apa'),
                const SizedBox(height: 10),
                const _AccessTable(),
                const SizedBox(height: 28),
                if (!owner)
                  _Leave(pb)
                else if (pb.deleteAt case final at?)
                  ClosingCard(
                    what: 'PB ini',
                    deleteAt: at,
                    onCancel: () =>
                        ref.read(moderationDeskProvider).cancelClosePb(pb.id),
                  )
                else ...[
                  HandOverPb(pb),
                  const SizedBox(height: 12),
                  YbGroup(
                    children: [
                      YbListRow(
                        icon: YbDeleteButton.icon,
                        iconTone: YbTagTone.error,
                        title: 'Hapus PB',
                        subtitle: 'Bisa dibatalkan selama 7 hari.',
                        onTap: () => context.push('/kelola/hapus-pb'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: owner
          ? BottomActionBar(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openInvite(context, ref),
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
                    label: const Text('Undang pengurus'),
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

/// Satu orang di daftar pengurus.
class _Person extends StatelessWidget {
  const _Person({
    required this.initials,
    this.photo,
    required this.name,
    required this.whatsapp,
    required this.status,
    this.you = false,
    this.action,
  });

  final String initials;
  final String? photo;
  final String name;
  final String whatsapp;
  final Widget status;
  final bool you;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 12, action == null ? 16 : 4, 12),
    child: Row(
      children: [
        YbAvatar(initials, accent: you, photoPath: photo),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: YbText.body(size: 16, weight: FontWeight.w600)),
              Text(
                whatsapp.isEmpty
                    ? 'Nomor WhatsApp belum diisi'
                    : displayWhatsapp(whatsapp),
                style: YbText.label(),
              ),
              const SizedBox(height: 4),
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

/// Hak tiap peran. Lajurnya makin ke kanan makin banyak centangnya, jadi
/// bedanya terbaca tanpa kalimat panjang.
class _AccessTable extends StatelessWidget {
  const _AccessTable();

  static const _roles = ['Member', 'Pengurus', 'Pemilik'];

  /// Isi baris: berapa peran pertama yang belum boleh.
  static const _rows = [
    ('Melihat jadwal dan iurannya sendiri', 0),
    ('Mengubah profil PB, member, jadwal, kehadiran, dan iuran', 1),
    ('Mengundang dan mengeluarkan pengurus', 2),
    ('Menyerahkan dan menghapus PB', 2),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final column = math.max(57.0, box.maxWidth * 0.19);
      final head = YbText.body(size: 13, weight: FontWeight.w600);
      final headSize = ybFitSize(context, _roles, head, column - 2, min: 10);
      Widget cell(Widget child) => SizedBox(
        width: column,
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      );
      // Layar kecil: tulisannya di atas, centangnya di bawah kolomnya.
      final stacked =
          box.maxWidth - 20 - column * _roles.length < ybWithText(context, 96);
      return YbCard(
        look: YbCardLook.edged,
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Row(
                  children: [
                    const Spacer(),
                    for (final role in _roles)
                      cell(
                        Text(
                          role,
                          softWrap: false,
                          textScaler: TextScaler.noScaling,
                          style: head.copyWith(fontSize: headSize),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            for (final (what, locked) in _rows) ...[
              Divider(height: 1, color: YbColors.line),
              Semantics(
                label: '$what: ${_roles.skip(locked).join(', ')}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (stacked) ...[
                        Text(what, style: YbText.body(size: 14)),
                        const SizedBox(height: 4),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: stacked
                                ? const SizedBox()
                                : Text(what, style: YbText.body(size: 14)),
                          ),
                          for (var i = 0; i < _roles.length; i++)
                            cell(
                              i < locked
                                  ? Text(
                                      '–',
                                      style: YbText.body(color: YbColors.muted),
                                    )
                                  : Icon(
                                      Icons.check_rounded,
                                      size: 22,
                                      color: YbColors.success,
                                    ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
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
  final _sent = <String>{};
  String? _sending;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = ref.read(manageProvider);
    final me = ref.read(myUserKeyProvider);
    final asked = {
      for (final c in state.coManagers)
        if (!c.declined) c.account,
    };
    _people = [
      for (final m in state.members)
        if (m.account != null && m.account != me && !asked.contains(m.account))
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
      _sent.add(member.id);
    } on RequestFailure catch (error) {
      _error = error.message;
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final declined = {
      for (final c in ref.watch(manageProvider).coManagers)
        if (c.declined) c.account,
    };
    final pageCount = ybPageCount(_people.length, _pageSize);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Undang pengurus', style: YbText.display(size: 20)),
            if (_people.isEmpty) ...[
              const SizedBox(height: 12),
              const YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.person_search_outlined,
                title: 'Belum ada member yang punya akun',
                message: 'Minta rekanmu gabung PB ini lewat app dulu.',
              ),
            ] else ...[
              const SizedBox(height: 4),
              Text(
                'Hanya member yang sudah punya akun.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              if (_error case final error?) FieldError(error),
              const SizedBox(height: 12),
              YbGroup(
                look: YbCardLook.edged,
                children: [
                  for (final m in ybPageSlice(_people, _page, _pageSize))
                    YbListRow(
                      key: ValueKey('undang-${m.name}'),
                      leading: YbAvatar(
                        m.initials,
                        size: 40,
                        photoPath: m.photoPath,
                      ),
                      title: m.name,
                      subtitle: declined.contains(m.account)
                          ? 'Menolak ajakan'
                          : m.typeShort,
                      tag: _InviteButton(
                        sent: _sent.contains(m.id),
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
    alignment: ybCompact(context) ? Alignment.centerLeft : Alignment.center,
    children: [
      Visibility(
        visible: !sent && !sending,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: onPressed,
          child: const Text('Undang'),
        ),
      ),
      if (sent)
        const YbStatusText('Diundang', tone: YbTagTone.success)
      else if (sending)
        const YbLoading(radius: 10),
    ],
  );
}

/// K20 Lihat sebagai member: pilih member untuk dipratinjau.
class MemberPreviewPickPage extends ConsumerStatefulWidget {
  const MemberPreviewPickPage({super.key});

  @override
  ConsumerState<MemberPreviewPickPage> createState() =>
      _MemberPreviewPickPageState();
}

class _MemberPreviewPickPageState extends ConsumerState<MemberPreviewPickPage> {
  static const _pageSize = 10;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final members = [...ref.watch(manageProvider).members]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final pageCount = ybPageCount(members.length, _pageSize);
    if (_page >= pageCount) _page = pageCount - 1;

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Lihat sebagai member'),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(
                'Pilih member untuk melihat jadwal dan iuran dari sisi mereka. Member tidak bisa mengubah data, hanya menjawab ikut dan mengirim bukti transfer.',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
              const SizedBox(height: 14),
              if (members.isEmpty)
                YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.people_outline_rounded,
                  title: 'Belum ada member',
                  message: 'Tambah member dulu, lalu lihat halaman PB dari sisi mereka.',
                  actionLabel: 'Tambah member',
                  onAction: () => context.push('/member/baru'),
                ),
              if (members.isNotEmpty)
                YbGroup(
                  look: YbCardLook.edged,
                  children: [
                    for (final m in ybPageSlice(members, _page, _pageSize))
                      YbListRow(
                        leading: YbAvatar(m.initials, photoPath: m.photoPath),
                        title: m.name,
                        subtitle: m.typeShort,
                        onTap: () =>
                            context.push('/kelola/lihat-member/${m.id}'),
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
          ),
        ),
      ),
    );
  }
}

/// Pratinjau halaman PB dari sisi satu member (tampilan sama dengan P19).
class MemberPreviewPage extends ConsumerWidget {
  const MemberPreviewPage({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final pb = state.pb;
    final member = state.memberById(memberId);
    final now = ref.watch(nowProvider)();
    final notifier = ref.read(manageProvider.notifier);

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: member == null
              ? 'Lihat sebagai member'
              : 'Sebagai ${member.name.split(' ').first}',
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              if (pb == null || member == null)
                YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.person_off_outlined,
                  title: 'Member ini sudah tidak ada',
                  message: 'Mungkin sudah dihapus. Pilih member lain.',
                  actionLabel: 'Kembali',
                  onAction: () => context.pop(),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: YbColors.primarySoft,
                    borderRadius: BorderRadius.circular(YbRadius.md),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 18,
                        color: YbColors.primaryDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Begini ${pb.name} terlihat oleh ${member.name}. Jawaban dan bukti yang kamu isi di sini dicatat atas nama ${member.name.split(' ').first}.',
                          style: YbText.label(color: YbColors.primaryDark),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(pb.name, style: YbText.display(size: 22)),
                const SizedBox(height: 8),
                ClubMemberView(
                  pb: pb,
                  memberId: member.id,
                  type: member.type,
                  events: state.events,
                  now: now,
                  showContact: false,
                  onRsvp: (eventId, r) async {
                    notifier.setRsvp(eventId, member.id, r);
                    return true;
                  },
                  onProof: (eventIds, path) async {
                    for (final id in eventIds) {
                      notifier.submitProof(id, member.id, path);
                    }
                    return true;
                  },
                  onRefundRequest: (eventId, reason) async {
                    notifier.requestRefund(eventId, member.id, reason);
                    return true;
                  },
                  onJoinPaid: (eventId, path) async =>
                      notifier.joinPaid(eventId, member.id, path),
                  system: state.duesSystem,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
