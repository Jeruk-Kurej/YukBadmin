import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/state/content_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Menulis atau mengubah Tips/Edukasi. Tanpa [articleId] berarti artikel
/// baru dengan jenis [kind].
class ArticleFormPage extends ConsumerStatefulWidget {
  const ArticleFormPage({
    super.key,
    this.articleId,
    this.kind = ArticleKind.tips,
  });

  final String? articleId;
  final ArticleKind kind;

  @override
  ConsumerState<ArticleFormPage> createState() => _ArticleFormPageState();
}

class _ArticleFormPageState extends ConsumerState<ArticleFormPage> {
  final _form = GlobalKey<FormState>();
  late final Article? _original = widget.articleId == null
      ? null
      : ref.read(articleByIdProvider(widget.articleId!)).value;
  late ArticleKind _kind = _original?.kind ?? widget.kind;
  late ArticleTopic? _topic = _original?.topic;
  late final _title = TextEditingController(text: _original?.title ?? '');
  late final _summary = TextEditingController(text: _original?.summary ?? '');
  late final _body = TextEditingController(text: _original?.body ?? '');
  late final _sourceName = TextEditingController(
    text: _original?.sourceName ?? '',
  );
  late final _sourceUrl = TextEditingController(
    text: _original?.sourceUrl ?? '',
  );
  late final _personName = TextEditingController(
    text: _original?.personName ?? '',
  );
  late final _personRole = TextEditingController(
    text: _original?.personRole ?? '',
  );
  late final _photoCredit = TextEditingController(
    text: _original?.photoCredit ?? '',
  );
  late String? _photo = _original?.photoPath;
  bool _topicMissing = false;
  bool _busy = false;

  bool get _editing => widget.articleId != null;

