import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/gear/data/opening_hours.dart';

/// Jam buka toko seperti contoh: Minggu tutup, Senin–Jumat 10.00–16.00,
/// Sabtu 10.00–15.00.
final _hours = OpeningHours([
  for (var d = 1; d <= 5; d++) const DayHours(open: 600, close: 960),
  const DayHours(open: 600, close: 900),
  null,
]);

/// Senin, 7 Desember 2026.
DateTime _mon(int h, [int m = 0]) => DateTime(2026, 12, 7, h, m);

void main() {
  group('status buka', () {
    test('sedang buka menyebut jam tutup', () {
      final s = _hours.statusAt(_mon(11));
      expect(s.isOpen, isTrue);
      expect(s.text, 'Buka · tutup 16.00');
      expect(s.after, 'Sampai 16.00');
    });

    test('sebelum buka menyebut jam buka hari ini', () {
      final s = _hours.statusAt(_mon(8, 30));
      expect(s.isOpen, isFalse);
      expect(s.text, 'Tutup · buka 10.00');
      expect(s.after, 'Buka 10.00');
    });

    test('tepat jam tutup sudah tutup, buka besok', () {
      expect(_hours.statusAt(_mon(16)).text, 'Tutup · buka besok 10.00');
    });

    test('Sabtu sore melewati Minggu yang libur ke Senin', () {
      final saturday = DateTime(2026, 12, 12, 15, 30);
      expect(_hours.statusAt(saturday).text, 'Tutup · buka Senin 10.00');
    });

    test('semua hari libur', () {
      final closed = OpeningHours(List.filled(7, null));
      expect(closed.statusAt(_mon(11)).text, 'Tutup');
      expect(closed.statusAt(_mon(11)).after, isNull);
    });
  });

  test('ringkasan mengelompokkan hari berurutan yang jamnya sama', () {
    expect(_hours.summary, 'Sen–Jum 10.00–16.00, Sab 10.00–15.00, Min tutup');
    final everyDay = OpeningHours(
      List.filled(7, const DayHours(open: 540, close: 1260)),
    );
    expect(everyDay.summary, 'Setiap hari 09.00–21.00');
  });

  test('JSON bolak-balik', () {
    final back = OpeningHours.fromJson(_hours.toJson());
    expect(back, _hours);
    expect(_hours.toJson().first, {'open': '10:00', 'close': '16:00'});
    expect(_hours.toJson().last, isNull);
  });

  test('pemeriksaan isian', () {
    expect(_hours.error, isNull);
    expect(
      OpeningHours(List.filled(7, null)).error,
      'Pilih minimal satu hari buka.',
    );
    expect(
      OpeningHours([
        const DayHours(open: 960, close: 600),
        ...List.filled(6, null),
      ]).error,
      'Jam tutup Senin harus setelah jam bukanya.',
    );
  });
}
