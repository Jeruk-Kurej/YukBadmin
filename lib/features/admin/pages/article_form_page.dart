import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/half_sheet.dart' show YbSheetHandle, YbSheetTitle;
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, changePhoto;
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/article_text.dart' show capitalized;
import '../../content/data/content_models.dart';
import '../../content/state/content_providers.dart';
import '../../content/widgets/article_art.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import 'article_picture_field.dart';
import 'article_preview_page.dart';

/// Cara menulis isi artikel, tampil selama kolomnya diisi. Tiap bagiannya punya
/// bentuk sendiri di halaman artikel (lihat article_text.dart).
const _bodyHelpers = {
  ArticleKind.tips:
      'Tulis dengan kata sendiri. Tebalkan dengan **dua bintang**. Ucapan asli '
      'ditulis di barisnya sendiri dalam tanda kutip, lalu sumbernya di baris '
      'bawahnya (catatan, tidak tampil).',
  ArticleKind.edukasi:
      'Tulis dengan kata sendiri, jangan menyalin berita. Tebalkan dengan '
      '**dua bintang**. Daftar: awali baris dengan "- ". Salah paham: '
      '"Keliru: ..." lalu "Benar: ..." di baris bawahnya.',
};

/// Kata-kata di daftar tiap jenis artikel.
const _listWords = {
  ArticleKind.tips: (
    one: 'poin',
    title: 'Judul daftar poin',
    name: 'Judul poin',
    nameHint: 'Misal: Amati lawanmu',
    text: 'Penjelasan',
    textHint: 'Misal: Cari kelebihan dan kelemahannya.',
    removed: 'Judul, penjelasan, dan gambarnya ikut terhapus dari artikel.',
  ),
  ArticleKind.edukasi: (
    one: 'jenis',
    title: 'Judul daftar',
    name: 'Nama jenis',
    nameHint: 'Misal: Head heavy',
    text: 'Keterangan',
    textHint: 'Misal: Berat di kepala, smash lebih bertenaga.',
    removed: 'Nama, keterangan, dan gambarnya ikut terhapus dari artikel.',
  ),
};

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
  late final _body = _MarkedController(text: _original?.body ?? '');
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

  /// Tips Legenda dan Tahukah Kamu? punya daftarnya sendiri-sendiri, jadi
  /// berganti jenis artikel tidak mencampur isinya.
  late final _lists = {
    for (final k in ArticleKind.values)
      k: _ListDraft(_original?.kind == k ? _original : null),
  };
  _ListDraft get _list => _lists[_kind]!;
  bool _topicMissing = false;
  bool _busy = false;

  bool get _editing => widget.articleId != null;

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
      ]) {
        c.dispose();
      }
      for (final l in _lists.values) {
        l.dispose();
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

  /// Lembar isian satu poin atau jenis. Null di [at] berarti menambah baru.
  Future<void> _editItem([int? at]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final list = _list;
    final old = at == null ? null : list.items[at];
    final result = await showModalBottomSheet<({ArticleItem? item})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Bertanya dulu sebelum isiannya dibuang, jadi tidak bisa ditarik turun.
      enableDrag: false,
      builder: (_) => ArticleItemSheet(
        kind: _kind,
        topic: _topic,
        number: (at ?? list.items.length) + 1,
        item: old?.item,
        original: old?.original,
      ),
    );
    if (result == null || !mounted) return;
    _edit(() {
      switch (result.item) {
        case null:
          list.items.removeAt(at!);
        case final item when at == null:
          list.items.add(_ItemDraft(item));
        case final item:
          list.items[at] = _ItemDraft(item, original: old!.original);
      }
    });
  }

  Future<void> _changePhoto() async {
    final tips = _kind == ArticleKind.tips;
    final change = await changePhoto(
      context,
      ref,
      title: tips ? 'Foto legenda' : 'Gambar sampul',
      current: tips ? _photo : _cover,
    );
    if (change == null || !mounted) return;
    _edit(() => tips ? _photo = change.path : _cover = change.path);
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

  /// Tulisannya sebagai artikel, atau null kalau isiannya belum benar. Galat
  /// pertamanya digulir ke layar.
  Article? _compose() {
    setState(() => _topicMissing = _topic == null);
    final valid = _form.currentState!.validate();
    if (!valid || _topic == null) {
      showFirstError(_form);
      return null;
    }
    String? opt(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final legend = _kind == ArticleKind.tips;
    return Article(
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
      itemsTitle: _list.items.isEmpty ? null : opt(_list.title),
      items: [for (final i in _list.items) i.item],
    );
  }

  Future<void> _preview() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final article = _compose();
    if (article == null) return;
    final save = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ArticlePreviewPage(
          article: article,
          saveLabel: _editing ? 'Simpan' : 'Terbitkan',
        ),
      ),
    );
    if (save == true && mounted) await _save();
  }

  Future<void> _save() async {
    final article = _compose();
    if (article == null) return;
    final legend = article.kind == ArticleKind.tips;
    await _run(() async {
      // Gambar yang masih di perangkat diunggah dulu (mode Supabase)
      // supaya terlihat di HP lain.
      final uploader = ref.read(photoUploaderProvider);
      Future<String?> upload(String? path, String folder) async {
        // Gambar galeri sudah ada di server, jadi tidak diunggah.
        if (uploader == null ||
            !isLocalPhoto(path) ||
            articleArtName(path) != null) {
          return path;
        }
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
              imagePath: await upload(
                item.imagePath,
                legend ? 'legenda' : 'fakta',
              ),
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
      // Pita "Sedang diturunkan" dan label tombol sudah menunjukkan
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
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: YbFormHeader(title: 'Ubah artikel'),
          ),
          Expanded(
            child: loadFailed(async)
                ? YbOffline(
                    title: 'Artikel gagal dimuat',
                    onRetry: () => ref.invalidate(articlesProvider),
                  )
                : !async.hasValue
                ? const Center(child: YbLoading())
                : const YbCourtEmpty(
                    title: 'Artikel tidak ditemukan',
                    message: 'Mungkin sudah dihapus. Kembali ke daftar Konten.',
                    pose: MascotPose.jelasin,
                  ),
          ),
        ],
      ),
    ),
  );

  Widget _page(Article? current) {
    final title = '${_editing ? 'Ubah' : 'Tulis'} ${_kind.phrase}';
    final tips = _kind == ArticleKind.tips;
    final photo = tips ? _photo : _cover;
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: child,
    );

    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        onChanged: () => _edit(() {}),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(top: 12, bottom: ybScrollBottom(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              inset(
                YbFormHeader(
                  title: title,
                  trailing: current == null
                      ? null
                      : YbDeleteButton(
                          tooltip: 'Hapus artikel',
                          onPressed: _busy ? null : () => _delete(current),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              inset(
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
              ),
              const SizedBox(height: 12),
              if (current != null && current.hidden)
                Container(
                  color: YbColors.primarySoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_off_outlined,
                        size: 21,
                        color: YbColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Sedang diturunkan. Pemain tidak melihat artikel ini.',
                          style: YbText.body(size: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              _Canvas(
                kind: _kind,
                photo: photo,
                onPhoto: _busy ? null : _changePhoto,
                topic: YbPullDown<ArticleTopic>(
                  value: _topic,
                  placeholder: 'Pilih topik',
                  semanticLabel: 'Topik',
                  style: YbPullDownStyle.accent,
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
                topicMissing: _topicMissing,
                children: [
                  if (tips)
                    _DraftField(
                      key: const ValueKey('Nama legenda'),
                      label: 'Nama legenda',
                      controller: _personName,
                      style: YbText.score(size: 36, color: YbColors.accent),
                      onNight: true,
                      fit: true,
                      maxLength: 80,
                      capitalization: TextCapitalization.words,
                      action: TextInputAction.next,
                      validator: () => _personError(true),
                    ),
                  _DraftField(
                    key: const ValueKey('Judul'),
                    label: 'Judul',
                    hint: tips ? 'Judul tips' : 'Judul atau pertanyaan',
                    controller: _title,
                    style: YbText.display(
                      size: 25,
                      color: YbColors.onNight,
                      height: 1.2,
                    ),
                    onNight: true,
                    maxLength: 80,
                    maxLines: 4,
                    action: TextInputAction.next,
                    validator: () => _required(_title.text, 'Isi judulnya.'),
                  ),
                  if (tips)
                    _DraftField(
                      key: const ValueKey('Prestasi'),
                      label: 'Prestasi',
                      hint: 'Prestasi, opsional',
                      controller: _personRole,
                      style: YbText.body(size: 13, color: YbColors.onNight),
                      onNight: true,
                      fit: true,
                      maxLength: 80,
                      action: TextInputAction.next,
                    ),
                ],
              ),
              const SizedBox(height: 18),
              inset(
                _DraftField(
                  key: const ValueKey('Ringkasan'),
                  label: 'Ringkasan di Beranda',
                  hint: 'Satu dua kalimat',
                  controller: _summary,
                  style: YbText.body(
                    size: 18,
                    weight: FontWeight.w600,
                    height: 1.4,
                  ),
                  maxLength: 160,
                  maxLines: 5,
                  validator: () => _required(
                    _summary.text,
                    'Isi ringkasan singkat untuk kartu.',
                  ),
                ),
              ),
              const SizedBox(height: 18),
              inset(
                _DraftField(
                  key: const ValueKey('Isi'),
                  label: 'Isi',
                  hint: 'Pembuka singkat',
                  helper: _bodyHelpers[_kind],
                  controller: _body,
                  style: YbText.body(size: 16, height: 1.55),
                  maxLength: 4000,
                  maxLines: null,
                  validator: () => _required(_body.text, 'Isi artikelnya.'),
                ),
              ),
              const SizedBox(height: 22),
              _points(),
              const SizedBox(height: 18),
              inset(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: [
                    if (tips && _photo != null)
                      _DraftField(
                        key: const ValueKey('Asal foto'),
                        label: 'Asal foto',
                        hint: 'Misal: Foto: PBSI',
                        controller: _photoCredit,
                        style: YbText.body(size: 16),
                        maxLength: 80,
                        action: TextInputAction.next,
                        validator: () => _personError(false),
                      ),
                    _DraftField(
                      key: const ValueKey('Nama sumber'),
                      label: 'Nama sumber, opsional',
                      hint: 'Misal: CNN Indonesia',
                      helper:
                          'Wajib kalau mengutip atlet, pelatih, atau berita.',
                      controller: _sourceName,
                      style: YbText.body(size: 16),
                      maxLength: 80,
                      action: TextInputAction.next,
                      onChanged: () => _form.currentState?.validate(),
                      validator: () => _sourceError(true),
                    ),
                    _DraftField(
                      key: const ValueKey('Tautan sumber'),
                      label: 'Tautan sumber, opsional',
                      hint: 'https://',
                      controller: _sourceUrl,
                      style: YbText.body(size: 16),
                      keyboard: TextInputType.url,
                      onChanged: () => _form.currentState?.validate(),
                      validator: () => _sourceError(false),
                    ),
                  ],
                ),
              ),
              if (current != null) ...[
                const SizedBox(height: 20),
                Center(
                  child: TextButton(
                    style: current.hidden
                        ? null
                        : TextButton.styleFrom(foregroundColor: YbColors.error),
                    onPressed: _busy ? null : () => _toggleHidden(current),
                    child: Text(
                      current.hidden ? 'Tayangkan lagi' : 'Turunkan dari app',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            body: fields,
            bar: BottomActionBar(
              form: true,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _preview,
                    child: const YbFitLabel('Pratinjau'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    child: YbFitLabel(_editing ? 'Simpan' : 'Terbitkan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Blok biru muda berisi daftarnya: poin Tips Legenda, atau jenis di Tahukah
  /// Kamu?.
  Widget _points() {
    final list = _list;
    final words = _listWords[_kind]!;
    final full = list.items.length >= maxArticleItems;
    return Container(
      color: YbColors.primarySoft,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DraftField(
            key: ValueKey(words.title),
            label: words.title,
            hint: '${words.title}, opsional',
            bare: true,
            controller: list.title,
            style: YbText.display(size: 18),
            maxLength: 80,
            maxLines: 3,
          ),
          for (final (i, d) in list.items.indexed)
            _ItemRow(
              key: ObjectKey(d),
              kind: _kind,
              topic: _topic,
              number: i + 1,
              item: d.item,
              onTap: _busy ? null : () => _editItem(i),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.only(right: 12),
              ),
              onPressed: _busy || full ? null : _editItem,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(
                full
                    ? 'Maksimal $maxArticleItems ${words.one}'
                    : 'Tambah ${words.one}',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kanvas malam di atas formulir: fotonya, topiknya, lalu tulisan yang nanti
/// tampil di kartunya, diisi langsung di tempatnya.
class _Canvas extends StatelessWidget {
  const _Canvas({
    required this.kind,
    required this.photo,
    required this.onPhoto,
    required this.topic,
    required this.topicMissing,
    required this.children,
  });

  final ArticleKind kind;
  final String? photo;
  final VoidCallback? onPhoto;
  final Widget topic;
  final bool topicMissing;
  final List<Widget> children;

  static const _height = 392.0;

  @override
  Widget build(BuildContext context) {
    final tips = kind == ArticleKind.tips;
    final hasPhoto = photo != null && photo!.isNotEmpty;
    return ColoredBox(
      color: hasPhoto ? YbColors.night : YbBrand.nightOut,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _height),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (hasPhoto) ...[
              Positioned.fill(
                child: YbPhoto(
                  path: photo,
                  alignment: tips ? Alignment.topCenter : Alignment.center,
                  fallback: const ColoredBox(color: YbBrand.nightRaised),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.3, 0.78],
                      colors: [
                        YbColors.night.withValues(alpha: 0),
                        YbColors.night.withValues(alpha: 0.95),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 9, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(child: topic),
                          if (hasPhoto) ...[
                            const SizedBox(width: 10),
                            Flexible(child: _change(tips)),
                          ],
                        ],
                      ),
                      if (topicMissing) const _NightError('Pilih topiknya.'),
                    ],
                  ),
                  if (hasPhoto) const SizedBox(height: 110) else _add(tips),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _add(bool tips) => Center(
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onPhoto,
        borderRadius: BorderRadius.circular(YbRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                size: 48,
                color: YbColors.accent,
              ),
              Text(
                tips ? 'Tambah foto legenda' : 'Tambah sampul',
                textAlign: TextAlign.center,
                style: YbText.display(size: 17, color: YbColors.onNight),
              ),
              Text(
                tips
                    ? 'Tegak, boleh dipakai ulang'
                    : 'Utuh, latar polos lebih bagus',
                textAlign: TextAlign.center,
                style: YbText.body(size: 13, color: YbBrand.nightMuted),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _change(bool tips) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPhoto,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: ybMinTap),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: ShapeDecoration(
              color: YbColors.night.withValues(alpha: 0.8),
              shape: const StadiumBorder(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 18,
                  color: YbColors.onNight,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tips ? 'Ganti foto' : 'Ganti sampul',

                      style: YbText.body(
                        size: 13,
                        weight: FontWeight.w600,
                        color: YbColors.onNight,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pesan galat di atas foto: di kotak merah muda supaya tetap terbaca.
class _NightError extends StatelessWidget {
  const _NightError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 4, bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: YbColors.errorSoft,
      borderRadius: BorderRadius.circular(YbRadius.sm),
    ),
    child: FieldError(message),
  );
}

/// Isian yang tampil seperti hasilnya: tanpa kotak, hanya garis di bawahnya.
/// Putus-putus di kanvas malam, tipis penuh di atas kertas.
class _DraftField extends StatefulWidget {
  const _DraftField({
    super.key,
    required this.label,
    required this.controller,
    required this.style,
    this.hint,
    this.helper,
    this.validator,
    this.onChanged,
    this.maxLength,
    this.maxLines = 1,
    this.keyboard,
    this.action,
    this.capitalization = TextCapitalization.sentences,
    this.onNight = false,
    this.fit = false,
    this.bare = false,
  });

  final String label;
  final TextEditingController controller;
  final TextStyle style;

  /// Contoh isiannya. Bawaan: [label].
  final String? hint;

  /// Cara mengisinya, tampil selama isiannya ditekan.
  final String? helper;
  final String? Function()? validator;
  final VoidCallback? onChanged;
  final int? maxLength;
  final int? maxLines;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final TextCapitalization capitalization;
  final bool onNight;

  /// Selebar tulisannya saja.
  final bool fit;

  /// Tanpa nama di atasnya dan tanpa garis.
  final bool bare;

  @override
  State<_DraftField> createState() => _DraftFieldState();
}

class _DraftFieldState extends State<_DraftField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final focused = _focus.hasFocus;
    final line =
        MediaQuery.textScalerOf(context).scale(w.style.fontSize!) *
        (w.style.height ?? 1.2);
    // Bidang sentuhnya tetap cukup tinggi walau hurufnya kecil.
    final pad = math.max(w.onNight ? 6.0 : 5.0, (ybMinTap - line) / 2);
    final faint = w.onNight ? YbBrand.nightMuted : YbColors.muted;
    return FormField<String>(
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (_) => w.validator?.call(),
      builder: (field) {
        Widget input = Semantics(
          label: w.label,
          child: TextField(
            controller: w.controller,
            focusNode: _focus,
            style: w.style,
            cursorColor: w.onNight ? YbColors.accent : null,
            maxLength: w.maxLength,
            minLines: 1,
            maxLines: w.maxLines,
            keyboardType:
                w.keyboard ??
                (w.maxLines == null ? TextInputType.multiline : null),
            // Judul boleh turun baris di layar, tapi tidak berisi baris baru.
            inputFormatters: [
              if (w.maxLines != null)
                FilteringTextInputFormatter.singleLineFormatter,
            ],
            textInputAction:
                w.action ?? (w.maxLines == null ? null : TextInputAction.done),
            textCapitalization: w.keyboard == TextInputType.url
                ? TextCapitalization.none
                : w.capitalization,
            autocorrect: w.keyboard != TextInputType.url,
            // Hitungan hurufnya baru muncul kalau hampir penuh.
            buildCounter:
                (_, {required currentLength, required isFocused, maxLength}) =>
                    isFocused &&
                        maxLength != null &&
                        maxLength - currentLength <= 15
                    ? Text(
                        '$currentLength/$maxLength',
                        style: YbText.body(size: 12, color: faint),
                      )
                    : null,
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: pad),
              hintText: w.hint ?? w.label,
              hintStyle: w.style.copyWith(color: faint),
              hintMaxLines: 2,
            ),
            onChanged: (v) {
              field.didChange(v);
              w.onChanged?.call();
            },
          ),
        );
        if (w.onNight) {
          input = CustomPaint(
            foregroundPainter: _Underline(
              color: focused
                  ? YbColors.accent
                  : YbColors.onNight.withValues(alpha: 0.4),
              bottom: pad - 4,
            ),
            child: input,
          );
        }
        if (w.fit) input = IntrinsicWidth(child: input);
        return Column(
          crossAxisAlignment: w.fit
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.stretch,
          children: [
            if (!w.onNight && !w.bare)
              ExcludeSemantics(
                child: Text(
                  w.label,
                  style: YbText.body(size: 12.5, color: YbColors.muted),
                ),
              ),
            input,
            if (!w.onNight && !w.bare)
              Divider(
                height: 9,
                thickness: focused ? 1.5 : 1,
                color: focused ? YbColors.primary : YbColors.line,
              ),
            if (field.errorText case final error?)
              w.onNight ? _NightError(error) : FieldError(error)
            else if (focused && w.helper != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  w.helper!,
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Garis putus-putus [bottom] dp dari tepi bawah isiannya.
class _Underline extends CustomPainter {
  const _Underline({required this.color, required this.bottom});

  final Color color;
  final double bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final y = size.height - bottom;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Underline old) =>
      old.color != color || old.bottom != bottom;
}

/// Bagian di antara dua bintang langsung terlihat tebal selama ditulis, dan
/// bintangnya samar.
class _MarkedController extends TextEditingController {
  _MarkedController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    // Selama papan ketiknya menyusun kata, garis bawahnya dari bawaan.
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final strong = YbText.body(size: 16, weight: FontWeight.w700, height: 1.55);
    final star = TextStyle(color: YbColors.control);
    final spans = <TextSpan>[];
    var end = 0;
    for (final m in RegExp(r'\*\*(.+?)\*\*').allMatches(text)) {
      spans
        ..add(TextSpan(text: text.substring(end, m.start)))
        ..add(TextSpan(text: '**', style: star))
        ..add(TextSpan(text: m[1], style: strong))
        ..add(TextSpan(text: '**', style: star));
      end = m.end;
    }
    spans.add(TextSpan(text: text.substring(end)));
    return TextSpan(style: style, children: spans);
  }
}

/// Satu poin atau jenis di blok biru muda. Ditekan untuk mengubahnya.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.kind,
    required this.topic,
    required this.number,
    required this.item,
    required this.onTap,
  });

  final ArticleKind kind;
  final ArticleTopic? topic;
  final int number;
  final ArticleItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => FormField<void>(
    validator: (_) =>
        articleItemError(kind, item.name) ??
        articlePictureError(kind, item.imagePath),
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          hint: 'Ubah ${_listWords[kind]!.one}',
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 20),
                    child: Text(
                      '$number',
                      style: YbText.score(size: 32, color: YbBrand.step),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: YbText.body(size: 15, weight: FontWeight.w600),
                        ),
                        if (item.description case final text?)
                          Text(
                            text,
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                      ],
                    ),
                  ),
                  if (hasArticlePicture(item.imagePath)) ...[
                    const SizedBox(width: 10),
                    IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          color: YbColors.night,
                          borderRadius: BorderRadius.circular(YbRadius.sm),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: ArticlePicture(
                          path: item.imagePath!,
                          name: item.name,
                          topic: topic ?? ArticleTopic.of(kind).first,
                          width: 40,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Icon(Icons.edit_outlined, size: 20, color: YbColors.primary),
                ],
              ),
            ),
          ),
        ),
        if (field.errorText case final error?) FieldError(error),
      ],
    ),
  );
}

/// Unggah foto legenda gagal; pesannya berbeda dari gagal menyimpan.
class _PhotoUploadFailed implements Exception {
  const _PhotoUploadFailed();
}

/// Daftar poin atau jenis di formulir, beserta judulnya.
class _ListDraft {
  _ListDraft(Article? article)
    : title = TextEditingController(text: article?.itemsTitle ?? ''),
      items = [
        for (final i in article?.items ?? const <ArticleItem>[])
          _ItemDraft(i, original: i.imagePath),
      ];

  final TextEditingController title;
  final List<_ItemDraft> items;

  void dispose() => title.dispose();
}

/// Satu poin atau jenis di formulir.
class _ItemDraft {
  _ItemDraft(this.item, {this.original});

  final ArticleItem item;

  /// Gambar saat formulirnya dibuka.
  final String? original;
}

/// Lembar isian satu poin atau jenis: nama, penjelasan, dan gambarnya.
/// Mengembalikan isinya, atau `item: null` kalau dihapus.
class ArticleItemSheet extends StatefulWidget {
  const ArticleItemSheet({
    super.key,
    required this.kind,
    required this.topic,
    required this.number,
    this.item,
    this.original,
  });

  final ArticleKind kind;
  final ArticleTopic? topic;
  final int number;

  /// Null: menambah baru.
  final ArticleItem? item;

  /// Gambar saat formulirnya dibuka, tujuan tombol Reset.
  final String? original;

  @override
  State<ArticleItemSheet> createState() => _ArticleItemSheetState();
}

class _ArticleItemSheetState extends State<ArticleItemSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _text = TextEditingController(
    text: widget.item?.description ?? '',
  );
  late String? _image = widget.item?.imagePath;
  bool _dirty = false;

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    final words = _listWords[widget.kind]!;
    final ok = await confirmDestructive(
      context,
      title: 'Hapus ${words.one} ini?',
      message: words.removed,
      confirmLabel: 'Hapus',
    );
    if (ok && mounted) {
      Navigator.of(context).pop<({ArticleItem? item})>((item: null));
    }
  }

  void _done() {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    final text = _text.text.trim();
    Navigator.of(context).pop<({ArticleItem? item})>((
      item: ArticleItem(
        name: _name.text.trim(),
        description: text.isEmpty ? null : text,
        imagePath: _image,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final words = _listWords[kind]!;
    return DiscardGuard(
      dirty: _dirty,
      child: FractionallySizedBox(
        heightFactor: 0.9,
        // Pesannya sendiri ("Gambar dihapus"), supaya tidak tertutup lembar.
        child: ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const YbSheetHandle(),
                Padding(
                  padding: const EdgeInsets.only(left: 20, right: 8),
                  child: YbSheetTitle(
                    '${capitalized(words.one)} ${widget.number}',
                  ),
                ),
                Expanded(
                  child: Form(
                    key: _form,
                    onChanged: () => setState(() => _dirty = true),
                    // Bukan ListView: isian di luar layar tetap ikut diperiksa.
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LabeledField(
                            label: words.name,
                            child: TextFormField(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              controller: _name,
                              maxLength: 60,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                hintText: words.nameHint,
                              ),
                              validator: (v) => articleItemError(kind, v ?? ''),
                            ),
                          ),
                          LabeledField(
                            label: words.text,
                            optional: true,
                            child: TextFormField(
                              controller: _text,
                              maxLength: 160,
                              minLines: 1,
                              maxLines: 6,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                hintText: words.textHint,
                              ),
                            ),
                          ),
                          FieldLabel(
                            'Gambar',
                            optional: kind == ArticleKind.tips,
                          ),
                          const SizedBox(height: 8),
                          FormField<String>(
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: (_) => articlePictureError(kind, _image),
                            builder: (field) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ArticlePictureField(
                                  path: _image,
                                  original: widget.original,
                                  kind: kind,
                                  topic: widget.topic,
                                  name: _name.text.trim(),
                                  onChanged: (path) {
                                    setState(() => _image = path);
                                    field.didChange(path);
                                  },
                                ),
                                if (field.errorText case final error?)
                                  FieldError(error),
                              ],
                            ),
                          ),
                          if (widget.item != null) ...[
                            const SizedBox(height: 16),
                            Center(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: YbColors.error,
                                ),
                                onPressed: _remove,
                                child: Text('Hapus ${words.one}'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: FilledButton(
                      onPressed: _done,
                      child: const Text('Selesai'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
