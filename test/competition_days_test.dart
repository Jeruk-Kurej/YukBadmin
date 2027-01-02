import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/data/competition_repository.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;

/// Tanggal, kategori, dan lomba selesai di Info lomba.
final _now = DateTime(2026, 12, 1, 9);

class _Semua extends CompetitionsNotifier {
  @override
  Future<List<Competition>> build() async => [
    ...seedCompetitions(_now),
    seedCompetitions(_now).last.copyWith(status: CompetitionStatus.ditolak),
  ];
}

void main() {
  group('hari lomba', () {
    String days(
      DateTime a,
      DateTime b, {
      bool year = false,
      bool long = false,
    }) => competitionDays(a, b, year: year, long: long);

    test('sebulan: bulannya ditulis penuh, tahunnya kalau diminta', () {
      final a = DateTime(2027, 1, 18), b = DateTime(2027, 1, 19);
      expect(days(a, b), '18–19 Januari');
      expect(days(a, b, year: true), '18–19 Januari 2027');
      expect(days(a, a), '18 Januari');
    });

    test('lintas bulan disingkat, kecuali di daftar', () {
      final a = DateTime(2026, 10, 31), b = DateTime(2026, 11, 4);
      expect(days(a, b), '31 Okt–4 Nov');
      expect(days(a, b, year: true), '31 Okt–4 Nov 2026');
      expect(days(a, b, year: true, long: true), '31 Oktober–4 November 2026');
    });

    test('lintas tahun selalu memuat kedua tahunnya', () {
      expect(
        days(DateTime(2026, 12, 31), DateTime(2027, 1, 1)),
        '31 Des 2026–1 Jan 2027',
      );
    });
  });

  group('kategori tanpa batas dikelompokkan', () {
    List<(String, String, int)>? groups(String text) =>
        groupCompetitionCategories(splitCompetitionCategories(text));

    test('tunggal dan ganda', () {
      expect(
        groups('Tunggal putra, Tunggal putri, Ganda putra, Ganda campuran'),
        [('Tunggal', 'Putra dan putri', 1), ('Ganda', 'Putra dan campuran', 2)],
      );
      expect(
        groups('Ganda putra, Ganda putri, Ganda campuran, Ganda bebas, Beregu'),
        [('Ganda', 'Putra, putri, campuran, bebas', 2), ('Beregu', '', 3)],
      );
    });

    test('yang punya usia, level, atau nama sendiri ditulis satu per satu', () {
      expect(groups('Ganda putra (level D–C), Ganda putri'), isNull);
      expect(groups('Ganda putra, Veteran 40+'), isNull);
      expect(groups(''), isNull);
    });
  });

  test('lomba selesai: hanya yang pernah tayang', () async {
    final c = ProviderContainer(
      overrides: [
        nowProvider.overrideWithValue(() => _now),
        competitionsProvider.overrideWith(_Semua.new),
      ],
    );
    addTearDown(c.dispose);
    await c.read(competitionsProvider.future);
    expect(c.read(finishedCompetitionsProvider).map((x) => x.id), ['l-4']);
  });
}
