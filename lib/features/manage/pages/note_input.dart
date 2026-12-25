import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/photo.dart' show PhotoSource, photoPickerProvider;
import '../../../core/widgets/yb_widgets.dart';
import '../../pb_plus/pb_plus_models.dart' show PbPlusStatus;
import '../../pb_plus/pb_plus_providers.dart' show pbPlusStatusProvider;
import '../data/manage_models.dart';
import '../data/photo_note_reader.dart' show PhotoNoteException;
import '../state/manage_providers.dart';
import 'manage_widgets.dart';

enum NoteSource { chat, foto }

/// Langkah memasukkan catatan: tempel teks atau pilih foto, lalu dibaca jadi
/// baris. Dipakai Impor catatan dan Catat dari foto di iuran sesi. Hasilnya
/// diperiksa di halaman masing-masing.
class NoteInput extends ConsumerStatefulWidget {
  const NoteInput({
    super.key,
    required this.controller,
    required this.source,
    required this.onSource,
    required this.onTextChanged,
    required this.onRows,
    required this.label,
    required this.hint,
    required this.example,
    required this.tips,
    required this.photoTitle,
  });

  final TextEditingController controller;
  final NoteSource source;
  final ValueChanged<NoteSource> onSource;
  final VoidCallback onTextChanged;

  /// Hasil bacaan, tidak pernah kosong.
  final ValueChanged<List<ImportRow>> onRows;

  /// Nama dan contoh isi kolom teks.
  final String label;
  final String hint;
  final String example;

  /// Cara menulis supaya terbaca jelas.
  final List<String> tips;
  final String photoTitle;

  @override
  ConsumerState<NoteInput> createState() => _NoteInputState();
}

class _NoteInputState extends ConsumerState<NoteInput> {
  String? _inputError;
  String? _photoError;
  var _reading = false;

  /// Ada catatan yang diketik atau ditempel. Contoh bawaan tidak dihitung.
  bool get _hasNotes =>
      widget.controller.text.trim().isNotEmpty &&
      widget.controller.text != widget.example;

  bool get _photoReady => ref.watch(photoNoteReaderProvider) != null;

