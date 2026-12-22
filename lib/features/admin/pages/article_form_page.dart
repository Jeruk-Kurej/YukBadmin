import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/state/content_providers.dart';
import '../../../core/data/load_state.dart';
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

  /// Data yang diubah sudah termuat, jadi [_original] dan kolomnya boleh
  /// dibuat.
  bool _ready = false;
  bool _dirty = false;

  /// Mengubah isian di luar kolom teks; ikut dihitung sebagai perubahan.
  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });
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
  late String? _cover = _original?.coverPath;
  late final _itemsTitle = TextEditingController(
    text: _original?.itemsTitle ?? '',
  );
  late final List<_ItemDraft> _items = [
    for (final i in _original?.items ?? const <ArticleItem>[]) _ItemDraft(i),
  ];
  bool _topicMissing = false;
  bool _busy = false;

  bool get _editing => widget.articleId != null;

  String get _kindLabel => _kind.phrase;

  @override
  void dispose() {
    if (_ready) {
      for (final c in [
        _title,
        _summary,
        _body,
        _sourceName,
        _sourceUrl,
        _personName,
        _personRole,
        _photoCredit,
        _itemsTitle,
      ]) {
        c.dispose();
      }
      for (final i in _items) {
        i.dispose();
      }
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
    final duration = YbMotion.of(context, YbMotion.enter);
    if (target != null) {
      Scrollable.ensureVisible(
        target.context,
        alignment: 0.3,
        duration: duration,
      );
    } else if (_topicMissing) {
      // Topik ada di paling atas; gulir ke sana.
      final position = Scrollable.maybeOf(_form.currentContext!)?.position;
      if (duration == Duration.zero) {
        position?.jumpTo(0);
      } else {
        position?.animateTo(0, duration: duration, curve: Curves.easeOut);
      }
    }
    // Tanpa pesan mengambang: pesan itu menutupi tombol Simpan.
  }

  Widget _imageButton({
    required String? path,
    required String addLabel,
    required String changeLabel,
    required VoidCallback onTap,
  }) => OutlinedButton.icon(
    onPressed: _busy ? null : onTap,
    icon: const Icon(Icons.add_photo_alternate_outlined),
    label: Text(path == null ? addLabel : changeLabel),
  );

  /// Isian khusus Tahukah Kamu?: sampul, judul daftar, dan daftar jenis.
  List<Widget> _factFields() => [
    LabeledField(
      label: 'Gambar sampul',
      optional: true,
      helper: 'Ilustrasi utuh, latar polos lebih bagus.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_cover != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.md),
              child: SizedBox(
                height: 160,
                child: ColoredBox(
                  color: YbColors.primarySoft,
                  child: YbPhoto(
                    path: _cover,
                    fit: BoxFit.contain,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          _imageButton(
            path: _cover,
            addLabel: 'Tambah sampul',
            changeLabel: 'Ganti sampul',
            onTap: () async {
              final change = await changePhoto(
                context,
                ref,
                title: 'Gambar sampul',
                current: _cover,
              );
              // path null berarti admin memilih "Hapus foto".
              if (change != null && mounted) {
                _edit(() => _cover = change.path);
              }
            },
          ),
        ],
      ),
    ),
    LabeledField(
      label: 'Judul daftar',
      optional: true,
      child: TextFormField(
        controller: _itemsTitle,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Misal: Macam-macam raket'),
      ),
    ),
    for (final (index, item) in _items.indexed)
      Padding(
        key: ObjectKey(item),
        padding: const EdgeInsets.only(bottom: 16),
        child: YbCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Jenis ${index + 1}',
                      style: YbText.display(size: 16),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus jenis',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy ? null : () => _removeItem(item),
                  ),
                ],
              ),
              LabeledField(
                label: 'Nama jenis',
                child: TextFormField(
                  controller: item.name,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Misal: Head heavy',
                  ),
                  validator: (v) => articleItemError(v ?? ''),
                ),
              ),
              LabeledField(
                label: 'Keterangan',
                optional: true,
                child: TextFormField(
                  controller: item.description,
                  maxLength: 160,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Misal: Berat di kepala, smash lebih bertenaga.',
                  ),
                ),
              ),
              if (item.image != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(YbRadius.md),
                  child: SizedBox(
                    height: 120,
                    child: ColoredBox(
                      color: YbColors.primarySoft,
                      child: YbPhoto(
                        path: item.image,
                        fit: BoxFit.contain,
                        fallback: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              _imageButton(
                path: item.image,
                addLabel: 'Tambah gambar',
                changeLabel: 'Ganti gambar',
                onTap: () async {
                  final change = await changePhoto(
                    context,
                    ref,
                    title: 'Gambar jenis',
                    current: item.image,
                  );
                  if (change != null && mounted) {
                    _edit(() => item.image = change.path);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: OutlinedButton.icon(
        onPressed: _busy || _items.length >= maxArticleItems
            ? null
            : () => _edit(() => _items.add(_ItemDraft(null))),
        icon: const Icon(Icons.add_rounded),
        label: Text(
          _items.length >= maxArticleItems
              ? 'Maksimal $maxArticleItems jenis'
              : 'Tambah jenis',
        ),
      ),
    ),
  ];

  Future<void> _removeItem(_ItemDraft item) async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus jenis ini?',
      message: 'Nama, keterangan, dan gambarnya ikut terhapus dari artikel.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    _edit(() => _items.remove(item));
    item.dispose();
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
            'Gambar gagal diunggah. Pastikan akunmu admin dan koneksi lancar, lalu coba lagi.',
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
      // Yang terbaru: artikel bisa diturunkan selama formulir ini terbuka.
      hidden: _original == null
          ? false
          : (ref.read(articleByIdProvider(_original.id)).value ?? _original)
                .hidden,
      personName: legend ? opt(_personName) : null,
      personRole: legend ? opt(_personRole) : null,
      photoPath: legend ? _photo : null,
      photoCredit: legend && _photo != null ? opt(_photoCredit) : null,
      coverPath: legend ? null : _cover,
      itemsTitle: legend || _items.isEmpty ? null : opt(_itemsTitle),
      items: legend
          ? const []
          : [
              for (final i in _items)
                ArticleItem(
                  name: i.name.text.trim(),
                  description: opt(i.description),
                  imagePath: i.image,
                ),
            ],
    );
    await _run(() async {
      // Gambar yang masih di perangkat diunggah dulu (mode Supabase)
      // supaya terlihat di HP lain.
      final uploader = ref.read(photoUploaderProvider);
      Future<String?> upload(String? path, String folder) async {
        if (uploader == null || !isLocalPhoto(path)) return path;
        try {
          return await uploader.upload(
            bucket: 'artikel-media',
            folder: folder,
            localPath: path!,
          );
        } on Object catch (e) {
          debugPrint('Unggah gambar artikel gagal: $e');
          throw const _PhotoUploadFailed();
        }
      }

      final toSave = article.withMedia(
        photoPath: await upload(article.photoPath, 'legenda'),
        coverPath: await upload(article.coverPath, 'fakta'),
        items: [
          for (final item in article.items)
            ArticleItem(
              name: item.name,
              description: item.description,
              imagePath: await upload(item.imagePath, 'fakta'),
            ),
        ],
      );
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
    final async = _editing
        ? ref.watch(articleByIdProvider(widget.articleId!))
        : null;
    if (!_ready) {
      if (async != null && async.value == null) return _unavailable(async);
      _ready = true;
    }
    return DiscardGuard(dirty: _dirty, busy: _busy, child: _page(async?.value));
  }

  /// Artikel yang mau diubah belum bisa ditampilkan: gagal dimuat, masih
  /// memuat, atau memang tidak ada.
  Widget _unavailable(AsyncValue<Article?> async) => Scaffold(
    body: YbNightLayout(
      header: const YbNightHeader(title: 'Ubah artikel'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (loadFailed(async))
            YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.cloud_off_outlined,
              title: 'Artikel gagal dimuat',
              message: 'Periksa koneksi internet, lalu coba lagi.',
              actionLabel: 'Coba lagi',
              onAction: () => ref.invalidate(articlesProvider),
            )
          else if (!async.hasValue)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: YbLoading()),
            )
          else
            const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.article_outlined,
              title: 'Artikel tidak ditemukan',
              message: 'Mungkin sudah dihapus. Kembali ke daftar Konten.',
            ),
        ],
      ),
    ),
  );

  Widget _page(Article? current) {
    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        onChanged: () => _edit(() {}),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, ybScrollBottom(context, 20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_editing) ...[
                YbFormHeader(title: 'Tulis $_kindLabel'),
                const SizedBox(height: 16),
                YbSegmented<ArticleKind>(
                  options: [
                    for (final k in ArticleKind.values) (k, k.label, null),
                  ],
                  selected: _kind,
                  onChanged: (k) {
                    if (k == _kind) return;
                    _edit(() {
                      _kind = k;
                      if (_topic?.kind != k) _topic = null;
                    });
                  },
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
                      onChanged: (t) {
                        if (t == _topic) return;
                        _edit(() {
                          _topic = t;
                          _topicMissing = false;
                        });
                      },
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
                  label: 'Nama legenda',
                  optional: true,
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
                  label: 'Prestasi',
                  optional: true,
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
                  label: 'Foto legenda',
                  optional: true,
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
                                if (change != null && mounted) {
                                  _edit(() => _photo = change.path);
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
              if (_kind == ArticleKind.edukasi) ..._factFields(),
              LabeledField(
                label: 'Nama sumber',
                optional: true,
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
                label: 'Tautan sumber',
                optional: true,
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
                title: 'Ubah $_kindLabel',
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
              title: 'Tulis $_kindLabel',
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

/// Isian satu jenis di form.
class _ItemDraft {
  _ItemDraft(ArticleItem? item)
    : name = TextEditingController(text: item?.name ?? ''),
      description = TextEditingController(text: item?.description ?? ''),
      image = item?.imagePath;

  final TextEditingController name;
  final TextEditingController description;
  String? image;

  void dispose() {
    name.dispose();
    description.dispose();
  }
}
