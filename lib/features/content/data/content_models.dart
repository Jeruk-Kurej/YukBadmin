import 'package:flutter/material.dart';

import '../../manage/data/manage_models.dart' show formatLongDate;

/// Jenis konten komunitas di Beranda.
enum ArticleKind {
  tips('Tips Legenda', 'tips legenda'),
  edukasi('Tahukah Kamu?', 'artikel Tahukah Kamu?');

  const ArticleKind(this.label, this.phrase);
  final String label;

  /// Bentuk di tengah kalimat, misalnya "Belum ada tips legenda".
  final String phrase;
}

/// Topik artikel. Tiap topik milik satu jenis.
enum ArticleTopic {
  teknik(ArticleKind.tips, 'Teknik', Icons.sports_handball_outlined),
  fisik(ArticleKind.tips, 'Fisik', Icons.fitness_center_outlined),
  strategi(ArticleKind.tips, 'Strategi', Icons.lightbulb_outline_rounded),
  mental(ArticleKind.tips, 'Mental', Icons.self_improvement_outlined),
  raket(ArticleKind.edukasi, 'Raket', Icons.sports_tennis_rounded),
  sepatu(ArticleKind.edukasi, 'Sepatu', Icons.directions_run_rounded),
  senar(ArticleKind.edukasi, 'Senar', Icons.blur_circular_rounded),
  grip(ArticleKind.edukasi, 'Grip', Icons.back_hand_outlined),
  // Kode 'kok' tersimpan di server; yang tampil hanya labelnya.
  kok(ArticleKind.edukasi, 'Shuttlecock', Icons.air_rounded),
  aturan(ArticleKind.edukasi, 'Aturan', Icons.gavel_rounded),
  skor(ArticleKind.edukasi, 'Skor', Icons.scoreboard_outlined),
  lapangan(ArticleKind.edukasi, 'Lapangan', Icons.grid_on_rounded);

  const ArticleTopic(this.kind, this.label, this.icon);
  final ArticleKind kind;
  final String label;
  final IconData icon;

  static List<ArticleTopic> of(ArticleKind kind) =>
      values.where((t) => t.kind == kind).toList();
}

/// Topik Tahukah Kamu? yang berkaitan dengan barang di Perlengkapan.
const gearArticleTopics = {
  ArticleTopic.raket,
  ArticleTopic.sepatu,
  ArticleTopic.senar,
  ArticleTopic.grip,
  ArticleTopic.kok,
};

/// Batas poin atau jenis dalam satu artikel.
const maxArticleItems = 8;

/// Satu poin Tips Legenda ("Amati lawanmu") atau satu jenis di Tahukah Kamu?
/// ("Head heavy").
class ArticleItem {
  const ArticleItem({required this.name, this.description, this.imagePath});

  final String name;
  final String? description;

  /// Gambar pilihan admin: unggahannya sendiri, atau di Tahukah Kamu? gambar
  /// dari galeri ([articleArt]). Null: tampil tanpa gambar.
  final String? imagePath;
}

/// Gambar dari galeri Tahukah Kamu? (fact_gallery.dart) ditulis "gambar:nama"
/// di tempat alamat fotonya.
const _artPrefix = 'gambar:';

String articleArt(String name) => '$_artPrefix$name';

/// Nama gambar galeri di [path], atau null kalau isinya foto.
String? articleArtName(String? path) =>
    path != null && path.startsWith(_artPrefix)
    ? path.substring(_artPrefix.length)
    : null;

/// Tips Legenda tidak memakai galeri: poinnya kosong sampai admin mengunggah
/// gambarnya sendiri.
List<ArticleItem> _itemsFor(ArticleTopic topic, List<ArticleItem> items) =>
    topic.kind == ArticleKind.edukasi
    ? items
    : [
        for (final i in items)
          articleArtName(i.imagePath) == null
              ? i
              : ArticleItem(name: i.name, description: i.description),
      ];

/// Judul poin dan nama jenis wajib diisi.
String? articleItemError(ArticleKind kind, String name) =>
    name.trim().isNotEmpty
    ? null
    : switch (kind) {
        ArticleKind.tips => 'Isi judul poinnya, misalnya "Amati lawanmu".',
        ArticleKind.edukasi => 'Isi nama jenisnya, misalnya "Head heavy".',
      };

/// Jenis di Tahukah Kamu? wajib bergambar, poin Tips Legenda boleh kosong.
String? articlePictureError(ArticleKind kind, String? path) =>
    kind == ArticleKind.tips || (path != null && path.isNotEmpty)
    ? null
    : 'Pilih gambarnya dari galeri, atau pakai foto sendiri.';

Map<String, Object?> _itemToJson(ArticleItem i) => {
  'name': i.name,
  'description': i.description,
  'imagePath': i.imagePath,
};

ArticleItem _itemFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return ArticleItem(
    name: m['name']! as String,
    description: m['description'] as String?,
    imagePath: m['imagePath'] as String?,
  );
}

