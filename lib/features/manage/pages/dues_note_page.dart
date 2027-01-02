import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show MemberType;
import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;
import '../data/dues_note.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_controls.dart';
import 'manage_widgets.dart';
import 'note_input.dart';
import 'session_page.dart' show MissingSession;

/// Catat iuran satu sesi dari foto buku catatan atau daftar di grup. Nama
/// dicocokkan dengan member, lalu pengurus memeriksa sebelum menyimpan.
class DuesNotePage extends ConsumerStatefulWidget {
  const DuesNotePage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<DuesNotePage> createState() => _DuesNotePageState();
}

class _DuesNotePageState extends ConsumerState<DuesNotePage> {
  final _text = TextEditingController();
  late var _source = ref.read(photoNoteReaderProvider) == null
      ? NoteSource.chat
      : NoteSource.foto;

  /// Null berarti masih di langkah memasukkan catatan.
  List<DuesNoteEntry>? _entries;
  var _method = PayMethod.tunai;
  var _onlyReview = false;
  var _edited = false;
  var _page = 0;

  static const _pageSize = 10;
  static const _example =
      '1. Andi 40rb TF\n'
      '2. Bella 40rb tunai\n'
      '3. Cahyo lunas\n'
      '4. Dewi belum';

  bool get _hasNotes => _text.text.trim().isNotEmpty && _text.text != _example;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _match(List<ImportRow> rows) {
    final state = ref.read(manageProvider);
    final event = state.eventById(widget.eventId);
    if (event == null) return;
    setState(() {
      _entries = matchDuesNote(
        rows,
        state.members,
        event,
        event.feeFor(state.pb?.feePerSession ?? 0),
      );
      _edited = false;
      _onlyReview = false;
      _page = 0;
    });
  }

  /// Yang harus dilihat dulu di baris [i]: alasan dari pencocokan, atau orang
  /// yang sama sudah ada di baris sebelumnya.
  String? _problem(int i) {
    final entries = _entries!;
    final e = entries[i];
    if (e.reason != null) return e.reason;
    final twice = entries
        .take(i)
        .any(
          (o) => e.memberId == null
              ? o.memberId == null &&
                    o.name.toLowerCase() == e.name.toLowerCase()
              : o.memberId == e.memberId,
        );
    return twice ? 'Orang ini sudah ada di baris lain' : null;
  }

  int get _reviewCount =>
      [for (var i = 0; i < _entries!.length; i++) ?_problem(i)].length;