  Future<void> _read() async {
    if (widget.controller.text.trim().isEmpty) {
      setState(
        () => _inputError = 'Tempel catatanmu dulu, satu nama per baris.',
      );
      return;
    }
    setState(() {
      _reading = true;
      _inputError = null;
    });
    final rows = await ref
        .read(noteParserProvider)
        .parse(widget.controller.text);
    if (!mounted) return;
    setState(() {
      _reading = false;
      if (rows.isEmpty) {
        _inputError = 'Tidak ada nama yang terbaca. Pastikan tiap baris berisi satu nama.';
      } else {
        widget.onRows(rows);
      }
    });
  }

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
      rows = await reader.read(path, pbId: ref.read(manageProvider).pb?.id);
      if (rows.isEmpty) {
        error = 'Tidak ada nama yang terbaca dari foto. Coba foto yang lebih terang dan tegak, atau tempel teksnya.';
      }
    } on PhotoNoteException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Gagal membaca foto. Coba lagi.';
    }
    if (!mounted) return;
    // Sisa jatah fotonya berubah.
    ref.invalidate(pbPlusStatusProvider);
    setState(() {
      _reading = false;
      _photoError = error;
      if (error == null) {
        widget.onRows(rows);
      }
    });
  }

  /// Sisa jatah foto. Null selama belum diketahui; server tetap memeriksa.
  PbPlusStatus? get _plan => ref.watch(pbPlusStatusProvider).value;

  bool get _noPhotosLeft => _plan?.notesLeft == 0;

  List<Widget> _photosGone(PbPlusStatus plan) => [
    if (_photoError != null) ...[
      FieldError(_photoError!),
      const SizedBox(height: 8),
    ],
    plan.plus
        ? YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.photo_camera_outlined,
            title: 'Sudah ${plan.config.notesPlus} foto bulan ini',
            message: 'Jatahnya terisi lagi bulan depan. Tempel teksnya dulu.',
            actionLabel: 'Pakai chat atau teks',
            onAction: () => widget.onSource(NoteSource.chat),
          )
        : YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.photo_camera_outlined,
            title: 'Foto percobaanmu sudah habis',
            message:
                'PB Plus bisa membaca foto terus. Tempel teks tetap gratis.',
            actionLabel: 'Lihat PB Plus',
            onAction: () => context.push('/kelola/paket'),
          ),
  ];

  List<Widget> _photoStep() => [
    if (_photoError != null) ...[
      FieldError(_photoError!),
      const SizedBox(height: 8),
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
          Text(widget.photoTitle, style: YbText.body(weight: FontWeight.w600)),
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
    if (_plan case final plan? when !plan.plus) ...[
      _Note(
        icon: Icons.photo_camera_outlined,
        text:
            'Sisa ${plan.notesLeft} dari ${plan.config.notesFree} foto '
            'percobaan. Yang gagal dibaca tidak dihitung.',
      ),
      const SizedBox(height: 8),
    ],
    _Note(
      icon: Icons.lock_outline_rounded,
      text: 'Foto dibaca AI Google dan bisa dipakai untuk mengembangkan layanannya.',
    ),
  ];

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
    widget.controller.text = widget.example;
    setState(() => _inputError = null);
    widget.onTextChanged();
  }

  @override
  Widget build(BuildContext context) {
    return YbGlassBottomLayout(
      // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context, 20)),
          children: [
            YbSegmented<NoteSource>(
              options: [
                (
                  NoteSource.chat,
                  'Chat atau teks',
                  Icons.chat_bubble_outline_rounded,
                ),
                (
                  NoteSource.foto,
                  _photoReady ? 'Foto' : 'Foto (segera)',
                  Icons.photo_camera_outlined,
                ),
              ],
              selected: widget.source,
              onChanged: (v) {
                setState(() => _photoError = null);
                widget.onSource(v);
              },
            ),
            if (!_photoReady) ...[
              const SizedBox(height: 8),
              _Note(
                icon: Icons.info_outline_rounded,
                text: 'Baca foto segera hadir. Tempel teks dulu.',
              ),
            ],
            const SizedBox(height: 16),
            if (widget.source == NoteSource.foto && _photoReady)
              ...(_noPhotosLeft ? _photosGone(_plan!) : _photoStep())
            else if (widget.source == NoteSource.foto)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.auto_awesome_outlined,
                title: 'Baca foto catatan belum tersedia',
                message: 'Fitur ini butuh layanan AI yang belum tersambung. Untuk sekarang, ketik atau tempel isinya lewat "Chat atau teks".',
                actionLabel: 'Pakai chat atau teks',
                onAction: () => widget.onSource(NoteSource.chat),
              )
            else ...[
              // Kalau tidak muat sebaris, tombolnya turun ke bawah label.
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  FieldLabel(widget.label),
                  TextButton(
                    // Tulisannya lurus dengan tepi kolom di bawahnya.
                    style: TextButton.styleFrom(
                      padding: ybStacked(context)
                          ? EdgeInsets.zero
                          : const EdgeInsets.only(left: 12),
                    ),
                    onPressed: _useExample,
                    child: const Text('Isi dengan contoh'),
                  ),
                ],
              ),
              Semantics(
                label: widget.label,
                child: TextField(
                  controller: widget.controller,
                  minLines: 7,
                  maxLines: 12,
                  style: YbText.body(height: 1.5),
                  onChanged: (_) {
                    setState(() => _inputError = null);
                    widget.onTextChanged();
                  },
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintMaxLines: 3,
                    errorText: _inputError,
                    errorMaxLines: 3,
                    filled: true,
                    fillColor: YbColors.surface,
                  ),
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
                    for (final tip in widget.tips)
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
      bar: widget.source == NoteSource.foto && _photoReady && _noPhotosLeft
          ? null
          : widget.source == NoteSource.foto && _photoReady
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
                      label: const YbFitLabel('Galeri'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _readPhoto(PhotoSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 20),
                      label: const YbFitLabel('Kamera'),
                    ),
                  ),
                ],
              ],
            )
          : widget.source == NoteSource.chat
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
