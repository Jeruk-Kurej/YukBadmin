import 'dart:math';

/// Menjalankan [run] untuk tiap isi [items], paling banyak [width] sekaligus,
/// dan mengembalikan hasilnya dalam urutan yang sama.
///
/// Dipakai untuk permintaan ke server yang jumlahnya ikut data. Satu per satu
/// membuat pengguna menunggu semuanya berjejer; semuanya sekaligus membebani
/// HP lama. Begitu satu gagal, sisanya tidak dimulai lagi.
Future<List<R>> inParallel<T, R>(
  List<T> items,
  Future<R> Function(T item) run, {
  int width = 6,
}) async {
  final results = List<R?>.filled(items.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < items.length) {
      final i = next++;
      try {
        results[i] = await run(items[i]);
      } on Object {
        next = items.length;
        rethrow;
      }
    }
  }

  await Future.wait([
    for (var i = 0; i < min(width, items.length); i++) worker(),
  ]);
  return results.cast<R>();
}
