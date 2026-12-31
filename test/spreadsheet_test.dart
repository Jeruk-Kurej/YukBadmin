import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/spreadsheet.dart';

final _kas = SheetTable(
  name: 'Per bulan',
  columns: const [
    SheetColumn('Bulan'),
    SheetColumn('Sesi', kind: CellKind.number, total: true),
    SheetColumn('Masuk', kind: CellKind.rupiah, total: true),
  ],
  rows: const [
    ['Desember 2026', 2, 90000],
    ['November 2026', 4, 1250000],
  ],
);

/// Isi satu berkas di dalam .xlsx.
String _part(List<int> bytes, String path) =>
    utf8.decode(ZipDecoder().decodeBytes(bytes).findFile(path)!.content);

void main() {
  group('teks untuk ditempel', () {
    test('kolom dipisah tab, angka apa adanya', () {
      expect(
        tableText(_kas),
        'Bulan\tSesi\tMasuk\n'
        'Desember 2026\t2\t90000\n'
        'November 2026\t4\t1250000\n',
      );
    });

    test('tab dan baris baru di dalam sel tidak merusak kolom', () {
      final text = tableText(
        const SheetTable(
          name: 'x',
          columns: [SheetColumn('Catatan'), SheetColumn('Lain')],
          rows: [
            ['air\tmineral\n2 dus', null],
          ],
        ),
      );
      expect(text, 'Catatan\tLain\nair mineral 2 dus\t\n');
    });

    test('nama yang mirip rumus tetap jadi teks', () {
      final text = tableText(
        const SheetTable(
          name: 'x',
          columns: [SheetColumn('Member')],
          rows: [
            ['=HYPERLINK("http://a")'],
            ['+62812'],
          ],
        ),
      );
      expect(text.split('\n')[1], "'=HYPERLINK(\"http://a\")");
      expect(text.split('\n')[2], "'+62812");
    });

    test('tanggal dan persen ditulis seperti di Excel', () {
      final text = tableText(
        SheetTable(
          name: 'x',
          columns: const [
            SheetColumn('Tanggal', kind: CellKind.date),
            SheetColumn('Hadir', kind: CellKind.percent),
          ],
          rows: [
            [DateTime(2026, 12, 9, 19), 75],
          ],
        ),
      );
      expect(text.split('\n')[1], '9 Des 2026\t75%');
    });
  });

  group('berkas Excel', () {
    test('punya semua bagian yang wajib dan satu lembar per tabel', () {
      final bytes = xlsxBytes([
        _kas,
        const SheetTable(name: 'Belum bayar', columns: [], rows: []),
      ]);
      final names = [for (final f in ZipDecoder().decodeBytes(bytes)) f.name];
      expect(
        names,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
          'xl/worksheets/sheet2.xml',
        ]),
      );
      expect(
        _part(bytes, 'xl/workbook.xml'),
        allOf(contains('name="Per bulan"'), contains('name="Belum bayar"')),
      );
    });

    test('angka tetap angka, rupiah berformat Rp, jumlahnya rumus', () {
      final sheet = _part(xlsxBytes([_kas]), 'xl/worksheets/sheet1.xml');
      expect(sheet, contains('<v>90000</v>'));
      expect(sheet, contains('<f>SUM(C2:C3)</f><v>1340000</v>'));
      expect(sheet, contains('<f>SUM(B2:B3)</f><v>6</v>'));
      expect(sheet, contains('Desember 2026'));
      expect(
        _part(xlsxBytes([_kas]), 'xl/styles.xml'),
        contains('&quot;Rp&quot;#,##0'),
      );
    });

    test('tanggal jadi tanggal Excel, persen jadi pecahan', () {
      final sheet = _part(
        xlsxBytes([
          SheetTable(
            name: 'x',
            columns: const [
              SheetColumn('Tanggal', kind: CellKind.date),
              SheetColumn('Hadir', kind: CellKind.percent),
            ],
            rows: [
              [DateTime(2026, 12, 9, 19), 75],
            ],
          ),
        ]),
        'xl/worksheets/sheet1.xml',
      );
      // 9 Desember 2026 = hari ke-46365 sejak 30 Desember 1899.
      expect(sheet, contains('<v>46365</v>'));
      expect(sheet, contains('<v>0.75</v>'));
    });

    test('tanda khusus dan huruf kendali tidak merusak berkas', () {
      final sheet = _part(
        xlsxBytes([
          const SheetTable(
            name: 'x',
            columns: [SheetColumn('Nama')],
            rows: [
              ['Andi & "Budi" <PB>\u0007'],
            ],
          ),
        ]),
        'xl/worksheets/sheet1.xml',
      );
      expect(sheet, contains('Andi &amp; &quot;Budi&quot; &lt;PB&gt;'));
      expect(sheet, isNot(contains('\u0007')));
    });

    test('nama lembar dirapikan sesuai aturan Excel dan tidak kembar', () {
      final book = _part(
        xlsxBytes([
          const SheetTable(name: 'Kas 1/12: a*b?', columns: [], rows: []),
          const SheetTable(name: 'Kas 1/12: a*b?', columns: [], rows: []),
          SheetTable(name: 'n' * 40, columns: const [], rows: const []),
        ]),
        'xl/workbook.xml',
      );
      expect(book, contains('name="Kas 1 12  a b"'));
      expect(book, contains('name="Kas 1 12  a b 2"'));
      expect(book, contains('name="${'n' * 31}"'));
    });

    test('tabel kosong tidak punya baris jumlah', () {
      final sheet = _part(
        xlsxBytes([
          SheetTable(name: 'x', columns: _kas.columns, rows: const []),
        ]),
        'xl/worksheets/sheet1.xml',
      );
      expect(sheet, isNot(contains('<f>')));
    });
  });

  test('nama berkas aman di semua HP', () {
    expect(
      safeFileName('Laporan kas PB "A/B": Jaya?', 'xlsx'),
      'Laporan kas PB A B Jaya.xlsx',
    );
  });
}
