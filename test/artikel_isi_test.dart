import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/content/data/article_text.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/content_repository.dart';

/// Isi awal Tips dan Edukasi harus lolos aturan tabel `articles` dan sama
/// dengan supabase/isi_artikel.sql.
void main() {
  test('setiap artikel lolos batas tabel articles dan bersumber https', () {
    for (final a in seedArticles) {
      expect(a.title.length, inInclusiveRange(1, 80), reason: a.title);
      expect(a.summary.length, inInclusiveRange(1, 160), reason: a.title);
      expect(a.body.length, inInclusiveRange(1, 4000), reason: a.title);
      expect(a.sourceName!.length, inInclusiveRange(1, 80), reason: a.title);
      expect(articleSourceError(a.sourceName!, a.sourceUrl!), isNull);
    }
    expect(
      seedArticles.map((a) => a.id).toSet(),
      hasLength(seedArticles.length),
    );
  });

  test('tips menyebut atlet di judul, edukasi tidak', () {
    final tips = seedArticles.where((a) => a.kind == ArticleKind.tips);
    final edukasi = seedArticles.where((a) => a.kind == ArticleKind.edukasi);
    expect(tips, isNotEmpty);
    expect(edukasi, isNotEmpty);
    for (final a in tips) {
      expect(a.title, contains(': '), reason: 'Format "Nama atlet: pesan"');
    }
    for (final a in edukasi) {
      expect(a.title, isNot(contains(': ')), reason: a.title);
    }
  });

  test('setiap tips punya papan berjudul dan ucapan asli yang bersumber', () {
    for (final a in seedArticles.where((a) => a.kind == ArticleKind.tips)) {
      final blocks = parseArticleBody(a.body);
      expect(blocks.map((b) => b.runtimeType), [
        ArticleParagraph,
        ArticleQuote,
      ], reason: a.id);
      final opening = (blocks[0] as ArticleParagraph).text;
      expect(markedParts(opening).any((p) => p.marked), isTrue, reason: a.id);
      expect(a.itemsTitle!.length, inInclusiveRange(1, 80), reason: a.id);
      expect(a.items.length, inInclusiveRange(3, 4), reason: a.id);

      // Kutipan pendek saja, selalu dengan tempat dan tanggalnya. Terjemahan
      // disebut terjemahan.
      final quote = blocks[1] as ArticleQuote;
      expect(quote.text.split(' ').length, lessThan(15), reason: a.id);
      expect(quote.from, matches(r'\d{1,2} [A-Z][a-z]+ 20\d\d'), reason: a.id);
      if (a.personName == 'Viktor Axelsen') {
        expect(quote.from, contains('Diterjemahkan'), reason: a.id);
      }
    }
  });

  test('poin dan jenis contoh lolos batas formulir dan gambarnya ada', () {
    for (final a in seedArticles) {
      expect(a.items.length, lessThanOrEqualTo(maxArticleItems), reason: a.id);
      for (final i in a.items) {
        expect(i.name.length, inInclusiveRange(1, 60), reason: i.name);
        expect((i.description ?? '').length, lessThanOrEqualTo(160));
        // Tips Legenda kosong sampai admin mengunggah gambarnya, sedangkan
        // Tahukah Kamu? selalu bergambar dari galeri di server.
        expect(
          articleArtName(i.imagePath),
          a.kind == ArticleKind.tips ? isNull : isNotNull,
          reason: a.id,
        );
      }
    }
  });

  test('tanda sorot hanya di isi, tidak di judul dan ringkasan', () {
    for (final a in seedArticles) {
      expect('${a.title}${a.summary}', isNot(contains('*')), reason: a.id);
      expect('**'.allMatches(a.body).length.isEven, isTrue, reason: a.id);
    }
  });

  test('SQL server tidak memasang gambar di Tips Legenda', () {
    final sql = File('supabase/isi_artikel.sql').readAsStringSync();
    final tips = sql.substring(
      sql.indexOf("('artikel-01', 'tips'"),
      sql.indexOf("'edukasi',"),
    );
    expect(tips, isNot(contains('gambar:')));
  });

  test('SQL server memuat semua tulisan yang sama', () {
    final sql = File('supabase/isi_artikel.sql')
        .readAsStringSync()
        .replaceAll(r'\u00a0', '\u00a0')
        .replaceAll("''", "'");
    for (final a in seedArticles) {
      for (final text in [
        a.title,
        a.summary,
        a.body,
        a.sourceName!,
        a.sourceUrl!,
        ?a.personName,
        ?a.personRole,
        ?a.itemsTitle,
        for (final i in a.items) ...[i.name, ?i.description, ?i.imagePath],
      ]) {
        expect(sql, contains(text), reason: a.id);
      }
    }
  });
}
