import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/level_bar.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/pages/level_guide.dart' show levelMeanings;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'join_requests_section.dart';
import 'manage_controls.dart';
import 'pb_picker.dart';
import 'manage_widgets.dart';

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

    void pick(MemberType? type) => setState(() {
      _type = type;
      _page = 0;
    });
    final state = ref.watch(manageProvider);

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Member',
        back: false,
        flush: all.isNotEmpty,
        trailing: YbNightPill(
          key: TourKeys.membersAdd,
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: () => context.push('/member/baru'),
        ),
        bottom: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerLeft, child: PbSwitcher()),
            if (all.isNotEmpty) ...[
              const SizedBox(height: 6),
              YbNightSearch(
                controller: _search,
                hint: 'Cari nama member',
                onChanged: (_) => setState(() => _page = 0),
              ),
              const SizedBox(height: 6),
              YbNightSegmented<MemberType?>(
                options: [
                  (null, 'Semua ${all.length}'),
                  (MemberType.tetap, 'Tetap ${count(MemberType.tetap)}'),
                  (
                    MemberType.insidental,
                    'Insidental ${count(MemberType.insidental)}',
                  ),
                ],
                selected: _type,
                onChanged: pick,
              ),
            ],
          ],
        ),
      ),
      body: all.isEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const JoinRequestsSection(),
                Expanded(
                  child: ref.watch(manageLoadErrorProvider) != null
                      ? const ManageLoadFailed()
                      : YbCourtEmpty(
                          title: 'Belum ada member',
                          message:
                              'Tambah satu per satu, atau tempel daftar lama '
                              'dari chat supaya langsung terisi.',
                          children: [
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              style: YbButtons.blue,
                              onPressed: () => context.push('/impor'),
                              icon: const Icon(Icons.upload_outlined, size: 20),
                              label: const Text('Impor catatan'),
                            ),
                          ],
                        ),
                ),
              ],
            )
          : ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: [
                const JoinRequestsSection(),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      q.isEmpty
                          ? 'Belum ada member '
                                '${_type == MemberType.tetap ? 'tetap' : 'insidental'}.'
                          : 'Tidak ada member bernama "${_search.text.trim()}".',
                      textAlign: TextAlign.center,
                      style: YbText.body(color: YbColors.muted),
                    ),
                  ),
                for (final m in ybPageSlice(shown, _page, _pageSize))
                  MemberRow(
                    member: m,
                    note: m.level == null
                        ? '${m.typeShort}, level belum diisi'
                        : m.typeShort,
                    trailing: duesTag(state.duesOf(m.id)),
                    onTap: () => context.push('/member/${m.id}'),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: YbFlatList(
                    children: [
                      YbListRow(
                        flat: true,
                        icon: Icons.upload_outlined,
                        title: 'Impor catatan',
                        subtitle: 'Dari WhatsApp atau Sheets',
                        onTap: () => context.push('/impor'),
                      ),
                      YbListRow(
                        flat: true,
                        icon: Icons.fact_check_outlined,
                        title: 'Rekap kehadiran',
                        subtitle: 'PB Plus',
                        onTap: () => context.push('/kelola/rekap-kehadiran'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// "Lunas" atau "Belum lunas" dari semua iuran member. Null kalau belum pernah
/// ditagih.
Widget? duesTag(({int owed, bool billed}) dues) => !dues.billed
    ? null
    : dues.owed > 0
    ? const YbTag('Belum lunas', tone: YbTagTone.warning, pill: true)
    : const YbTag('Lunas', tone: YbTagTone.success, pill: true);

/// K6 Tambah / detail member. [memberId] null berarti menambah baru.
class MemberFormPage extends ConsumerStatefulWidget {
  const MemberFormPage({super.key, this.memberId});

  final String? memberId;

  @override
  ConsumerState<MemberFormPage> createState() => _MemberFormPageState();
}

class _MemberFormPageState extends ConsumerState<MemberFormPage> {
  /// Ada isian yang diubah dan belum disimpan.
  var _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  final _form = GlobalKey<FormState>();
  var _saving = false;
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

  /// Foto member yang punya akun mengikuti foto profilnya, jadi selalu
  /// dibaca dari data terbaru dan tidak bisa diubah pengurus.
  bool get _photoFromAccount => _original?.account != null;

  String? _accountPhoto(ManageState s) =>
      s.memberById(_original!.id)?.photoPath;

  @override
  void dispose() {
    _name.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_original == null) {
      // Pemeriksaan paket bertanya ke server, jadi tombolnya dikunci dulu
      // supaya tekanan kedua tidak menambah member yang sama.
      _saving = true;
      final allowed = await ensureCanAddMembers(context, ref);
      if (!mounted) return;
      if (!allowed) {
        _saving = false;
        return;
      }
    }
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
          photoPath: _photoFromAccount
              ? _accountPhoto(ref.read(manageProvider))
              : _photoPath,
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
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbNightHeader(title: 'Detail member'),
            Expanded(
              child: YbCourtEmpty(
                title: 'Member ini sudah tidak ada',
                message: 'Mungkin sudah dihapus. Kembali ke daftar member.',
                actionLabel: 'Kembali',
                onAction: () => context.pop(),
              ),
            ),
          ],
        ),
      );
    }

    final accountPhoto = _photoFromAccount
        ? ref.watch(manageProvider.select(_accountPhoto))
        : null;
    final type = _type == MemberType.tetap ? 'Tetap' : 'Insidental';
    final header = YbNightHeader(
      title: editing ? 'Detail member' : 'Tambah member',
      trailing: editing
          ? YbNightIconButton(
              icon: YbDeleteButton.icon,
              tooltip: 'Hapus member',
              color: YbPalette.dark.error,
              onPressed: _delete,
            )
          : null,
      bottom: DefaultTextStyle.merge(
        textAlign: TextAlign.start,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ValueListenableBuilder(
              valueListenable: _name,
              builder: (_, value, _) => _MemberCard(
                name: value.text.trim(),
                level: _level,
                note: _photoFromAccount
                    ? '$type, foto mengikuti akunnya'
                    : type,
                photo: _photoFromAccount ? accountPhoto : _photoPath,
                onPhoto: _photoFromAccount ? null : _changePhoto,
              ),
            ),
            if (editing) ...[
              const SizedBox(height: 20),
              _MemberFacts(_original.id),
            ],
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    final form = YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => Form(
          key: _form,
          onChanged: () => _edit(() {}),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              ybScrollBottom(context, 20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YbCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledField(
                        label: 'Nama lengkap',
                        child: TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: 'Misal: Andi Wijaya',
                          ),
                          autovalidateMode:
                              AutovalidateMode.onUserInteractionIfError,
                          validator: _nameError,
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
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9+ -]'),
                            ),
                          ],
                          decoration: const InputDecoration(
                            hintText: 'Misal: 0813 1111 2222',
                          ),
                          autovalidateMode:
                              AutovalidateMode.onUserInteractionIfError,
                          validator: (v) =>
                              (v ?? '').trim().isNotEmpty &&
                                  normalizeWhatsapp(v!) == null
                              ? 'Nomor belum benar, misalnya 0813 1111 2222.'
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                YbCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          const FieldLabel('Level'),
                          Text(switch (_level) {
                            final level? =>
                              '${level.label}, '
                                  '${levelMeanings[level]!.$1.toLowerCase()}',
                            null => 'Belum diisi',
                          }, style: YbText.label()),
                        ],
                      ),
                      const SizedBox(height: 4),
                      YbLevelBar(
                        selected: {?_level},
                        onTap: (level) => _edit(
                          () => _level = _level == level ? null : level,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const FieldLabel('Jenis member'),
                      const SizedBox(height: 8),
                      YbSegmented<MemberType>(
                        options: const [
                          (MemberType.tetap, 'Tetap', null),
                          (MemberType.insidental, 'Insidental', null),
                        ],
                        selected: _type,
                        onChanged: (type) {
                          if (_type != type) _edit(() => _type = type);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bar: BottomActionBar(
        form: true,
        children: [
          Expanded(
            child: FilledButton(onPressed: _save, child: const Text('Simpan')),
          ),
        ],
      ),
    );
    return DiscardGuard(
      dirty: _dirty,
      child: Scaffold(
        body: YbNightLayout(header: header, body: form),
      ),
    );
  }

  String? _nameError(String? v) {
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
        ? 'Sudah ada member dengan nama ini. Tambahkan pembeda, misalnya nama '
              'belakang.'
        : null;
  }

  Future<void> _changePhoto() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Foto member',
      current: _photoPath,
    );
    if (change != null && mounted) _edit(() => _photoPath = change.path);
  }
}

