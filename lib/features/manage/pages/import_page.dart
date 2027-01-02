import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart';
import 'note_input.dart';

/// K11–K13 Impor catatan: tempel catatan, baca, lalu periksa sebelum disimpan.
/// Tidak ada yang tersimpan sebelum pengurus menekan "Simpan ke PB".
class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  final _text = TextEditingController();
  var _source = NoteSource.chat;

  /// Null berarti masih di langkah menempel catatan.
  List<ImportRow>? _rows;
  var _onlyReview = false;

  static const _pageSize = 10;
  int _page = 0;

  /// Hasil bacaan sudah diperbaiki atau ada baris yang dibuang.
  var _rowsEdited = false;

  /// Ada catatan yang diketik atau ditempel. Contoh bawaan tidak dihitung.
  bool get _hasNotes => _text.text.trim().isNotEmpty && _text.text != _example;

  static const _example =
      '1. Andi Pratama - tetap\n'
      '2. Bella Kusuma - tetap\n'
      '3. Cahyo Wibowo (insidental)\n'
      '4. Eko S.?\n'
      '5. Dewi Anggraini tetap';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _editRow(int index) async {
    final row = _rows![index];
    var type = row.type;
    String? nameError;
    final result = await showModalBottomSheet<ImportRow>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => TextControllerScope(
        initialText: row.name,
        builder: (_, controller) => StatefulBuilder(
          builder: (context, setSheet) => SafeArea(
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
                  YbSheetTitle(
                    'Perbaiki baris',
                    subtitle: 'Catatan asli: ${row.source}',
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Nama member',
                    child: TextField(
                      controller: controller,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) {
                        if (nameError != null) setSheet(() => nameError = null);
                      },
                      decoration: InputDecoration(
                        errorText: nameError,
                        errorMaxLines: 2,
                      ),
                    ),
                  ),
                  YbSegmented<MemberType>(
                    options: const [
                      (MemberType.tetap, 'Tetap', null),
                      (MemberType.insidental, 'Insidental', null),
                    ],
                    selected: type,
                    onChanged: (t) => setSheet(() => type = t),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      final name = controller.text.trim();
                      if (name.length < 2) {
                        setSheet(
                          () => nameError = 'Isi nama member, minimal 2 huruf.',
                        );
                        return;
                      }
                      Navigator.of(context).pop(
                        row.copyWith(
                          name: name,
                          type: type,
                          needsReview: false,
                          clearReason: true,
                        ),
                      );
                    },
                    child: const Text('Pakai nama ini'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      _rows![index] = result;
      _rowsEdited = true;
    });
  }

  Future<void> _save() async {
    if (!await ensureCanAddMembers(context, ref)) return;
    if (!mounted) return;
    final added = ref.read(manageProvider.notifier).importRows(_rows!);
    final skipped = _rows!.length - added;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          skipped == 0
              ? '$added member ditambahkan'
              : '$added member ditambahkan, $skipped dilewati karena namanya sudah ada',
        ),
      ),
    );
    context.go('/kelola/member');
  }

  /// Kembali dari "Periksa hasil" ke catatan. Perbaikan yang sudah dibuat
  /// hilang, jadi ditanyakan dulu.
  Future<void> _backToNotes() async {
    if (_rowsEdited && !await confirmDiscard(context)) return;
    if (!mounted) return;
    setState(() {
      _rows = null;
      _page = 0;
    });
  }

  Future<void> _onPop(bool didPop) async {
    if (didPop) return;
    if (_rows != null) return _backToNotes();
    final navigator = Navigator.of(context);
    if (await confirmDiscard(context) && navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _rows == null && !_hasNotes,
      onPopInvokedWithResult: (didPop, _) => _onPop(didPop),
      child: Scaffold(
        body: YbNightLayout(
          // Tiap langkah mulai dari atas, dengan kepala halaman terbuka.
          key: ValueKey(_rows == null),
          header: YbNightHeader(
            title: _rows == null ? 'Impor catatan' : 'Periksa hasil',
            onBack: _rows == null ? null : _backToNotes,
            flush: true,
            bottom: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _rows == null
                      ? 'Pindahkan daftar member lama.'
                      : '${_rows!.length} nama terbaca dari catatanmu.',
                ),
                const SizedBox(height: 8),
                if (_rows case final rows?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: YbNightSegmented<bool>(
                      options: [
                        (false, 'Semua ${rows.length}'),
                        (
                          true,
                          'Perlu dicek '
                              '${rows.where((r) => r.needsReview).length}',
                        ),
                      ],
                      selected: _onlyReview,
                      onChanged: (v) => setState(() {
                        _onlyReview = v;
                        _page = 0;
                      }),
                    ),
                  )
                else
                  NoteSourceTabs(
                    selected: _source,
                    onChanged: (v) => setState(() => _source = v),
                  ),
              ],
            ),
          ),
          body: SafeArea(
            bottom: false,
            child: _rows == null ? _inputStep() : _reviewStep(),
          ),
        ),
      ),
    );
  }

  Widget _inputStep() => NoteInput(
    controller: _text,
    source: _source,
    onSource: (v) => setState(() => _source = v),
    onTextChanged: () => setState(() {}),
    onRows: (rows) => setState(() {
      _rows = rows;
      _rowsEdited = false;
      _onlyReview = false;
    }),
    label: 'Daftar member',
    hint: 'Tempel dari WhatsApp atau Sheets',
    example: _example,
    tips: const [
      'Satu nama per baris',
      'Tulis "tetap" atau "insidental" kalau ada',
      'Iuran dicatat terpisah, di menu Iuran',
    ],
    photoTitle: 'Foto catatan member',
  );

  Widget _reviewStep() {
    final rows = _rows!;
    final reviewCount = rows.where((r) => r.needsReview).length;
    final shown = [
      for (final (i, r) in rows.indexed)
        if (!_onlyReview || r.needsReview) (i, r),
    ];
    final pageCount = ybPageCount(shown.length, _pageSize);
    // Baris bisa berkurang karena dibuang atau sudah dicek.
    if (_page >= pageCount) _page = pageCount - 1;

    return YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context, 20)),
          children: [
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Tidak ada baris yang perlu dicek.',
                  textAlign: TextAlign.center,
                  style: YbText.body(color: YbColors.muted),
                ),
              )
            else ...[
              YbGroup(
                children: [
                  for (final (i, row) in ybPageSlice(shown, _page, _pageSize))
                    _ImportRowCard(
                      row: row,
                      onEdit: () => _editRow(i),
                      onRemove: () => setState(() {
                        rows.removeAt(i);
                        _rowsEdited = true;
                        if (rows.isEmpty) _rows = null;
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
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: YbColors.ink),
              onPressed: _backToNotes,
              child: const Text('Ulangi dari awal'),
            ),
          ],
        ),
      ),
      bar: BottomActionBar(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: reviewCount > 0 ? null : _save,
              child: Text(
                reviewCount > 0
                    ? 'Cek $reviewCount baris dulu'
                    : 'Simpan ${rows.length} member ke PB',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportRowCard extends StatelessWidget {
  const _ImportRowCard({
    required this.row,
    required this.onEdit,
    required this.onRemove,
  });

  final ImportRow row;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: YbText.body(size: 16, weight: FontWeight.w600),
                ),
                Text(
                  row.needsReview
                      ? row.reason ?? 'Perlu dicek'
                      : row.type == MemberType.tetap
                      ? 'Tetap'
                      : 'Insidental',
                  style: YbText.body(
                    size: 13,
                    color: row.needsReview ? YbColors.warning : YbColors.muted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Perbaiki ${row.name}',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
          YbDeleteButton(
            tooltip: 'Buang ${row.name}',
            quiet: true,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
