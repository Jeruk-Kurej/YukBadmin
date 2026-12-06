import 'package:flutter/material.dart';

/// Jenis konten komunitas di Beranda.
enum ArticleKind {
  tips('Tips Legenda'),
  edukasi('Edukasi');

  const ArticleKind(this.label);
  final String label;
}

/// Topik artikel. Tiap topik milik satu jenis.
enum ArticleTopic {
  teknik(ArticleKind.tips, 'Teknik', Icons.sports_handball_outlined),
  fisik(ArticleKind.tips, 'Fisik', Icons.fitness_center_outlined),
  strategi(ArticleKind.tips, 'Strategi', Icons.lightbulb_outline),
  mental(ArticleKind.tips, 'Mental', Icons.self_improvement_outlined),
  raket(ArticleKind.edukasi, 'Raket', Icons.sports_tennis),
  sepatu(ArticleKind.edukasi, 'Sepatu', Icons.directions_run),
  senar(ArticleKind.edukasi, 'Senar', Icons.blur_circular),
  grip(ArticleKind.edukasi, 'Grip', Icons.back_hand_outlined),
  // Kode 'kok' tersimpan di server; yang tampil hanya labelnya.
  kok(ArticleKind.edukasi, 'Shuttlecock', Icons.air_rounded);

  const ArticleTopic(this.kind, this.label, this.icon);
  final ArticleKind kind;
  final String label;
  final IconData icon;

  static List<ArticleTopic> of(ArticleKind kind) =>
      values.where((t) => t.kind == kind).toList();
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

  ArticleKind get kind => topic.kind;

  /// Tips dari seorang legenda: tampil sebagai kartu berfoto.
  bool get isLegend => personName != null && personName!.trim().isNotEmpty;
  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;
  bool get hasSource => sourceName != null && sourceUrl != null;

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
};

Article articleFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return Article(
    id: m['id']! as String,
    topic: ArticleTopic.values.byName(m['topic']! as String),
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
);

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
};

const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// "28 Nov 2026"
String articleDate(DateTime d) =>
    '${d.day} ${_monthShort[d.month - 1]} ${d.year}';
