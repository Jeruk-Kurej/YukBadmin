// Jam buka toko per hari, supaya pemain tahu toko sedang buka atau tutup.

/// Nama hari, indeks 0 = Senin sampai 6 = Minggu (sama dengan
/// `DateTime.weekday - 1`).
const dayNames = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];
const _dayShort = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

/// Jam dalam menit sejak tengah malam, ditulis "10.00".
String formatClock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}.'
    '${(minutes % 60).toString().padLeft(2, '0')}';

String _dbClock(int minutes) => formatClock(minutes).replaceFirst('.', ':');

int _parseClock(String s) {
  final parts = s.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

/// Jam buka satu hari, dalam menit sejak tengah malam. Tidak melewati
/// tengah malam.
class DayHours {
  const DayHours({required this.open, required this.close});

  final int open;
  final int close;

  String get text => '${formatClock(open)}–${formatClock(close)}';

  @override
  bool operator ==(Object other) =>
      other is DayHours && other.open == open && other.close == close;

  @override
  int get hashCode => Object.hash(open, close);
}

/// Sedang buka atau tutup, dengan kalimat untuk pemain.
class OpenStatus {
  const OpenStatus(this.isOpen, [this.next]);
  final bool isOpen;

  /// Perubahan berikutnya: "tutup 20.00", "buka besok 09.00". Null kalau tidak
  /// ada hari buka sama sekali.
  final String? next;

  String get word => isOpen ? 'Buka' : 'Tutup';

  /// "Buka · tutup 20.00".
  String get text => next == null ? word : '$word · $next';

  /// Kelanjutan [word] di papan pintu: "Sampai 20.00", "Buka besok 09.00".
  String? get after => switch (next) {
    null => null,
    final n when isOpen => n.replaceFirst('tutup', 'Sampai'),
    final n => n[0].toUpperCase() + n.substring(1),
  };
}

/// Jam buka seminggu. Null di suatu hari berarti tutup.
class OpeningHours {
  /// Tepat tujuh isian, Senin sampai Minggu.
  const OpeningHours(this.days);

  final List<DayHours?> days;

  /// Status pada [now] (waktu HP pemain, sama dengan zona toko di
  /// Indonesia untuk penggunaan sekarang).
  OpenStatus statusAt(DateTime now) {
    final today = now.weekday - 1;
    final minute = now.hour * 60 + now.minute;
    final t = days[today];
    if (t != null && minute >= t.open && minute < t.close) {
      return OpenStatus(true, 'tutup ${formatClock(t.close)}');
    }
    if (t != null && minute < t.open) {
      return OpenStatus(false, 'buka ${formatClock(t.open)}');
    }
    for (var i = 1; i <= 7; i++) {
      final d = days[(today + i) % 7];
      if (d == null) continue;
      final when = i == 1 ? 'besok' : dayNames[(today + i) % 7];
      return OpenStatus(false, 'buka $when ${formatClock(d.open)}');
    }
    return const OpenStatus(false);
  }

  /// Ringkasan pendek, misalnya "Sen–Jum 10.00–16.00, Min tutup". Disimpan
  /// juga di kolom `hours` untuk tampilan lama.
  String get summary {
    if (days.every((d) => d != null && d == days.first)) {
      return 'Setiap hari ${days.first!.text}';
    }
    final parts = <String>[];
    var start = 0;
    for (var i = 1; i <= 7; i++) {
      if (i < 7 && days[i] == days[start]) continue;
      final range = start == i - 1
          ? _dayShort[start]
          : '${_dayShort[start]}–${_dayShort[i - 1]}';
      parts.add('$range ${days[start]?.text ?? 'tutup'}');
      start = i;
    }
    return parts.join(', ');
  }

  /// Pesan untuk isian yang salah, atau null kalau benar.
  String? get error {
    if (days.every((d) => d == null)) return 'Pilih minimal satu hari buka.';
    for (final (i, d) in days.indexed) {
      if (d != null && d.close <= d.open) {
        return 'Jam tutup ${dayNames[i]} harus setelah jam bukanya.';
      }
    }
    return null;
  }

  OpeningHours withDay(int index, DayHours? hours) =>
      OpeningHours([...days]..[index] = hours);

  /// Kolom `shops.opening_hours`: tujuh isian Senin–Minggu,
  /// `{"open":"10:00","close":"16:00"}` atau null.
  List<Map<String, String>?> toJson() => [
    for (final d in days)
      d == null ? null : {'open': _dbClock(d.open), 'close': _dbClock(d.close)},
  ];

  static OpeningHours fromJson(Object? json) => OpeningHours([
    for (final d in json! as List)
      d == null
          ? null
          : DayHours(
              open: _parseClock((d as Map)['open'] as String),
              close: _parseClock(d['close'] as String),
            ),
  ]);

  /// Isian awal formulir: Senin–Sabtu 09.00–20.00, Minggu tutup.
  static const starter = OpeningHours([
    _nineToEight,
    _nineToEight,
    _nineToEight,
    _nineToEight,
    _nineToEight,
    _nineToEight,
    null,
  ]);
  static const _nineToEight = DayHours(open: 540, close: 1200);

  @override
  bool operator ==(Object other) =>
      other is OpeningHours &&
      List.generate(7, (i) => days[i] == other.days[i]).every((x) => x);

  @override
  int get hashCode => Object.hashAll(days);
}
