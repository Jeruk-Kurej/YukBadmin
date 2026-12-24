import '../../pb_plus/pb_plus_widgets.dart' show ensureCanAddMembers;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/photo.dart' show PhotoSource, photoPickerProvider;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../data/manage_models.dart';
import '../data/photo_note_reader.dart' show PhotoNoteException;
import '../state/manage_providers.dart';
import 'manage_widgets.dart';

enum _Source { chat, foto }

/// K11–K13 Impor catatan: tempel catatan, baca, lalu periksa sebelum disimpan.
/// Tidak ada yang tersimpan sebelum pengurus menekan "Simpan ke PB".
class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  final _text = TextEditingController();
  var _source = _Source.chat;
  String? _inputError;
  String? _photoError;
  var _reading = false;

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

  Future<void> _read() async {
    if (_text.text.trim().isEmpty) {
      setState(
        () => _inputError = 'Tempel catatanmu dulu, satu nama per baris.',
      );
      return;
    }
    setState(() {
      _reading = true;
      _inputError = null;
    });
    final rows = await ref.read(noteParserProvider).parse(_text.text);
    if (!mounted) return;
    setState(() {
      _reading = false;
      if (rows.isEmpty) {
        _inputError = 'Tidak ada nama yang terbaca. Pastikan tiap baris berisi satu nama.';
      } else {
        _rows = rows;
        _rowsEdited = false;
        _onlyReview = false;
      }
    });
  }

  bool get _photoReady => ref.watch(photoNoteReaderProvider) != null;

  Future<void> _readPhoto(PhotoSource source) async {
    final reader = ref.read(photoNoteReaderProvider);
    if (reader == null) return;
    final String? path;
    try {
      path = await ref.read(photoPickerProvider).pick(source);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _photoError = source == PhotoSource.camera
            ? 'Kamera tidak bisa dibuka. Izinkan akses kamera di Pengaturan HP.'
            : 'Galeri tidak bisa dibuka. Izinkan akses foto di Pengaturan HP.',
      );
      return;
    }
    if (path == null || !mounted) return;
    setState(() {
      _reading = true;
      _photoError = null;
    });
    String? error;
    List<ImportRow> rows = const [];
    try {
      rows = await reader.read(path);
      if (rows.isEmpty) {
        error = 'Tidak ada nama yang terbaca dari foto. Coba foto yang lebih terang dan tegak, atau tempel teksnya.';
      }
    } on PhotoNoteException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Gagal membaca foto. Coba lagi.';
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _photoError = error;
      if (error == null) {
        _rows = rows;
        _rowsEdited = false;
        _onlyReview = false;
      }
    });
  }

  List<Widget> _photoStep() => [
    if (_photoError != null) ...[
      Text(_photoError!, style: YbText.body(size: 14, color: YbColors.error)),
      const SizedBox(height: 12),
    ],
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: YbColors.surface,
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Foto catatan member',
            style: YbText.body(weight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          for (final tip in const [
            'Buku absen, tulisan tangan, poster, atau tangkapan layar',
            'Foto tegak lurus, terang, dan satu halaman saja',
            'Hasilnya kamu periksa dulu sebelum disimpan',
          ])
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_rounded, size: 18, color: YbColors.success),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tip, style: YbText.body(size: 14))),
                ],
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _Note(
      icon: Icons.lock_outline_rounded,
      text: 'Foto dikirim ke Gemini (Google) untuk dibaca dan tidak disimpan di YukBadmin. Karena memakai layanan gratis, Google dapat memakai isi foto, termasuk nama dan status bayar, untuk meningkatkan produknya.',
    ),
  ];

  Future<void> _editRow(int index) async {
    final row = _rows![index];
    var type = row.type;
    String? nameError;
    final result = await showModalBottomSheet<ImportRow>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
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
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) {
                      if (nameError != null) setSheet(() => nameError = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Nama member',
                      errorText: nameError,
                      errorMaxLines: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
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

  /// Mengisi kolom dengan contoh. Catatan yang sudah ada tidak ditimpa tanpa
  /// bertanya.
  Future<void> _useExample() async {
    if (_hasNotes &&
        !await confirmDestructive(
          context,
          title: 'Ganti catatanmu dengan contoh?',
          message: 'Catatan yang sudah kamu tulis akan hilang.',
          confirmLabel: 'Ganti catatan',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _text.text = _example;
      _inputError = null;
    });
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

  Widget _inputStep() {
    return YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context, 20)),
          children: [
            YbSegmented<_Source>(
              options: [
                (_Source.chat, 'Chat atau teks', Icons.chat_bubble_outline),
                (
                  _Source.foto,
                  _photoReady ? 'Foto' : 'Foto (segera)',
                  Icons.photo_camera_outlined,
                ),
              ],
              selected: _source,
              onChanged: (v) => setState(() {
                _source = v;
                _photoError = null;
              }),
            ),
            if (!_photoReady) ...[
              const SizedBox(height: 8),
              _Note(
                icon: Icons.info_outline_rounded,
                text: 'Baca foto segera hadir. Tempel teks dulu.',
              ),
            ],
            const SizedBox(height: 16),
            if (_source == _Source.foto && _photoReady)
              ..._photoStep()
            else if (_source == _Source.foto)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.auto_awesome_outlined,
                title: 'Baca foto catatan belum tersedia',
                message: 'Fitur ini butuh layanan AI yang belum tersambung. Untuk sekarang, ketik atau tempel isinya lewat "Chat atau teks".',
                actionLabel: 'Pakai chat atau teks',
                onAction: () => setState(() => _source = _Source.chat),
              )
            else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Dua-duanya Flexible: di layar kecil dengan teks besar,
                  // tombol ini sempat mendesak label sampai tidak terlihat.
                  const Flexible(child: FieldLabel('Daftar member')),
                  Flexible(
                    child: TextButton(
                      // Tulisannya lurus dengan tepi kanan kolom di bawahnya.
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(left: 12),
                      ),
                      onPressed: _useExample,
                      child: const YbFitLabel('Isi dengan contoh'),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: _text,
                minLines: 7,
                maxLines: 12,
                style: YbText.body(height: 1.5),
                onChanged: (_) => setState(() => _inputError = null),
                decoration: InputDecoration(
                  hintText: 'Tempel daftar member dari grup WhatsApp atau Sheets di sini',
                  hintMaxLines: 3,
                  errorText: _inputError,
                  errorMaxLines: 3,
                  filled: true,
                  fillColor: YbColors.surface,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: YbColors.surface,
                  borderRadius: BorderRadius.circular(YbRadius.lg),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Supaya terbaca jelas',
                      style: YbText.body(weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    for (final tip in const [
                      'Satu nama per baris',
                      'Tulis "tetap" atau "insidental" kalau ada',
                      'Nominal dan "lunas" atau "belum" ikut terbaca',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: YbColors.success,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(tip, style: YbText.body(size: 14)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Note(
                icon: Icons.lock_outline_rounded,
                text: 'Dibaca di HP ini saja, tidak dikirim ke mana pun.',
              ),
            ],
          ],
        ),
      ),
      bar: _source == _Source.foto && _photoReady
          ? BottomActionBar(
              children: [
                if (_reading)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: null,
                      icon: SizedBox(
                        width: 18,
                        height: 18,
                        child: YbLoading(color: YbColors.onPrimary, radius: 9),
                      ),
                      label: const Text('Membaca foto'),
                    ),
                  )
                else ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _readPhoto(PhotoSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 20),
                      label: const Text('Galeri'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _readPhoto(PhotoSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 20),
                      label: const Text('Kamera'),
                    ),
                  ),
                ],
              ],
            )
          : _source == _Source.chat
          ? BottomActionBar(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _reading ? null : _read,
                    icon: _reading
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: YbLoading(
                              color: YbColors.onPrimary,
                              radius: 9,
                            ),
                          )
                        : const Icon(Icons.auto_awesome_outlined, size: 20),
                    label: Text(_reading ? 'Membaca catatan' : 'Baca catatan'),
                  ),
                ),
              ],
            )
          : null,
    );
  }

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
          IconButton(
            tooltip: 'Buang ${row.name}',
            onPressed: onRemove,
            icon: Icon(Icons.close_rounded, size: 20, color: YbColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Keterangan kecil berikon di bawah kontrol.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 16, color: YbColors.muted),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: YbText.body(size: 13, color: YbColors.muted)),
      ),
    ],
  );
}
