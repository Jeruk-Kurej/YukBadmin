import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../club/pages/club_view.dart';
import '../../pb/state/providers.dart';
import '../../pb_plus/pb_plus_models.dart';
import '../../pb_plus/pb_plus_providers.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart';

/// Pesan undangan pengurus yang dikirim lewat WhatsApp.
String coManagerInviteMessage(String name, String pbName) =>
    'Halo ${name.split(' ').first}, kamu diundang jadi pengurus $pbName di YukBadmin. '
    'Buka YukBadmin dan masuk dengan nomor WhatsApp ini untuk menerima undangan.';

/// K17 Pengurus PB: pemilik dan pengurus lain yang ikut mengelola.
class ManagersPage extends ConsumerWidget {
  const ManagersPage({super.key});

  Future<void> _resend(
    BuildContext context,
    String pbName,
    CoManager manager,
  ) async {
    final ok = await openWhatsApp(
      manager.whatsapp,
      coManagerInviteMessage(manager.name, pbName),
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'WhatsApp tidak bisa dibuka. Pastikan WhatsApp terpasang, lalu coba lagi.',
          ),
        ),
      );
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    CoManager manager,
  ) async {
    final ok = await confirmDestructive(
      context,
      title: manager.status == CoManagerStatus.diundang
          ? 'Batalkan undangan ${manager.name}?'
          : 'Keluarkan ${manager.name}?',
      message: manager.status == CoManagerStatus.diundang
          ? 'Tautan undangan yang sudah terkirim tidak bisa dipakai lagi.'
          : '${manager.name} tidak bisa lagi mengubah data PB. Data yang sudah dicatatnya tetap tersimpan.',
      confirmLabel: manager.status == CoManagerStatus.diundang
          ? 'Batalkan undangan'
          : 'Keluarkan pengurus',
      cancelLabel: manager.status == CoManagerStatus.diundang
          ? 'Biarkan undangan'
          : 'Batal',
    );
    if (ok) ref.read(manageProvider.notifier).removeCoManager(manager.id);
  }

  /// Membuka undangan pengurus, atau menjelaskan batas pengurus paket PB
  /// kalau sudah penuh. Pemilik dihitung sebagai satu pengurus.
  Future<void> _openInvite(BuildContext context, WidgetRef ref) async {
    // Status tidak terbaca (misalnya tanpa koneksi): undangan tetap boleh,
    // server yang menjadi penjaga terakhir.
    final status = await ref
        .read(pbPlusStatusProvider.future)
        .then<PbPlusStatus?>((v) => v, onError: (_) => null);
    if (!context.mounted) return;
    final total = 1 + ref.read(manageProvider).coManagers.length;
    if (status != null && total >= status.maxManagers) {
      final plus = status.plus;
      final open = await showDialog<bool>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.4),
        builder: (context) => YbAlertCard(
          title: Text(plus ? 'Pengurus sudah penuh' : 'Pengurus tambahan'),
          content: Text(
            plus
                ? 'PB Plus bisa punya sampai ${status.maxManagers} pengurus. '
                      'Keluarkan satu pengurus kalau mau mengundang yang lain.'
                : 'PB Gratis punya ${status.maxManagers} pengurus. Naik ke '
                      'PB Plus untuk mengundang sampai '
                      '${status.config.managersPlus} pengurus.',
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
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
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
    // Dijaga hidup supaya status paket sudah ada saat tombol Undang ditekan.
    ref.watch(pbPlusStatusProvider);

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
                    _Person(
                      initials: user?.initials ?? '?',
                      name: user?.name ?? pb.manager.name,
                      whatsapp: pb.manager.whatsapp,
                      you: true,
                      status: Text(
                        'Kamu · ${ref.watch(myPbsProvider).where((p) => p.id == pb.id).firstOrNull?.roleLabel ?? 'Pemilik'}',
                        style: YbText.body(size: 14, weight: FontWeight.w600),
                      ),
                    ),
                    for (final c in state.coManagers)
                      _Person(
                        initials: c.initials,
                        name: c.name,
                        whatsapp: c.whatsapp,
                        status: c.status == CoManagerStatus.aktif
                            ? const YbStatusText(
                                'Aktif',
                                tone: YbTagTone.success,
                              )
                            : const YbStatusText(
                                'Menunggu diterima',
                                tone: YbTagTone.neutral,
                              ),
                        actions: [
                          if (c.status == CoManagerStatus.diundang)
                            IconButton(
                              tooltip: 'Kirim ulang undangan ke ${c.name}',
                              onPressed: () => _resend(context, pb.name, c),
                              icon: Icon(
                                Icons.send_outlined,
                                size: 20,
                                color: YbColors.ink,
                              ),
                            ),
                          IconButton(
                            tooltip: c.status == CoManagerStatus.diundang
                                ? 'Batalkan undangan ${c.name}'
                                : 'Keluarkan ${c.name}',
                            onPressed: () => _remove(context, ref, c),
                            icon: Icon(
                              Icons.person_remove_outlined,
                              size: 20,
                              color: YbColors.muted,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (state.coManagers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Belum ada pengurus lain. Undang rekanmu supaya pencatatan tidak bergantung pada satu orang.',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ),
                const SizedBox(height: 28),
                const YbSectionTitle('Siapa bisa apa'),
                const SizedBox(height: 10),
                const _AccessTable(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _openInvite(context, ref),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
              label: const Text('Undang pengurus'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu orang di daftar pengurus.
class _Person extends StatelessWidget {
  const _Person({
    required this.initials,
    required this.name,
    required this.whatsapp,
    required this.status,
    this.you = false,
    this.actions = const [],
  });

  final String initials;
  final String name;
  final String whatsapp;
  final Widget status;
  final bool you;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 12, actions.isEmpty ? 16 : 4, 12),
    child: Row(
      children: [
        YbAvatar(initials, accent: you),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: YbText.body(size: 16, weight: FontWeight.w600)),
              Text(displayWhatsapp(whatsapp), style: YbText.label()),
              const SizedBox(height: 4),
              status,
            ],
          ),
        ),
        ...actions,
      ],
    ),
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
          box.maxWidth - 20 - column * _roles.length <
          MediaQuery.textScalerOf(context).scale(96);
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

/// K18 Undang pengurus.
class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet();

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _whatsapp = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  String? _whatsappError(String? input) {
    final number = normalizeWhatsapp(input ?? '');
    if (number == null) {
      return 'Isi nomor ponsel yang benar, misalnya 0812 3456 7890.';
    }
    final state = ref.read(manageProvider);
    if (number == state.pb?.manager.whatsapp ||
        state.coManagers.any((c) => c.whatsapp == number)) {
      return 'Nomor ini sudah terdaftar sebagai pengurus.';
    }
    return null;
  }

  Future<void> _invite() async {
    if (!_form.currentState!.validate()) return;
    final pbName = ref.read(manageProvider).pb?.name ?? 'PB';
    final manager = ref
        .read(manageProvider.notifier)
        .inviteCoManager(
          name: _name.text,
          whatsapp: normalizeWhatsapp(_whatsapp.text)!,
        );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    final ok = await openWhatsApp(
      manager.whatsapp,
      coManagerInviteMessage(manager.name, pbName),
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Undangan untuk ${manager.name} dicatat' : 'Undangan dicatat, tapi WhatsApp tidak bisa dibuka. Kirim ulang dari daftar pengurus.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Undang pengurus', style: YbText.display(size: 22)),
              const SizedBox(height: 6),
              Text(
                'Undangan dikirim lewat WhatsApp. Setelah diterima, dia bisa ikut mencatat member, kehadiran, dan iuran.',
                style: YbText.label(),
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Nama',
                child: TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Isi nama pengurus, minimal 2 huruf.'
                      : null,
                ),
              ),
              LabeledField(
                label: 'Nomor WhatsApp',
                child: TextFormField(
                  controller: _whatsapp,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
                  ],
                  decoration: const InputDecoration(
                    hintText: 'Misal: 0812 3456 7890',
                  ),
                  validator: _whatsappError,
                ),
              ),
              FilledButton.icon(
                onPressed: _invite,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Kirim undangan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
                  icon: Icons.people_outline,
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
                  onRefundRequest: (eventId, reason) =>
                      notifier.requestRefund(eventId, member.id, reason),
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
