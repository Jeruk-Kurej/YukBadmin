import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/gear/data/advisor.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/product_variants.dart';

Product _shoe(
  String id,
  String name, {
  String shop = 't1',
  GearCategory category = GearCategory.sepatu,
  bool inStock = true,
}) => Product(
  id: id,
  shopId: shop,
  name: name,
  category: category,
  price: 580000,
  inStock: inStock,
  description: '',
);

Product _racket(RacketWeight w, RacketBalance b, RacketFlex f) => Product(
  id: '${w.name}-${b.name}-${f.name}',
  shopId: 't1',
  name: 'Raket',
  category: GearCategory.raket,
  price: 1,
  inStock: true,
  description: '',
  racket: RacketSpec(weight: w, balance: b, flex: f),
);

void main() {
  group('warna lain', () {
    final putih = _shoe('a', 'Yonex Dominant 7');
    final hitam = _shoe('b', 'Yonex Dominant 7 Hitam');
    final dua = _shoe('c', 'Yonex Dominant 7 Putih Hitam');

    test('nama yang bedanya hanya warna', () {
      final all = [putih, hitam, dua, _shoe('d', 'Li-Ning Aero Tech')];
      expect(colorVariants(putih, all).map((v) => (v.product.id, v.color)), [
        ('b', 'Hitam'),
        ('c', 'Putih hitam'),
      ]);
      // Yang tidak menulis warnanya disebut dengan namanya.
      expect(colorVariants(hitam, all).map((v) => v.color), [
        'Yonex Dominant 7',
        'Putih hitam',
      ]);
    });

    test('toko atau kategori lain tidak ikut, yang habis di belakang', () {
      final habis = _shoe('x', 'Yonex Dominant 7 Merah', inStock: false);
      final all = [
        putih,
        habis,
        hitam,
        _shoe('y', 'Yonex Dominant 7 Biru', shop: 't2'),
        _shoe('z', 'Yonex Dominant 7 Biru', category: GearCategory.pakaian),
        // Nama yang sama persis bukan warna lain.
        _shoe('s', 'Yonex Dominant 7'),
      ];
      expect(colorVariants(putih, all).map((v) => v.product.id), ['b', 'x']);
    });

    test('nama yang isinya hanya warna tidak dicocokkan', () {
      expect(
        colorVariants(_shoe('1', 'Hitam'), [
          _shoe('1', 'Hitam'),
          _shoe('2', 'Putih'),
        ]),
        isEmpty,
      );
    });
  });

  group('alasan saran raket', () {
    List<Reason> reasons(
      Product p, {
      SkillGroup skill = SkillGroup.pemula,
      CourtPosition position = CourtPosition.belumTahu,
    }) => const GearAdvisor()
        .rackets(
          [p],
          skill: skill,
          style: PlayStyle.belumTahu,
          position: position,
        )
        .single
        .reasons;

    test('tiap alasan membawa pilihan dan yang dimiliki raketnya', () {
      final r = reasons(
        _racket(RacketWeight.u5, RacketBalance.even, RacketFlex.flexible),
      );
      expect(r.map((x) => x.label), ['Berat', 'Titik berat', 'Batang']);
      expect(r[0].options, ['3U', '4U', '5U']);
      expect(r.map((x) => x.chosen), [2, 1, 0]);
      expect(r.every((x) => x.matched), isTrue);
    });

    test('4U untuk pemula dijelaskan lebih berat, bukan lebih ringan', () {
      final berat = reasons(
        _racket(RacketWeight.u4, RacketBalance.even, RacketFlex.flexible),
      ).first;
      expect(berat.matched, isFalse);
      expect(berat.text, contains('lebih berat'));
    });

    test('posisi menulis posisi pemain, tanpa pilihan spesifikasi', () {
      final r = reasons(
        _racket(RacketWeight.u5, RacketBalance.headLight, RacketFlex.medium),
        position: CourtPosition.depan,
      ).last;
      expect(r.label, 'Posisi');
      expect(r.options, isEmpty);
      expect(r.matched, isTrue);
    });
  });
}
