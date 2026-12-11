import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  test('SQL server memuat semua artikel', () {
    final sql = File('supabase/isi_artikel.sql').readAsStringSync();
    for (final a in seedArticles) {
      expect(sql, contains(a.title.replaceAll("'", "''")));
      expect(sql, contains(a.sourceUrl!));
    }
  });
}
