import '../../pb_plus/pb_plus_widgets.dart'
    show PlusRowTrailing, ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'join_requests_section.dart';
import 'pb_picker.dart';
import 'manage_widgets.dart';

YbTag memberTag(Member m) => YbTag(
  m.typeShort,
  tone: m.type == MemberType.tetap ? YbTagTone.primarySoft : YbTagTone.accent,
);

/// K5 Daftar member.
class MembersPage extends ConsumerStatefulWidget {
  const MembersPage({super.key});

  @override
  ConsumerState<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends ConsumerState<MembersPage> {
  final _search = TextEditingController();
  MemberType? _type;

  /// Member per halaman. Barisnya pendek, jadi sepuluh masih nyaman digulir.
  static const _pageSize = 10;
  int _page = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(manageProvider.select((s) => s.members));
    final q = _search.text.trim().toLowerCase();
    final shown =
        all
            .where((m) => _type == null || m.type == _type)
            .where((m) => q.isEmpty || m.name.toLowerCase().contains(q))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    int count(MemberType t) => all.where((m) => m.type == t).length;

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Member',
        back: false,
        trailing: YbNightPill(
          key: TourKeys.membersAdd,
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: () => context.push('/member/baru'),
        ),
        bottom: PbModeLine(
          detail: all.isEmpty ? null : '${all.length} member tercatat',
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            const JoinRequestsSection(),
            if (all.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.people_outline,
                title: 'Belum ada member',
                message: 'Tambah satu per satu, atau tempel daftar lama dari chat supaya langsung terisi.',
                actionLabel: 'Impor dari catatan',
                onAction: () => context.push('/impor'),
              )
            else ...[
              TextField(
                controller: _search,
                onChanged: (_) => setState(() => _page = 0),
                style: YbText.body(size: 15),
                decoration: InputDecoration(
                  hintText: 'Cari nama member',
                  prefixIcon: Icon(Icons.search_rounded, color: YbColors.muted),
                  filled: true,
                  fillColor: YbColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  YbChoiceChip(
                    label: 'Semua ${all.length}',
                    selected: _type == null,
                    onTap: () => setState(() {
                      _type = null;
                      _page = 0;
                    }),
                  ),
                  YbChoiceChip(
                    label: 'Tetap ${count(MemberType.tetap)}',
                    selected: _type == MemberType.tetap,
                    onTap: () => setState(() {
                      _type = MemberType.tetap;
                      _page = 0;
                    }),
                  ),
                  YbChoiceChip(
                    label: 'Insidental ${count(MemberType.insidental)}',
                    selected: _type == MemberType.insidental,
                    onTap: () => setState(() {
                      _type = MemberType.insidental;
                      _page = 0;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Tidak ada member yang cocok dengan pencarian ini.',
                    textAlign: TextAlign.center,
                    style: YbText.body(color: YbColors.muted),
                  ),
                ),
              if (shown.isNotEmpty)
                YbGroup(
                  look: YbCardLook.edged,
                  children: [
                    for (final m in ybPageSlice(shown, _page, _pageSize))
                      YbListRow(
                        leading: YbAvatar(
                          m.initials,
                          photoPath: m.photoPath,
                          size: 40,
                        ),
                        title: m.name,
                        subtitle: m.level == null
                            ? 'Level belum diisi'
                            : 'Level ${m.level!.label}',
                        trailing: memberTag(m),
                        onTap: () => context.push('/member/${m.id}'),
                      ),
                  ],
                ),
              if (shown.length > _pageSize) ...[
                const SizedBox(height: 14),
                Center(
                  child: YbPager(
                    page: _page,
                    pageCount: ybPageCount(shown.length, _pageSize),
                    onChanged: (p) => setState(() => _page = p),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => context.push('/impor'),
                icon: const Icon(Icons.upload_outlined, size: 20),
                label: const Text('Impor dari catatan'),
              ),
              const SizedBox(height: 16),
              YbGroup(
                look: YbCardLook.edged,
                children: [
                  YbListRow(
                    icon: Icons.fact_check_outlined,
                    title: 'Rekap kehadiran',
                    trailing: const PlusRowTrailing(),
                    subtitle: 'Berapa kali tiap member hadir',
                    onTap: () => context.push('/kelola/rekap-kehadiran'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// K6 Tambah / detail member. [memberId] null berarti menambah baru.
class MemberFormPage extends ConsumerStatefulWidget {
  const MemberFormPage({super.key, this.memberId});

  final String? memberId;

  @override
  ConsumerState<MemberFormPage> createState() => _MemberFormPageState();
}

class _MemberFormPageState extends ConsumerState<MemberFormPage> {
  final _form = GlobalKey<FormState>();
  late final Member? _original = widget.memberId == null
      ? null
      : ref.read(manageProvider).memberById(widget.memberId!);
  late final _name = TextEditingController(text: _original?.name ?? '');
  late final _whatsapp = TextEditingController(
    text: _original?.whatsapp == null
        ? ''
        : displayWhatsapp(_original!.whatsapp!),
  );
  late Level? _level = _original?.level;
  late MemberType _type = _original?.type ?? MemberType.tetap;
  late String? _photoPath = _original?.photoPath;

  @override
  void dispose() {
    _name.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_original == null && !await ensureCanAddMembers(context, ref)) return;
    if (!mounted) return;
    final notifier = ref.read(manageProvider.notifier);
    final number = _whatsapp.text.trim().isEmpty
        ? null
        : normalizeWhatsapp(_whatsapp.text);
    if (_original == null) {
      notifier.addMember(
        name: _name.text,
        type: _type,
        level: _level,
        whatsapp: number,
        photoPath: _photoPath,
      );
    } else {
      notifier.updateMember(
        Member(
          id: _original.id,
          name: _name.text.trim(),
          type: _type,
          level: _level,
          whatsapp: number,
          photoPath: _photoPath,
          // Tautan ke akun pemain tidak boleh hilang saat data diubah.
          account: _original.account,
        ),
      );
    }
    context.pop();
  }

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus ${_original!.name}?',
      message: 'Kehadiran dan tagihan belum lunas member ini ikut terhapus dan tidak bisa dikembalikan. Iuran yang sudah dibayar tetap tercatat.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    ref.read(manageProvider.notifier).removeMember(_original.id);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final editing = _original != null;
    if (widget.memberId != null && !editing) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Detail member'),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.person_off_outlined,
                    title: 'Member ini sudah tidak ada',
                    message: 'Mungkin sudah dihapus. Kembali ke daftar member.',
                    actionLabel: 'Kembali',
                    onAction: () => context.pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final form = SafeArea(
      bottom: false,
      child: YbGlassBottomLayout(
        // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
        body: Builder(
          builder: (context) => Form(
            key: _form,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                ybScrollBottom(context, 20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Detail member memakai kepala biru malam; form tambah
                  // tetap terang.
                  if (!editing) ...[
                    const YbFormHeader(
                      title: 'Tambah member',
                      subtitle: 'Member baru langsung masuk daftar PB.',
                    ),
                    const SizedBox(height: 20),
                  ],
                  Center(
                    child: Column(
                      children: [
                        PhotoCircle(
                          path: _photoPath,
                          tooltip: 'Ubah foto member',
                          fallback: ValueListenableBuilder(
                            valueListenable: _name,
                            builder: (_, value, _) =>
                                YbAvatar(initialsOf(value.text), size: 76),
                          ),
                          onTap: () async {
                            final change = await changePhoto(
                              context,
                              ref,
                              title: 'Foto member',
                              current: _photoPath,
                            );
                            if (change != null) {
                              setState(() => _photoPath = change.path);
                            }
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _photoPath == null ? 'Tambah foto' : 'Ubah foto',
                          style: YbText.label(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LabeledField(
                    label: 'Nama lengkap',
                    child: TextFormField(
                      controller: _name,
                      autofocus: !editing,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      validator: (v) {
                        final name = (v ?? '').trim();
                        if (name.length < 2) return 'Isi nama member.';
                        final taken = ref
                            .read(manageProvider)
                            .members
                            .any(
                              (m) =>
                                  m.id != _original?.id &&
                                  m.name.toLowerCase() == name.toLowerCase(),
                            );
                        return taken
                            ? 'Sudah ada member dengan nama ini. Tambahkan pembeda, misalnya nama belakang.'
                            : null;
                      },
                    ),
                  ),
                  LabeledField(
                    label: 'Nomor WhatsApp',
                    optional: true,
                    helper: 'Dipakai untuk mengirim pengingat iuran.',
                    child: TextFormField(
                      controller: _whatsapp,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
                      ],
                      decoration: const InputDecoration(
                        hintText: 'Misal: 0813 1111 2222',
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isNotEmpty &&
                              normalizeWhatsapp(v!) == null
                          ? 'Nomor belum benar, misalnya 0813 1111 2222.'
                          : null,
                    ),
                  ),
                  Text('Level', style: YbText.label()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final level in Level.values)
                        YbChoiceChip(
                          round: true,
                          label: level.label,
                          selected: _level == level,
                          onTap: () => setState(
                            () => _level = _level == level ? null : level,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('Jenis member', style: YbText.label()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in MemberType.values)
                        YbChoiceChip(
                          label: type == MemberType.tetap
                              ? 'Tetap'
                              : 'Insidental',
                          selected: _type == type,
                          onTap: () => setState(() => _type = type),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        bar: BottomActionBar(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _save,
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      body: editing
          ? YbNightLayout(
              header: YbNightHeader(
                title: 'Detail member',
                trailing: YbNightIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Hapus member',
                  onPressed: _delete,
                ),
              ),
              body: form,
            )
          : YbCollapsingTitle(title: 'Tambah member', back: true, child: form),
    );
  }
}
