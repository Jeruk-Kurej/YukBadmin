import '../../gear/data/gear_models.dart';
import 'stats_models.dart';

/// Saran baru ada artinya setelah produk toko dibuka sekian kali.
const minTapsForAdvice = 20;

enum AdviceKind {
  /// Sering dibuka, tapi hampir tidak ada yang bertanya.
  sepi,

  /// Paling sering ditanyakan.
  laris,

  /// Masih dicari padahal stoknya habis.
  habis,
}

/// Satu saran untuk satu produk, dari statistik 30 hari terakhir.
class ShopAdvice {
  const ShopAdvice({
    required this.kind,
    required this.product,
    required this.count,
  });

  final AdviceKind kind;
  final Product product;

  /// Kali ditanyakan, atau kali dibuka untuk [AdviceKind.habis].
  final int count;

  String get title => switch (kind) {
    AdviceKind.sepi => '${product.name} sering dibuka, tapi jarang ditanya',
    AdviceKind.laris => '${product.name} paling sering ditanya',
    AdviceKind.habis => '${product.name} dicari, tapi stoknya habis',
  };

  String get detail => switch (kind) {
    AdviceKind.sepi => 'Tambah foto atau cek lagi harganya.',
    AdviceKind.laris => 'Pastikan stoknya cukup.',
    AdviceKind.habis => 'Isi lagi stoknya, lalu tandai tersedia.',
  };

  String get unit => kind == AdviceKind.habis ? 'dibuka' : 'ditanya';

  String get action => switch (kind) {
    AdviceKind.sepi => 'Ubah produk',
    AdviceKind.laris => 'Lihat produk',
    AdviceKind.habis => 'Ubah stok',
  };
}

/// Saran untuk toko, yang paling perlu ditindak dulu. Satu produk paling
/// banyak mendapat satu saran.
List<ShopAdvice> shopAdvice(ShopStats stats, List<Product> products) {
  if (stats.taps < minTapsForAdvice) return const [];
  final byId = {for (final p in products) p.id: p};
  final seen = [
    for (final t in stats.topProducts)
      if (byId[t.productId] case final p?) (p, t),
  ];
  final out = <ShopAdvice>[];

  // Dibuka 10 kali atau lebih, tapi yang bertanya kurang dari 1 dari 10.
  for (final (p, t) in seen) {
    if (p.inStock && t.taps >= 10 && t.contacts * 10 < t.taps) {
      out.add(ShopAdvice(kind: AdviceKind.sepi, product: p, count: t.contacts));
    }
  }

  final asked = [
    for (final (p, t) in seen)
      if (p.inStock && t.contacts >= 3) (p, t),
  ]..sort((a, b) => b.$2.contacts.compareTo(a.$2.contacts));
  for (final (p, t) in asked) {
    if (out.any((a) => a.product.id == p.id)) continue;
    out.add(ShopAdvice(kind: AdviceKind.laris, product: p, count: t.contacts));
    break;
  }

  for (final (p, t) in seen) {
    if (!p.inStock && t.taps >= 5) {
      out.add(ShopAdvice(kind: AdviceKind.habis, product: p, count: t.taps));
    }
  }
  return out;
}