  Future<void> _edit(int index) async {
    final result = await showModalBottomSheet<DuesNoteEntry>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _EntrySheet(
        entry: _entries![index],
        method: _entries![index].method ?? _method,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _entries![index] = result;
      _edited = true;
    });
  }

  Future<void> _back() async {
    if (_edited && !await confirmDiscard(context)) return;
    if (mounted) setState(() => _entries = null);
  }

  Future<void> _onPop(bool didPop) async {
    if (didPop) return;
    if (_entries != null) return _back();
    final navigator = Navigator.of(context);
    if (await confirmDiscard(context) && navigator.mounted) navigator.pop();
  }

  Future<void> _save() async {
    final entries = _entries!;
    if (entries.any((e) => e.memberId == null) &&
        !await ensureCanAddMembers(context, ref)) {
      return;
    }
    if (!mounted) return;
    final saved = ref
        .read(manageProvider.notifier)
        .recordDuesNote(widget.eventId, entries, _method);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          [
            '${saved.dues} iuran dicatat',
            if (saved.members > 0) '${saved.members} member baru ditambahkan',
          ].join(', '),
        ),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final event = ref.watch(manageProvider).eventById(widget.eventId);
    if (event == null) return const MissingSession();
    final entries = _entries;
    return PopScope(
      canPop: entries == null && !_hasNotes,
      onPopInvokedWithResult: (didPop, _) => _onPop(didPop),
      child: Scaffold(
        body: YbNightLayout(
          // Tiap langkah mulai dari atas, dengan kepala halaman terbuka.
          key: ValueKey(entries == null),
          header: YbNightHeader(
            title: entries == null ? 'Catat dari foto' : 'Periksa hasil',
            onBack: entries == null ? null : _back,
            flush: true,
            bottom: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${event.title}, ${formatFullDate(event.start)}'),
                if (entries == null)
                  NoteSourceTabs(
                    selected: _source,
                    onChanged: (v) => setState(() => _source = v),
                  )
                else if (_reviewCount > 0 || _onlyReview)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: YbNightSegmented<bool>(
                      options: [
                        (false, 'Semua ${entries.length}'),
                        (true, 'Perlu dicek $_reviewCount'),
                      ],
                      selected: _onlyReview,
                      onChanged: (v) => setState(() {
                        _onlyReview = v;
                        _page = 0;
                      }),
                    ),
                  )
                else
                  const SizedBox(height: 14),
              ],
            ),
          ),
          body: SafeArea(
            bottom: false,
            child: entries == null
                ? NoteInput(
                    controller: _text,
                    source: _source,
                    onSource: (v) => setState(() => _source = v),
                    onTextChanged: () => setState(() {}),
                    onRows: _match,
                    label: 'Catatan iuran',
                    hint: 'Tempel daftar yang sudah bayar',
                    example: _example,
                    tips: const [
                      'Satu nama per baris',
                      'Tulis "lunas" atau "belum"',
                      '"TF" atau "tunai" ikut terbaca',
                    ],
                    photoTitle: 'Foto catatan iuran',
                  )
                : _review(event, entries),
          ),
        ),
      ),
    );
  }

  Widget _review(SessionEvent event, List<DuesNoteEntry> entries) {
    final state = ref.watch(manageProvider);
    final problems = [for (var i = 0; i < entries.length; i++) _problem(i)];
    final reviewCount = problems.nonNulls.length;
    final shown = [
      for (var i = 0; i < entries.length; i++)
        if (!_onlyReview || problems[i] != null) i,
    ];
    final pageCount = ybPageCount(shown.length, _pageSize);
    if (_page >= pageCount) _page = pageCount - 1;
    final saving = entries.where((e) => e.changes(event)).toList();
    final asksMethod = saving.any((e) => e.paid && e.method == null);

    return YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, ybScrollBottom(context, 20)),
          children: [
            if (asksMethod) ...[
              const FieldLabel('Kalau cara bayarnya tidak tertulis'),
              const SizedBox(height: 8),
              YbSegmented<PayMethod>(
                options: const [
                  (PayMethod.tunai, 'Tunai', null),
                  (PayMethod.transfer, 'Transfer', null),
                ],
                selected: _method,
                onChanged: (v) => setState(() => _method = v),
              ),
              const SizedBox(height: 20),
            ],
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Tidak ada baris yang perlu dicek.',
                  textAlign: TextAlign.center,
                  style: YbText.body(color: YbColors.muted),
                ),
              )
            else
              YbGroup(
                look: YbCardLook.soft,
                children: [
                  for (final i in ybPageSlice(shown, _page, _pageSize))
                    _EntryRow(
                      entry: entries[i],
                      member: state.memberById(entries[i].memberId ?? ''),
                      lock: duesNoteLock(event.dues[entries[i].memberId]),
                      method: entries[i].method ?? _method,
                      problem: problems[i],
                      onEdit: () => _edit(i),
                      onRemove: () => setState(() {
                        entries.removeAt(i);
                        _edited = true;
                        if (entries.isEmpty) _entries = null;
                      }),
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
            const SizedBox(height: 12),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: YbColors.ink),
              onPressed: _back,
              child: const Text('Ulangi dari awal'),
            ),
          ],
        ),
      ),
      bar: BottomActionBar(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: reviewCount > 0 || saving.isEmpty ? null : _save,
              child: Text(
                reviewCount > 0
                    ? 'Cek $reviewCount baris dulu'
                    : saving.isEmpty
                    ? 'Tidak ada yang berubah'
                    : 'Simpan ${saving.length} iuran',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _methodName(PayMethod m) =>
    m == PayMethod.transfer ? 'transfer' : 'tunai';

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.member,
    required this.lock,
    required this.method,
    required this.problem,
    required this.onEdit,
    required this.onRemove,
  });

  final DuesNoteEntry entry;

  /// Null kalau orangnya belum jadi member.
  final Member? member;
  final String? lock;
  final PayMethod method;
  final String? problem;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final name = member?.name ?? entry.name;
    final (status, tone) = switch (entry) {
      _ when problem != null => (problem!, YbTagTone.warning),
      _ when lock != null => (lock!, YbTagTone.neutral),
      _ when entry.amount == 0 => ('Tanpa iuran', YbTagTone.neutral),
      _ when entry.paid => (
        'Lunas ${_methodName(method)} · ${formatRupiah(entry.amount)}',
        YbTagTone.success,
      ),
      _ => ('Belum bayar · ${formatRupiah(entry.amount)}', YbTagTone.error),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: YbText.body(size: 16, weight: FontWeight.w600),
                ),
                YbStatusText(status, tone: tone),
                Text(
                  [
                    if (member == null && entry.candidates.isEmpty)
                      'Member baru',
                    'Catatan: ${entry.source}',
                  ].join(' · '),
                  style: YbText.label(),
                ),
              ],
            ),
          ),
          if (lock == null)
            IconButton(
              tooltip: 'Perbaiki $name',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
          YbDeleteButton(
            tooltip: 'Buang $name',
            quiet: true,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// Memperbaiki satu baris: siapa orangnya, sudah bayar atau belum, lewat apa,
/// dan berapa.
class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet({required this.entry, required this.method});

  final DuesNoteEntry entry;
  final PayMethod method;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  late final _name = TextEditingController(text: widget.entry.name);
  late final _amount = TextEditingController(
    text: groupRupiah(widget.entry.amount),
  );
  late String? _memberId = widget.entry.memberId;

  /// Ditambahkan sebagai member baru. Selama ada yang mirip, pengurus yang
  /// harus memilihnya.
  late bool _isNew =
      widget.entry.memberId == null && widget.entry.candidates.isEmpty;
  late var _type = widget.entry.type;
  late var _paid = widget.entry.paid;
  late var _method = widget.method;
  String? _whoError;
  String? _nameError;
  String? _amountError;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showModalBottomSheet<({String? id})>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MemberPicker(
        name: widget.entry.name,
        candidates: widget.entry.candidates,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _memberId = picked.id;
      _isNew = picked.id == null;
      _whoError = null;
      _nameError = null;
    });
  }

  void _done() {
    final name = _name.text.trim();
    final amount = parseRupiah(_amount.text);
    final members = ref.read(manageProvider).members;
    setState(() {
      _whoError = _memberId == null && !_isNew ? 'Pilih orangnya dulu.' : null;
      _nameError = !_isNew
          ? null
          : name.length < 2
          ? 'Isi nama member, minimal 2 huruf.'
          : members.any((m) => m.name.toLowerCase() == name.toLowerCase())
          ? 'Sudah ada member bernama $name. Pilih dari daftar.'
          : null;
      _amountError = amount == null
          ? 'Isi nominal iuran.'
          : amount > maxDue
          ? 'Nominal terlalu besar, cek lagi.'
          : null;
    });
    if (_whoError != null || _nameError != null || _amountError != null) return;
    Navigator.of(context).pop(
      DuesNoteEntry(
        name: _isNew ? name : widget.entry.name,
        type: _type,
        memberId: _memberId,
        amount: amount!,
        paid: _paid,
        method: _paid ? _method : widget.entry.method,
        source: widget.entry.source,
      ),
    );
  }

  Widget _chips<T>(
    List<(T, String)> options,
    T selected,
    void Function(T) set,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (value, label) in options)
        YbChoiceChip(
          label: label,
          selected: value == selected,
          onTap: () => setState(() => set(value)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final member = ref.watch(manageProvider).memberById(_memberId ?? '');
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Perbaiki baris', style: YbText.display(size: 20)),
            const SizedBox(height: 6),
            Text('Catatan: ${widget.entry.source}', style: YbText.label()),
            const SizedBox(height: 16),
            const FieldLabel('Siapa'),
            const SizedBox(height: 8),
            PickerField(
              icon: Icons.person_outline_rounded,
              text: member?.name ?? (_isNew ? 'Member baru' : 'Pilih member'),
              empty: member == null && !_isNew,
              onTap: _pick,
            ),
            if (_whoError != null) FieldError(_whoError!),
            if (_isNew) ...[
              const SizedBox(height: 16),
              LabeledField(
                label: 'Nama member baru',
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    errorText: _nameError,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              _chips(
                const [
                  (MemberType.tetap, 'Tetap'),
                  (MemberType.insidental, 'Insidental'),
                ],
                _type,
                (v) => _type = v,
              ),
            ],
            const SizedBox(height: 16),
            const FieldLabel('Status'),
            const SizedBox(height: 8),
            _chips(
              const [
                (PayMethod.tunai, 'Lunas tunai'),
                (PayMethod.transfer, 'Lunas transfer'),
                (null, 'Belum bayar'),
              ],
              _paid ? _method : null,
              (v) {
                _paid = v != null;
                if (v != null) _method = v;
              },
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: 'Nominal',
              child: TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                decoration: rupiahDecoration().copyWith(
                  errorText: _amountError,
                  errorMaxLines: 2,
                ),
              ),
            ),
            FilledButton(onPressed: _done, child: const Text('Pakai')),
          ],
        ),
      ),
    );
  }
}