/// Tanpa gambar ditulis '' di server: admin memang mengosongkannya, jadi
/// supabase/isi_artikel.sql tidak memasang gambarnya lagi.
Map<String, Object?> _itemToRow(ArticleItem i) => {
  'name': i.name,
  'description': i.description,
  'image_url': i.imagePath ?? '',
};

/// Null kalau isinya rusak (bukan objek atau tanpa nama), supaya satu
/// jenis yang salah tidak menggagalkan seluruh artikel.
ArticleItem? _itemFromRow(Object? json) {
  if (json is! Map) return null;
  final name = json['name'];
  if (name is! String || name.trim().isEmpty) return null;
  final description = json['description'];
  final image = json['image_url'];
  return ArticleItem(
    name: name,
    description: description is String ? description : null,
    imagePath: image is String && image.isNotEmpty ? image : null,
  );
}

/// Tips atau edukasi yang ditulis admin. Kalau mengutip orang atau berita,
/// sumbernya wajib diisi; isinya ringkasan dengan kata sendiri.
class Article {
  const Article({
    required this.id,
    required this.topic,
    required this.title,
    required this.summary,
    required this.body,
    required this.publishedAt,
    this.sourceName,
    this.sourceUrl,
    this.author = defaultAuthor,
    this.hidden = false,
    this.personName,
    this.personRole,
    this.photoPath,
    this.photoCredit,
    this.coverPath,
    this.itemsTitle,
    this.items = const [],
  });

  static const defaultAuthor = 'Tim YukBadmin';

  final String id;
  final ArticleTopic topic;
  final String title;

  /// Satu dua kalimat untuk kartu.
  final String summary;
  final String body;
  final DateTime publishedAt;
  final String? sourceName;
  final String? sourceUrl;
  final String author;

  /// Diturunkan admin: tidak tampil ke pemain, tetapi tidak dihapus.
  final bool hidden;

  /// Legenda atau atlet yang tipsnya diringkas, misalnya "Susy Susanti".
  final String? personName;

  /// Prestasi singkat di bawah nama, misalnya "Emas Olimpiade 1992".
  final String? personRole;

  /// Foto wajah legenda, diunggah admin.
  final String? photoPath;

  /// Asal foto, wajib kalau ada foto, misalnya "Foto: Antara".
  final String? photoCredit;

  /// Gambar sampul artikel Tahukah Kamu?.
  final String? coverPath;

  /// Judul daftar poin atau jenis, misalnya "Macam-macam raket".
  final String? itemsTitle;
  final List<ArticleItem> items;

  ArticleKind get kind => topic.kind;
  bool get hasCover => coverPath != null && coverPath!.isNotEmpty;

  /// Foto di kartunya: sampulnya, atau foto jenis pertama yang ada. Gambar
  /// galeri tidak dipakai, karena kartunya selalu berisi foto asli.
  String? get cardPhoto => hasCover
      ? coverPath
      : items
            .map((i) => i.imagePath)
            .where((p) => p != null && p.isNotEmpty)
            .where((p) => articleArtName(p) == null)
            .firstOrNull;

  /// Judulnya pertanyaan, jadi tombol kartunya "Lihat jawaban".
  bool get isQuestion => title.trimRight().endsWith('?');

  /// Tips dari seorang legenda: tampil sebagai kartu berfoto.
  bool get isLegend => personName != null && personName!.trim().isNotEmpty;
  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;
  bool get hasSource => sourceName != null && sourceUrl != null;

  /// Salinan dengan alamat gambar baru (setelah diunggah).
  Article withMedia({
    String? photoPath,
    String? coverPath,
    List<ArticleItem>? items,
  }) => Article(
    id: id,
    topic: topic,
    title: title,
    summary: summary,
    body: body,
    publishedAt: publishedAt,
    sourceName: sourceName,
    sourceUrl: sourceUrl,
    author: author,
    hidden: hidden,
    personName: personName,
    personRole: personRole,
    photoPath: photoPath ?? this.photoPath,
    photoCredit: photoCredit,
    coverPath: coverPath ?? this.coverPath,
    itemsTitle: itemsTitle,
    items: items ?? this.items,
  );

  Article copyWith({bool? hidden}) => Article(
    id: id,
    topic: topic,
    title: title,
    summary: summary,
    body: body,
    publishedAt: publishedAt,
    sourceName: sourceName,
    sourceUrl: sourceUrl,
    author: author,
    hidden: hidden ?? this.hidden,
    personName: personName,
    personRole: personRole,
    photoPath: photoPath,
    photoCredit: photoCredit,
    coverPath: coverPath,
    itemsTitle: itemsTitle,
    items: items,
  );
}