/// Kartu member di kepala halaman: foto atau inisial, levelnya besar di
/// sampingnya, lalu nama dan jenisnya.
class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.name,
    required this.level,
    required this.note,
    required this.photo,
    required this.onPhoto,
  });

  /// Kosong kalau namanya belum diisi.
  final String name;
  final Level? level;
  final String note;
  final String? photo;

  /// Null: fotonya tidak bisa diganti dari sini.
  final VoidCallback? onPhoto;

  @override
  Widget build(BuildContext context) {
    final initials = initialsOf(name);
    final fresh = name.isEmpty;
    final face = ColoredBox(
      color: fresh ? YbBrand.nightPending : ybAvatarColor(initials),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Center(
          child: fresh
              ? Icon(
                  Icons.person_outline_rounded,
                  size: 62,
                  color: YbColors.onNight.withValues(alpha: 0.8),
                )
              : Text(
                  initials,
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 50, color: YbColors.onAccent),
                ),
        ),
      ),
    );
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(YbRadius.lg),
      child: SizedBox(
        width: 186,
        height: 128,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 118,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (photo == null)
                    face
                  else
                    YbPhoto(path: photo, fallback: face),
                  if (onPhoto != null)
                    Positioned(
                      left: 7,
                      bottom: 7,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.photo_camera_outlined,
                          size: 17,
                          color: YbPalette.light.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: fresh ? YbColors.accent : Colors.white,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Level',
                      textScaler: TextScaler.noScaling,
                      style: YbText.body(
                        size: 12.5,
                        weight: FontWeight.w600,
                        color: YbColors.onAccent,
                      ),
                    ),
                    Text(
                      level?.label ?? '–',
                      textScaler: TextScaler.noScaling,
                      style: YbText.score(size: 70, color: YbColors.onAccent),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final tappable = onPhoto == null
        ? ExcludeSemantics(child: card)
        : Tooltip(
            message: photo == null ? 'Tambah foto member' : 'Ubah foto member',
            child: Semantics(
              button: true,
              label: photo == null ? 'Tambah foto member' : 'Ubah foto member',
              excludeSemantics: true,
              onTap: onPhoto,
              child: GestureDetector(onTap: onPhoto, child: card),
            ),
          );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        YbFitText(
          fresh ? 'Member baru' : name,
          style: YbText.display(size: 25, color: YbColors.onNight),
          minSize: 13,
          maxLines: 4,
        ),
        const SizedBox(height: 2),
        Text(note, style: YbText.body(size: 14, color: YbBrand.nightMuted)),
      ],
    );
    if (ybNarrow(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [tappable, const SizedBox(height: 12), text],
      );
    }
    return Row(
      children: [
        tappable,
        const SizedBox(width: 16),
        Expanded(child: text),
      ],
    );
  }
}