/// Memilih member untuk satu nama di catatan. Yang mirip di atas, dan selalu
/// bisa ditambahkan sebagai member baru. Id null berarti member baru.
class _MemberPicker extends ConsumerStatefulWidget {
  const _MemberPicker({required this.name, required this.candidates});

  final String name;
  final List<String> candidates;

  @override
  ConsumerState<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends ConsumerState<_MemberPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final query = _search.text.trim().toLowerCase();
    final near = [for (final id in widget.candidates) ?state.memberById(id)];
    final others =
        state.members.where((m) => !widget.candidates.contains(m.id)).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final shown = [
      for (final m in [...near, ...others])
        if (query.isEmpty || m.name.toLowerCase().contains(query)) m,
    ];
    // Yang mirip dulu, baru pilihan member baru, lalu sisanya.
    final addAt = shown.where(near.contains).length;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: MemberSearchField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length + 1,
                  itemBuilder: (context, i) {
                    if (i == addAt) {
                      return YbListRow(
                        icon: Icons.person_add_alt_1_outlined,
                        title: 'Tambah ${widget.name}',
                        subtitle: 'Sebagai member baru',
                        chevron: false,
                        onTap: () => Navigator.of(context).pop((id: null)),
                      );
                    }
                    final m = shown[i < addAt ? i : i - 1];
                    return YbListRow(
                      leading: YbAvatar(m.initials, photoPath: m.photoPath),
                      title: m.name,
                      subtitle: m.typeShort,
                      chevron: false,
                      onTap: () => Navigator.of(context).pop((id: m.id)),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
