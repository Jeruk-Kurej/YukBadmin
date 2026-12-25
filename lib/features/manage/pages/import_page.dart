import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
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
      '1. Andi Pratama - tetap - 300rb lunas\n'
      '2. Bella Kusuma - tetap - 300rb belum\n'
      '3. Cahyo Wibowo (insidental) 150.000\n'
      '4. Eko S.?\n'
      '5. Dewi Anggraini tetap lunas';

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
                16,
                0,
                16,
                12 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Perbaiki baris', style: YbText.display(size: 20)),
                  const SizedBox(height: 6),
                  Text('Catatan asli: ${row.source}', style: YbText.label()),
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
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final t in MemberType.values)
                        YbChoiceChip(
                          label: t == MemberType.tetap ? 'Tetap' : 'Insidental',
                          selected: type == t,
                          onTap: () => setSheet(() => type = t),
                        ),
                    ],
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
            bottom: Text(
              _rows == null
                  ? 'Pindahkan daftar member lama.'
                  : '${_rows!.length} nama terbaca dari catatanmu.',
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
    hint: 'Tempel daftar member dari grup WhatsApp atau Sheets di sini',
    example: _example,
    tips: const [
      'Satu nama per baris',
      'Tulis "tetap" atau "insidental" kalau ada',
      'Nominal dan "lunas" atau "belum" ikut terbaca',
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
          padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context, 20)),
          children: [
            const SizedBox(height: 16),
            YbSegmented<bool>(
              options: [
                (false, 'Semua ${rows.length}', null),
                (true, 'Perlu dicek $reviewCount', null),
              ],
              selected: _onlyReview,
              onChanged: (v) => setState(() {
                _onlyReview = v;
                _page = 0;
              }),
            ),
            const SizedBox(height: 16),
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
                look: YbCardLook.soft,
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
            const SizedBox(height: 4),
            Text(
              'Yang disimpan hanya nama dan jenis member. Nominal dan status bayar ditampilkan untuk kamu cocokkan, lalu dicatat per sesi di menu Iuran.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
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
    final details = [
      row.type == MemberType.tetap ? 'Tetap' : 'Insidental',
      if (row.amount != null) formatRupiah(row.amount!),
      if (row.paid != null) row.paid! ? 'Lunas' : 'Belum bayar',
    ].join(' · ');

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
                  row.needsReview ? row.reason ?? 'Perlu dicek' : details,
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
