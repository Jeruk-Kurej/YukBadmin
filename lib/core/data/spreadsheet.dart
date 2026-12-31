import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../features/manage/data/manage_models.dart' show monthNames;

/// Cara isi satu kolom ditulis.
enum CellKind {
  text,
  number,
  rupiah,

  /// 75 berarti 75%.
  percent,

  /// Tanggal tanpa jam.
  date,
}

class SheetColumn {
  const SheetColumn(
    this.title, {
    this.kind = CellKind.text,
    this.total = false,
  });

  final String title;
  final CellKind kind;

  /// Dijumlah di baris terakhir berkas Excel.
  final bool total;
}

/// Satu tabel laporan: bisa disalin sebagai teks, bisa jadi satu lembar Excel.
class SheetTable {
  const SheetTable({
    required this.name,
    required this.columns,
    required this.rows,
  });

  final String name;
  final List<SheetColumn> columns;

  /// Isinya String, int, DateTime, atau null, urut sesuai [columns].
  final List<List<Object?>> rows;
}

/// "9 Des 2026"
String sheetDate(DateTime d) =>
    '${d.day} ${monthNames[d.month - 1].substring(0, 3)} ${d.year}';

/// Tabel sebagai teks. Kolomnya dipisah tab, jadi langsung terbagi per kolom
/// saat ditempel di Google Sheets atau Excel.
String tableText(SheetTable table) {
  String cell(Object? value, CellKind kind) => switch (value) {
    null => '',
    final DateTime d => sheetDate(d),
    final int n when kind == CellKind.percent => '$n%',
    final int n => '$n',
    _ => _plain('$value'),
  };
  return [
    [for (final c in table.columns) c.title],
    for (final row in table.rows)
      [for (final (i, c) in table.columns.indexed) cell(row[i], c.kind)],
  ].map((cells) => '${cells.join('\t')}\n').join();
}

/// Satu baris tanpa tab. Yang berawalan tanda rumus (nama diketik orang lain)
/// diberi kutip di depan supaya tidak dijalankan sebagai rumus.
String _plain(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return clean.startsWith(RegExp(r'[=+\-@]')) ? "'$clean" : clean;
}

/// Nama berkas tanpa tanda yang ditolak Android, iPhone, atau Windows.
String safeFileName(String name, String extension) {
  final clean = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return '$clean.$extension';
}

/// Berkas .xlsx berisi satu lembar per tabel.
Uint8List xlsxBytes(List<SheetTable> tables) {
  final names = _sheetNames(tables);
  final archive = Archive();
  void add(String path, String xml) => archive.addFile(
    ArchiveFile.bytes(
      path,
      utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$xml',
      ),
    ),
  );
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const package = 'http://schemas.openxmlformats.org/package/2006';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final sheets = [for (var i = 1; i <= tables.length; i++) i];
  add(
    '[Content_Types].xml',
    '<Types xmlns="$package/content-types">'
        '<Default Extension="rels" '
        'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" '
        'ContentType="$type.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="$type.styles+xml"/>'
        '${sheets.map((i) => '<Override PartName="/xl/worksheets/sheet$i.xml" '
            'ContentType="$type.worksheet+xml"/>').join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="$package/relationships">'
        '<Relationship Id="rId1" Type="$rel/officeDocument" '
        'Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="$main" xmlns:r="$rel"><sheets>'
        '${sheets.map((i) => '<sheet name="${_escape(names[i - 1])}" '
            'sheetId="$i" r:id="rId$i"/>').join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$package/relationships">'
        '${sheets.map((i) => '<Relationship Id="rId$i" Type="$rel/worksheet" '
            'Target="worksheets/sheet$i.xml"/>').join()}'
        '<Relationship Id="rId${tables.length + 1}" Type="$rel/styles" '
        'Target="styles.xml"/></Relationships>',
  );
  add('xl/styles.xml', _styles(main));
  for (final (i, table) in tables.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheet(table, main, first: i == 0));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// Nama lembar: paling panjang 31 huruf, tanpa tanda yang dilarang Excel, dan
/// tidak kembar.
List<String> _sheetNames(List<SheetTable> tables) {
  final used = <String>{};
  return [
    for (final t in tables)
      () {
        final base = t.name.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
        String cut(int length) =>
            base.length > length ? base.substring(0, length) : base;
        var name = cut(31);
        for (var n = 2; !used.add(name.toLowerCase()); n++) {
          name = '${cut(30 - '$n'.length)} $n';
        }
        return name;
      }(),
  ];
}

// Urutan gaya di styles.xml: biasa, kepala tabel, lima jenis isi, kepala tabel
// angka, lalu lima jenis isi untuk baris jumlah.
const _headStyle = 1;
const _headRightStyle = 7;
const _totalShift = 6;

int _style(CellKind kind) => switch (kind) {
  CellKind.text => 2,
  CellKind.number => 3,
  CellKind.rupiah => 4,
  CellKind.percent => 5,
  CellKind.date => 6,
};

