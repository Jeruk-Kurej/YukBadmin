import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/shop/data/shop_advice.dart';
import 'package:yukbadmin/features/shop/data/stats_models.dart';

Product _product(String id, {bool inStock = true}) => Product(
  id: id,
  shopId: 'toko',
  name: 'Produk $id',
  category: GearCategory.grip,
  price: 10000,
  inStock: inStock,
  description: '',
);

ShopStats _stats(List<(String id, int taps, int contacts)> rows, {int? taps}) =>
    ShopStats(
      impressions: 500,
      taps: taps ?? rows.fold(0, (sum, r) => sum + r.$2),
      contacts: rows.fold(0, (sum, r) => sum + r.$3),
      topProducts: [
        for (final (id, taps, contacts) in rows)
          TopProduct(productId: id, name: id, taps: taps, contacts: contacts),
      ],
    );

List<(AdviceKind, String, int)> _of(
  ShopStats stats,
  List<Product> products,
) => [
  for (final a in shopAdvice(stats, products)) (a.kind, a.product.id, a.count),
];

void main() {
  final a = _product('a');
  final b = _product('b');
  final empty = _product('c', inStock: false);

  test('belum 20 kali dibuka: belum ada saran', () {
    expect(_of(_stats([('a', 19, 0)]), [a]), isEmpty);
    expect(_of(_stats([('a', 20, 0)]), [a]), [(AdviceKind.sepi, 'a', 0)]);
  });

  test('sering dibuka tapi kurang dari 1 dari 10 yang bertanya', () {
    expect(_of(_stats([('a', 40, 3)]), [a]), [(AdviceKind.sepi, 'a', 3)]);
    // Tepat 1 dari 10 sudah wajar, jadi bukan "jarang ditanya".
    expect(_of(_stats([('a', 40, 4)]), [a]), [(AdviceKind.laris, 'a', 4)]);
  });

  test('urutannya: jarang ditanya, paling ditanya, lalu stok habis', () {
    expect(
      _of(_stats([('a', 40, 2), ('b', 28, 8), ('c', 18, 4)]), [a, b, empty]),
      [
        (AdviceKind.sepi, 'a', 2),
        (AdviceKind.laris, 'b', 8),
        (AdviceKind.habis, 'c', 18),
      ],
    );
  });

  test('satu produk paling banyak mendapat satu saran', () {
    // "a" paling sering ditanya sekaligus jarang dibanding kali dibuka.
    expect(_of(_stats([('a', 100, 9), ('b', 30, 5)]), [a, b]), [
      (AdviceKind.sepi, 'a', 9),
      (AdviceKind.laris, 'b', 5),
    ]);
  });

  test('stok habis yang jarang dicari dan produk terhapus dilewati', () {
    expect(_of(_stats([('c', 4, 0), ('hilang', 60, 0)]), [empty]), isEmpty);
  });

  test('tiap saran punya kalimat dan tombolnya', () {
    final list = shopAdvice(
      _stats([('a', 40, 2), ('b', 28, 8), ('c', 18, 4)]),
      [a, b, empty],
    );
    expect(
      [for (final x in list) x.title],
      [
        'Produk a sering dibuka, tapi jarang ditanya',
        'Produk b paling sering ditanya',
        'Produk c dicari, tapi stoknya habis',
      ],
    );
    expect(
      [for (final x in list) x.action],
      ['Ubah produk', 'Lihat produk', 'Ubah stok'],
    );
  });
}