/// Tiga hal tentang member: iuran yang belum lunas, kapan terakhir hadir, dan
/// jawabannya untuk sesi berikutnya.
class _MemberFacts extends ConsumerWidget {
  const _MemberFacts(this.memberId);

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final dues = state.duesOf(memberId);
    final last = state
        .past(now)
        .where((e) => e.attendees.contains(memberId))
        .firstOrNull;
    final next = state.upcoming(now).firstOrNull;
    final facts = [
      if (dues.owed > 0)
        (
          formatRupiahShort(dues.owed).replaceFirst('Rp', ''),
          'belum lunas',
          YbBrand.dueLate,
        )
      else if (dues.billed)
        ('Lunas', 'semua iuran', YbColors.onNight),
      (
        last == null ? 'Belum' : formatDayMonth(last.start),
        last == null ? 'pernah hadir' : 'terakhir hadir',
        YbColors.onNight,
      ),
      if (next != null)
        (
          formatDayMonth(next.start),
          switch (next.rsvps[memberId]) {
            Rsvp.ikut => 'ikut main',
            Rsvp.tidak => 'tidak ikut',
            Rsvp.tunggu => 'daftar tunggu',
            null => 'belum jawab',
          },
          YbColors.onNight,
        ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        for (final (value, label, color) in facts)
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(left: 11),
              decoration: const BoxDecoration(
                border: Border(
                  left: BorderSide(color: YbBrand.nightLine, width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: YbText.score(size: 23, color: color),
                    ),
                  ),
                  YbFitText(
                    label,
                    style: YbText.body(size: 12.5, color: YbBrand.nightMuted),
                    minSize: 11,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
