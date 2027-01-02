import 'gear_models.dart';

/// Kata warna yang biasa ditulis toko di nama produk.
const _colors = {
  'hitam', 'putih', 'merah', 'biru', 'hijau', 'kuning', 'abu', 'abu-abu', //
  'oranye', 'ungu', 'pink', 'cokelat', 'coklat', 'krem', 'cream', 'emas',
  'perak', 'navy', 'tosca', 'lime', 'black', 'white', 'red', 'blue', 'green',
  'yellow', 'grey', 'gray', 'orange', 'purple', 'brown', 'gold', 'silver',
};

/// Nama produk dipisah menjadi nama dasarnya dan warnanya.
({String base, String color}) _split(String name) {
  final base = <String>[];
  final color = <String>[];
  for (final word in name.toLowerCase().split(RegExp(r'[\s/,()]+'))) {
    if (word.isEmpty) continue;
    (_colors.contains(word) ? color : base).add(word);
  }
  return (base: base.join(' '), color: color.join(' '));
}

/// Produk yang sama dengan warna lain di toko yang sama: namanya sama persis
/// kecuali kata warnanya, misalnya "Yonex Dominant 7" dan "Yonex Dominant 7
/// Hitam". Yang stoknya ada lebih dulu.
List<({Product product, String color})> colorVariants(
  Product product,
  List<Product> all,
) {
  final own = _split(product.name);
  if (own.base.isEmpty) return const [];
  final found = <({Product product, String color})>[];
  for (final p in all) {
    if (p.id == product.id ||
        p.shopId != product.shopId ||
        p.category != product.category) {
      continue;
    }
    final other = _split(p.name);
    if (other.base != own.base || other.color == own.color) continue;
    final color = other.color;
    found.add((
      product: p,
      color: color.isEmpty
          ? p.name
          : color[0].toUpperCase() + color.substring(1),
    ));
  }
  return [
    ...found.where((v) => v.product.inStock),
    ...found.where((v) => !v.product.inStock),
  ];
}