String _styles(String main) {
  String xf(
    int format, {
    int font = 0,
    int fill = 0,
    int border = 0,
    bool right = false,
  }) =>
      '<xf numFmtId="$format" fontId="$font" fillId="$fill" '
      'borderId="$border" xfId="0" applyNumberFormat="1" applyFont="1" '
      'applyFill="1" applyBorder="1"'
      '${right ? ' applyAlignment="1"><alignment horizontal="right"/></xf>' : '/>'}';
  // Biasa, angka, rupiah, persen, tanggal.
  const formats = [0, 3, 164, 9, 165];
  return '<styleSheet xmlns="$main">'
      '<numFmts count="2">'
      '<numFmt numFmtId="164" formatCode="&quot;Rp&quot;#,##0;-&quot;Rp&quot;#,##0"/>'
      '<numFmt numFmtId="165" formatCode="d mmm yyyy"/></numFmts>'
      '<fonts count="3">'
      '<font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF13283F"/>'
      '</patternFill></fill></fills>'
      '<borders count="2">'
      '<border><left/><right/><top/><bottom/><diagonal/></border>'
      '<border><left/><right/><top style="thin"><color rgb="FF13283F"/></top>'
      '<bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" '
      'borderId="0"/></cellStyleXfs>'
      '<cellXfs count="${2 + 2 * formats.length + 1}">'
      '${xf(0)}${xf(0, font: 1, fill: 2)}'
      '${formats.map(xf).join()}'
      '${xf(0, font: 1, fill: 2, right: true)}'
      '${formats.map((f) => xf(f, font: 2, border: 1)).join()}'
      '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" '
      'builtinId="0"/></cellStyles></styleSheet>';
}

String _sheet(SheetTable table, String main, {required bool first}) {
  final columns = table.columns;
  final count = table.rows.length;
  String cell(int column, int row, int style, Object? value, CellKind kind) {
    final at = '${_letters(column)}$row';
    final number = switch (value) {
      final int n when kind == CellKind.percent => '${n / 100}',
      final int n => '$n',
      final DateTime d => '${_serial(d)}',
      _ => null,
    };
    if (number != null) return '<c r="$at" s="$style"><v>$number</v></c>';
    final text = _escape('${value ?? ''}');
    if (text.isEmpty) return '<c r="$at" s="$style"/>';
    return '<c r="$at" s="$style" t="inlineStr">'
        '<is><t xml:space="preserve">$text</t></is></c>';
  }

  final rows = StringBuffer();
  if (columns.isNotEmpty) {
    rows.write('<row r="1">');
    for (final (i, c) in columns.indexed) {
      final head = c.kind == CellKind.text ? _headStyle : _headRightStyle;
      rows.write(cell(i, 1, head, c.title, CellKind.text));
    }
    rows.write('</row>');
  }
  for (final (r, row) in table.rows.indexed) {
    rows.write('<row r="${r + 2}">');
    for (final (i, c) in columns.indexed) {
      rows.write(cell(i, r + 2, _style(c.kind), row[i], c.kind));
    }
    rows.write('</row>');
  }
  if (count > 0 && columns.any((c) => c.total)) {
    final at = count + 2;
    rows.write('<row r="$at">');
    for (final (i, c) in columns.indexed) {
      final style = _style(c.kind) + _totalShift;
      if (!c.total) {
        rows.write(cell(i, at, style, i == 0 ? 'Jumlah' : null, CellKind.text));
        continue;
      }
      final sum = table.rows.fold(0, (s, row) => s + (row[i] as int? ?? 0));
      final letters = _letters(i);
      rows.write(
        '<c r="$letters$at" s="$style">'
        '<f>SUM(${letters}2:$letters${count + 1})</f><v>$sum</v></c>',
      );
    }
    rows.write('</row>');
  }
  final widths = [
    for (final (i, c) in columns.indexed)
      '<col min="${i + 1}" max="${i + 1}" width="${_width(table, i, c)}" '
          'customWidth="1"/>',
  ].join();
  return '<worksheet xmlns="$main">'
      '<sheetViews><sheetView workbookViewId="0"'
      '${first ? ' tabSelected="1"' : ''}>'
      // Kepala tabel tetap terlihat saat digeser.
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" '
      'state="frozen"/></sheetView></sheetViews>'
      '${widths.isEmpty ? '' : '<cols>$widths</cols>'}'
      '<sheetData>$rows</sheetData></worksheet>';
}

/// Lebar kolom mengikuti isi terpanjang, supaya angkanya tidak jadi "####".
int _width(SheetTable table, int column, SheetColumn c) {
  int length(Object? value) => switch (value) {
    null => 0,
    final int n when c.kind == CellKind.rupiah => '$n'.length * 4 ~/ 3 + 4,
    DateTime() => 12,
    _ => '$value'.length,
  };
  final longest = [
    for (final row in table.rows) length(row[column]),
    if (c.total)
      length(table.rows.fold<int>(0, (s, r) => s + (r[column] as int? ?? 0))),
  ].fold(c.title.length, (a, b) => a > b ? a : b);
  return (longest + 3).clamp(9, 48);
}

/// Hari sejak 30 Desember 1899, cara Excel menyimpan tanggal.
int _serial(DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).difference(DateTime.utc(1899, 12, 30)).inDays;

/// 0 = A, 25 = Z, 26 = AA.
String _letters(int column) {
  var letters = '';
  for (var n = column; n >= 0; n = n ~/ 26 - 1) {
    letters = String.fromCharCode(65 + n % 26) + letters;
  }
  return letters;
}

String _escape(String text) => const HtmlEscape(HtmlEscapeMode.attribute)
    .convert(
      text.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), ''),
    );