/// Memeriksa pasangan sumber. Boleh kosong keduanya; kalau salah satu diisi,
/// keduanya wajib, dan tautannya harus https.
String? articleSourceError(String name, String url) {
  final n = name.trim();
  final u = url.trim();
  if (n.isEmpty && u.isEmpty) return null;
  if (u.isEmpty) return 'Isi tautan sumbernya, atau kosongkan nama sumber.';
  if (n.isEmpty) return 'Isi nama sumbernya, misalnya nama media.';
  final uri = Uri.tryParse(u);
  if (uri == null ||
      uri.scheme != 'https' ||
      !uri.host.contains('.') ||
      u.contains(' ')) {
    return 'Tautan harus diawali https://, salin dari peramban.';
  }
  return null;
}

/// Memeriksa data legenda. Foto butuh nama legenda dan asal fotonya.
String? articlePersonError({
  required String name,
  required String? photoPath,
  required String credit,
}) {
  final hasPhoto = photoPath != null && photoPath.isNotEmpty;
  if (!hasPhoto) return null;
  if (name.trim().isEmpty) return 'Isi nama legenda yang ada di foto.';
  if (credit.trim().isEmpty) {
    return 'Isi asal fotonya, misalnya "Foto: Antara" atau "Foto: PBSI".';
  }
  return null;
}

Map<String, Object?> articleToJson(Article a) => {
  'id': a.id,
  'topic': a.topic.name,
  'title': a.title,
  'summary': a.summary,
  'body': a.body,
  'publishedAt': a.publishedAt.toIso8601String(),
  'sourceName': a.sourceName,
  'sourceUrl': a.sourceUrl,
  'author': a.author,
  'hidden': a.hidden,
  'personName': a.personName,
  'personRole': a.personRole,
  'photoPath': a.photoPath,
  'photoCredit': a.photoCredit,
  'coverPath': a.coverPath,
  'itemsTitle': a.itemsTitle,
  'items': [for (final i in a.items) _itemToJson(i)],
};

Article articleFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  final topic = ArticleTopic.values.byName(m['topic']! as String);
  return Article(
    id: m['id']! as String,
    topic: topic,
    title: m['title']! as String,
    summary: m['summary']! as String,
    body: m['body']! as String,
    publishedAt: DateTime.parse(m['publishedAt']! as String),
    sourceName: m['sourceName'] as String?,
    sourceUrl: m['sourceUrl'] as String?,
    author: (m['author'] as String?) ?? Article.defaultAuthor,
    hidden: (m['hidden'] as bool?) ?? false,
    personName: m['personName'] as String?,
    personRole: m['personRole'] as String?,
    photoPath: m['photoPath'] as String?,
    photoCredit: m['photoCredit'] as String?,
    coverPath: m['coverPath'] as String?,
    itemsTitle: m['itemsTitle'] as String?,
    items: _itemsFor(topic, [
      for (final i in (m['items'] as List?) ?? const []) _itemFromJson(i),
    ]),
  );
}

/// Baris tabel `articles` di Supabase.
Article articleFromRow(Map<String, dynamic> r) => Article(
  id: r['id'] as String,
  topic: ArticleTopic.values.byName(r['topic'] as String),
  title: r['title'] as String,
  summary: r['summary'] as String,
  body: r['body'] as String,
  publishedAt: DateTime.parse(r['published_at'] as String),
  sourceName: r['source_name'] as String?,
  sourceUrl: r['source_url'] as String?,
  author: (r['author'] as String?) ?? Article.defaultAuthor,
  hidden: (r['hidden'] as bool?) ?? false,
  personName: r['person_name'] as String?,
  personRole: r['person_role'] as String?,
  photoPath: r['photo_url'] as String?,
  photoCredit: r['photo_credit'] as String?,
  coverPath: r['cover_url'] as String?,
  itemsTitle: r['items_title'] as String?,
  items: _itemsFor(ArticleTopic.values.byName(r['topic'] as String), [
    for (final i in (r['items'] as List?) ?? const []) ?_itemFromRow(i),
  ]),
);

/// Baris `articles` dari server. Baris yang tidak bisa dibaca (misalnya
/// topik dari versi app yang lebih baru) dilewati, bukan menggagalkan
/// seluruh daftar.
List<Article> articlesFromRows(List<Map<String, dynamic>> rows) {
  final list = <Article>[];
  for (final r in rows) {
    try {
      list.add(articleFromRow(r));
    } on Object catch (e) {
      debugPrint('Artikel ${r['id']} dilewati: $e');
    }
  }
  return list;
}

Map<String, Object?> articleToRow(Article a) => {
  'kind': a.kind.name,
  'topic': a.topic.name,
  'title': a.title,
  'summary': a.summary,
  'body': a.body,
  'published_at': a.publishedAt.toUtc().toIso8601String(),
  'source_name': a.sourceName,
  'source_url': a.sourceUrl,
  'author': a.author,
  'hidden': a.hidden,
  'person_name': a.personName,
  'person_role': a.personRole,
  'photo_url': a.photoPath,
  'photo_credit': a.photoCredit,
  'cover_url': a.coverPath,
  'items_title': a.itemsTitle,
  'items': [for (final i in a.items) _itemToRow(i)],
};

/// "28 November 2026", tidak disingkat.
String articleDate(DateTime d) => formatLongDate(d);
