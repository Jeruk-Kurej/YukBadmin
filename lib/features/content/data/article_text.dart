/// Isi artikel ditulis admin sebagai teks biasa. Di sini teks itu dipecah
/// menjadi bagian yang masing-masing punya bentuk sendiri di layar:
///
/// - satu baris penuh di antara tanda kutip: ucapan aslinya. Baris di bawahnya
///   mencatat di mana dan kapan diucapkan, tidak tampil di layar
/// - baris pendek berakhir ":" atau "?", langsung diikuti isinya: judul kecil
/// - "1. Judul: kalimat" atau "- Istilah: kalimat": daftar
/// - "Keliru: ..." lalu "Benar: ...": dua kotak berdampingan
/// - "Catatan: ...": keterangan kecil di akhir
/// - "**kata**": bagian penting yang disorot
library;

sealed class ArticleBlock {
  const ArticleBlock();
}

class ArticleParagraph extends ArticleBlock {
  const ArticleParagraph(this.text);
  final String text;
}

/// Ucapan asli seseorang, tanpa tanda kutipnya. Hanya untuk kata-kata yang
/// benar-benar diucapkan orangnya.
class ArticleQuote extends ArticleBlock {
  const ArticleQuote(this.text, {this.from});
  final String text;

  /// Di mana dan kapan diucapkan, misalnya "Antara, 27 Februari 2024". Hanya
  /// catatan tim: di layar cukup nama orangnya.
  final String? from;
}

/// Judul kecil di atas paragraf atau daftar, tanpa titik duanya.
class ArticleHeading extends ArticleBlock {
  const ArticleHeading(this.text);
  final String text;
}

/// Keterangan kecil, misalnya kapan dan di mana ucapannya disampaikan.
class ArticleNote extends ArticleBlock {
  const ArticleNote(this.text);
  final String text;
}

/// Anggapan yang keliru dan yang benarnya.
class ArticleVerdict extends ArticleBlock {
  const ArticleVerdict({required this.wrong, required this.right});
  final String wrong;
  final String right;
}

/// Satu poin: istilah di depan titik dua (kalau ada) dan penjelasannya.
typedef ArticlePoint = ({String? term, String text});

/// Daftar poin, dari baris bertanda "-" maupun bernomor "1. ", "2. ".
class ArticleBullets extends ArticleBlock {
  const ArticleBullets(this.items);
  final List<ArticlePoint> items;
}

final _bullet = RegExp(r'^[-•*]\s+');
final _step = RegExp(r'^(\d{1,2})[.)]\s+');
final _wrong = RegExp(r'^(Keliru|Salah):\s+');
final _right = RegExp(r'^Benar:\s+');
final _note = RegExp(r'^Catatan:\s+');
final _said = RegExp(r'^[“"]([^“”"]+)[”"]$');

/// Judul kecil paling panjang.
const _headingLength = 60;

/// Memecah isi artikel menjadi bagian-bagiannya.
List<ArticleBlock> parseArticleBody(String body) {
  final blocks = <ArticleBlock>[];
  final para = <String>[];
  final points = <ArticlePoint>[];
  var steps = 0;

  void flushPara({bool beforeList = false}) {
    if (para.isEmpty) return;
    final lines = [...para];
    para.clear();
    if (_verdict(lines) case final verdict?) {
      blocks.add(verdict);
      return;
    }
    if (_said.firstMatch(lines.first) case final said?) {
      final from = lines.skip(1).join(' ');
      blocks.add(
        ArticleQuote(said[1]!.trim(), from: from.isEmpty ? null : from),
      );
      return;
    }
    if ((beforeList || lines.length > 1) && _isHeading(lines.first)) {
      blocks.add(ArticleHeading(_withoutColon(lines.removeAt(0))));
      if (lines.isEmpty) return;
    }
    final text = lines.join(' ');
    blocks.add(
      _note.hasMatch(text)
          ? ArticleNote(text.replaceFirst(_note, ''))
          : ArticleParagraph(text),
    );
  }

  void flushPoints() {
    if (points.isEmpty) return;
    blocks.add(ArticleBullets([...points]));
    points.clear();
    steps = 0;
  }

  void addPoint(String text) {
    flushPara(beforeList: true);
    final colon = text.indexOf(': ');
    // Istilah pendek di depan titik dua ditebalkan, misalnya "Head heavy".
    points.add(
      colon > 0 && colon <= 60
          ? (term: text.substring(0, colon), text: text.substring(colon + 2))
          : (term: null, text: text),
    );
  }

  for (final raw in body.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trim();
    final step = _step.firstMatch(line);
    if (line.isEmpty) {
      flushPara();
      flushPoints();
    } else if (_bullet.hasMatch(line)) {
      addPoint(line.replaceFirst(_bullet, ''));
    } else if (step != null && int.parse(step[1]!) == steps + 1) {
      // Nomor selalu mulai dari 1 dan berurutan. Angka lain di awal baris
      // hanyalah kalimat biasa.
      addPoint(line.substring(step.end));
      steps++;
    } else {
      flushPoints();
      para.add(line);
    }
  }
  flushPara();
  flushPoints();
  return blocks;
}

ArticleVerdict? _verdict(List<String> lines) {
  if (lines.length != 2) return null;
  final wrong = lines.where(_wrong.hasMatch).firstOrNull;
  final right = lines.where(_right.hasMatch).firstOrNull;
  if (wrong == null || right == null) return null;
  return ArticleVerdict(
    wrong: wrong.replaceFirst(_wrong, ''),
    right: right.replaceFirst(_right, ''),
  );
}

bool _isHeading(String line) =>
    line.length <= _headingLength &&
    (line.endsWith(':') || line.endsWith('?')) &&
    !line.contains('. ');

String _withoutColon(String line) =>
    line.endsWith(':') ? line.substring(0, line.length - 1).trim() : line;

/// Kalimat terakhir paragraf yang mengantar sebuah daftar ("Cara melatihnya
/// di PB:"), tanpa titik duanya. Sisanya tetap paragraf.
({String? before, String? lead}) articleLead(String paragraph) {
  final text = paragraph.trim();
  if (!text.endsWith(':')) return (before: text, lead: null);
  final cut = text.lastIndexOf(RegExp(r'[.!?]\s'));
  return (
    before: cut < 0 ? null : text.substring(0, cut + 1),
    lead: text.substring(cut + 1, text.length - 1).trim(),
  );
}

/// Huruf pertama dibesarkan, untuk penjelasan yang di isinya menyambung
/// istilah ("Head heavy: berat di kepala").
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

final _mark = RegExp(r'\*\*(.+?)\*\*');

/// Memisahkan bagian penting ("siapkan **kepala dulu**") dari sisanya. Tanda
/// bintang yang tidak berpasangan dibuang.
List<({String text, bool marked})> markedParts(String text) {
  final parts = <({String text, bool marked})>[];
  void add(String part, {bool marked = false}) {
    final clean = marked ? part : part.replaceAll('**', '');
    if (clean.isNotEmpty) parts.add((text: clean, marked: marked));
  }

  var at = 0;
  for (final m in _mark.allMatches(text)) {
    add(text.substring(at, m.start));
    add(m[1]!, marked: true);
    at = m.end;
  }
  add(text.substring(at));
  return parts;
}