  @override
  void dispose() {
    for (final c in [
      _title,
      _summary,
      _body,
      _sourceName,
      _sourceUrl,
      _personName,
      _personRole,
      _photoCredit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, String message) =>
      (v ?? '').trim().isEmpty ? message : null;

  String? _sourceError(bool forName) {
    final error = articleSourceError(_sourceName.text, _sourceUrl.text);
    if (error == null) return null;
    return error.startsWith('Isi nama') == forName ? error : null;
  }

  /// Menggulir ke isian pertama yang salah, supaya pesannya terlihat dan
  /// tidak tertutup tombol bawah.
  void _showFirstError() {
    FormFieldState<Object?>? first;
    void visit(Element e) {
      if (first != null) return;
      if (e is StatefulElement) {
        final state = e.state;
        if (state is FormFieldState<Object?> && state.hasError) {
          first = state;
          return;
        }
      }
      e.visitChildren(visit);
    }

    _form.currentContext?.visitChildElements(visit);
    final target = first;
    if (target != null) {
      Scrollable.ensureVisible(
        target.context,
        alignment: 0.3,
        duration: const Duration(milliseconds: 250),
      );
    } else if (_topicMissing) {
      // Topik ada di paling atas; gulir ke sana.
      final scroll = Scrollable.maybeOf(_form.currentContext!);
      scroll?.position.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    // Tanpa pesan mengambang: pesan itu menutupi tombol Simpan.
  }

  String? _personError(bool forName) {
    final error = articlePersonError(
      name: _personName.text,
      photoPath: _photo,
      credit: _photoCredit.text,
    );
    if (error == null) return null;
    return error.startsWith('Isi nama') == forName ? error : null;
  }

  /// Menjalankan [action]; [done] ditampilkan kalau berhasil (null: tidak
  /// perlu pesan, misalnya karena status sudah terlihat di layar).
  Future<void> _run(Future<void> Function() action, String? done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted || done == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } on _PhotoUploadFailed {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Foto gagal diunggah. Pastikan akunmu admin dan koneksi lancar, lalu coba lagi.',
          ),
        ),
      );
    } on Object catch (e) {
      debugPrint('Simpan artikel gagal: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menyimpan. Periksa koneksi, lalu coba lagi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _topicMissing = _topic == null);
    final valid = _form.currentState!.validate();
    if (!valid || _topic == null) {
      _showFirstError();
      return;
    }
    String? opt(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final legend = _kind == ArticleKind.tips;
    final article = Article(
      id: _original?.id ?? '',
      topic: _topic!,
      title: _title.text.trim(),
      summary: _summary.text.trim(),
      body: _body.text.trim(),
      publishedAt: _original?.publishedAt ?? ref.read(nowProvider)(),
      sourceName: opt(_sourceName),
      sourceUrl: opt(_sourceUrl),
      author: _original?.author ?? Article.defaultAuthor,
      hidden: _original?.hidden ?? false,
      personName: legend ? opt(_personName) : null,
      personRole: legend ? opt(_personRole) : null,
      photoPath: legend ? _photo : null,
      photoCredit: legend && _photo != null ? opt(_photoCredit) : null,
    );
    await _run(() async {
      var toSave = article;
      // Foto legenda diunggah dulu (mode Supabase) supaya terlihat di HP lain.
      final uploader = ref.read(photoUploaderProvider);
      if (uploader != null && isLocalPhoto(article.photoPath)) {
        final String url;
        try {
          url = await uploader.upload(
            bucket: 'artikel-media',
            folder: 'legenda',
            localPath: article.photoPath!,
          );
        } on Object catch (e) {
          debugPrint('Unggah foto legenda gagal: $e');
          throw const _PhotoUploadFailed();
        }
        toSave = Article(
          id: article.id,
          topic: article.topic,
          title: article.title,
          summary: article.summary,
          body: article.body,
          publishedAt: article.publishedAt,
          sourceName: article.sourceName,
          sourceUrl: article.sourceUrl,
          author: article.author,
          hidden: article.hidden,
          personName: article.personName,
          personRole: article.personRole,
          photoPath: url,
          photoCredit: article.photoCredit,
        );
      }
      await ref.read(articlesProvider.notifier).save(toSave);
      if (mounted) context.pop();
      // Hasilnya terlihat di daftar Konten; pesan mengambang malah
      // menutupi tombol bawah halaman berikutnya.
    }, null);
  }

  Future<void> _toggleHidden(Article current) async {
    if (!current.hidden) {
      final ok = await confirmDestructive(
        context,
        title: 'Turunkan artikel?',
        message: 'Pemain tidak akan melihatnya lagi. Kamu bisa menayangkannya lagi kapan saja.',
        confirmLabel: 'Turunkan',
      );
      if (!ok || !mounted) return;
    }
    await _run(
      () => ref
          .read(articlesProvider.notifier)
          .setHidden(current.id, !current.hidden),
      // Kartu "Sedang diturunkan" dan label tombol sudah menunjukkan
      // statusnya; pesan mengambang malah menutupi tombol.
      null,
    );
  }

  Future<void> _delete(Article current) async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus artikel?',
      message: 'Artikel ini hilang permanen. Kalau hanya ingin menyembunyikannya, pilih Turunkan.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await ref.read(articlesProvider.notifier).remove(current.id);
      if (mounted) context.pop();
    }, null);
  }

  @override
  Widget build(BuildContext context) {
    // Status terbaru (misalnya setelah diturunkan) dari provider.
    final current = _editing
        ? ref.watch(articleByIdProvider(widget.articleId!)).value
        : null;

    if (_editing && _original == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Ubah artikel'),
          body: const Padding(
            padding: EdgeInsets.all(16),
            child: YbEmptyState(
              icon: Icons.article_outlined,
              title: 'Artikel tidak ditemukan',
              message: 'Mungkin sudah dihapus. Kembali ke daftar Konten.',
            ),
          ),
        ),
      );
    }

    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, ybScrollBottom(context, 20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_editing) ...[
                YbFormHeader(
                  title: 'Tulis ${_kind.label.toLowerCase()}',
                  icon: Icons.edit_note_rounded,
                ),
                const SizedBox(height: 16),
                YbSegmented<ArticleKind>(
                  options: [
                    for (final k in ArticleKind.values) (k, k.label, null),
                  ],
                  selected: _kind,
                  onChanged: (k) => setState(() {
                    _kind = k;
                    if (_topic?.kind != k) _topic = null;
                  }),
                ),
                const SizedBox(height: 16),
              ],
              if (current != null && current.hidden) ...[
                YbCard(
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_off_outlined,
                        color: YbColors.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Sedang diturunkan. Pemain tidak melihat artikel ini.',
                          style: YbText.body(size: 14),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              LabeledField(
                label: 'Topik',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    YbPullDown<ArticleTopic>(
                      value: _topic,
                      placeholder: 'Pilih topik',
                      semanticLabel: 'Topik',
                      options: [
                        for (final t in ArticleTopic.of(_kind)) (t, t.label),
                      ],
                      onChanged: (t) => setState(() {
                        _topic = t;
                        _topicMissing = false;
                      }),
                    ),
                    if (_topicMissing)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 12),
                        child: Text(
                          'Pilih topiknya.',
                          style: YbText.body(size: 12, color: YbColors.error),
                        ),
                      ),
                  ],
                ),
              ),
              if (_kind == ArticleKind.tips) ...[
                LabeledField(
                  label: 'Nama legenda (opsional)',
                  child: TextFormField(
                    controller: _personName,
                    decoration: const InputDecoration(
                      hintText: 'Misal: Susy Susanti',
                    ),
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    validator: (_) => _personError(true),
                  ),
                ),
                LabeledField(
                  label: 'Prestasi (opsional)',
                  child: TextFormField(
                    controller: _personRole,
                    decoration: const InputDecoration(
                      hintText: 'Misal: Emas Olimpiade Barcelona 1992',
                    ),
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                LabeledField(
                  label: 'Foto legenda (opsional)',
                  helper: 'Foto wajah, tegak lebih bagus. Pakai foto yang boleh dipakai ulang.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_photo != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(YbRadius.md),
                          child: SizedBox(
                            height: 200,
                            child: YbPhoto(
                              path: _photo,
                              alignment: Alignment.topCenter,
                              fallback: ColoredBox(color: YbColors.line),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () async {
                                final change = await changePhoto(
                                  context,
                                  ref,
                                  title: 'Foto legenda',
                                  current: _photo,
                                );
                                if (change != null) {
                                  setState(() => _photo = change.path);
                                }
                              },
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(
                          _photo == null ? 'Tambah foto' : 'Ganti foto',
                        ),
                      ),
                    ],
                  ),
                ),
                if (_photo != null)
                  LabeledField(
                    label: 'Asal foto',
                    child: TextFormField(
                      controller: _photoCredit,
                      decoration: const InputDecoration(
                        hintText: 'Misal: Foto: PBSI',
                      ),
                      maxLength: 80,
                      textInputAction: TextInputAction.next,
                      validator: (_) => _personError(false),
                    ),
                  ),
              ],
              LabeledField(
                label: 'Judul',
                child: TextFormField(
                  controller: _title,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Isi judulnya.'),
                ),
              ),
              LabeledField(
                label: 'Ringkasan',
                child: TextFormField(
                  controller: _summary,
                  decoration: const InputDecoration(
                    hintText: 'Satu dua kalimat untuk kartu di Beranda',
                  ),
                  maxLength: 160,
                  minLines: 2,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      _required(v, 'Isi ringkasan singkat untuk kartu.'),
                ),
              ),
              LabeledField(
                label: 'Isi',
                helper: 'Tulis dengan kata sendiri. Jangan menyalin artikel berita.',
                child: TextFormField(
                  controller: _body,
                  maxLength: 4000,
                  minLines: 6,
                  maxLines: 14,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => _required(v, 'Isi artikelnya.'),
                ),
              ),
              LabeledField(
                label: 'Nama sumber (opsional)',
                helper: 'Wajib kalau mengutip atlet, pelatih, atau berita.',
                child: TextFormField(
                  controller: _sourceName,
                  maxLength: 80,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _form.currentState?.validate(),
                  validator: (_) => _sourceError(true),
                ),
              ),
              LabeledField(
                label: 'Tautan sumber (opsional)',
                child: TextFormField(
                  controller: _sourceUrl,
                  decoration: const InputDecoration(
                    hintText: 'Misal: https://www.antaranews.com/...',
                  ),
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: (_) => _form.currentState?.validate(),
                  validator: (_) => _sourceError(false),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final bar = BottomActionBar(
      children: [
        if (current != null) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => _toggleHidden(current),
              child: Text(current.hidden ? 'Tayangkan lagi' : 'Turunkan'),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_editing ? 'Simpan' : 'Terbitkan'),
          ),
        ),
      ],
    );

    final content = SafeArea(
      bottom: false,
      child: YbGlassBottomLayout(body: fields, bar: bar),
    );

    return Scaffold(
      body: _editing
          ? YbNightLayout(
              header: YbNightHeader(
                title: 'Ubah ${_kind.label.toLowerCase()}',
                trailing: current == null
                    ? null
                    : YbNightIconButton(
                        icon: Icons.delete_outline,
                        tooltip: 'Hapus artikel',
                        onPressed: () => _delete(current),
                      ),
              ),
              body: content,
            )
          : YbCollapsingTitle(
              title: 'Tulis ${_kind.label.toLowerCase()}',
              back: true,
              child: content,
            ),
    );
  }
}

/// Unggah foto legenda gagal; pesannya berbeda dari gagal menyimpan.
class _PhotoUploadFailed implements Exception {
  const _PhotoUploadFailed();
}
