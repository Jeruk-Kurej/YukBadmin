import 'gear_models.dart';

/// Kelompok level untuk saran perlengkapan. Lebih sederhana dari tier F–S
/// supaya pemula bisa menjawab.
enum SkillGroup {
  pemula('Baru mulai', 'Level F–E'),
  menengah('Menengah', 'Level D–C'),
  mahir('Mahir', 'Level B–S');

  const SkillGroup(this.label, this.tiers);
  final String label;
  final String tiers;
}

enum PlayStyle {
  menyerang('Suka menyerang', 'Sering smash'),
  bertahan('Lebih bertahan', 'Mengembalikan bola'),
  seimbang('Seimbang', 'Dua-duanya'),
  belumTahu('Belum tahu', 'Kami pilihkan yang umum');

  const PlayStyle(this.label, this.hint);
  final String label;
  final String hint;
}

enum CourtPosition {
  depan('Depan net', 'Main ganda'),
  belakang('Belakang', 'Main ganda'),
  tunggal('Main tunggal', 'Seluruh lapangan'),
  belumTahu('Belum tahu', '');

  const CourtPosition(this.label, this.hint);
  final String label;
  final String hint;
}

/// Satu kriteria saran: spesifikasinya, cocok atau tidak, dan sebabnya.
class Reason {
  const Reason(
    this.matched,
    this.text, {
    required this.label,
    this.options = const [],
    this.chosen,
  });

  final bool matched;
  final String text;

  /// Yang dinilai, misalnya "Titik berat".
  final String label;

  /// Semua nilai yang mungkin, sejajar, dan nomor yang dimiliki produknya.
  /// Kosong kalau kriterianya tidak berupa pilihan.
  final List<String> options;
  final int? chosen;
}

class Suggestion {
  const Suggestion({
    required this.product,
    required this.reasons,
    this.stringTip,
  });

  final Product product;
  final List<Reason> reasons;

  /// Saran senar dan tarikan, hanya untuk raket.
  final StringTip? stringTip;

  int get matched => reasons.where((r) => r.matched).length;
  int get total => reasons.length;
}

class StringTip {
  const StringTip({
    required this.type,
    required this.tension,
    required this.why,
    this.product,
  });

  final StringType type;

  /// Rentang tarikan, misalnya "20–22 lbs".
  final String tension;
  final String why;

  /// Senar yang ada stoknya di toko partner, kalau ada.
  final Product? product;
}

/// Cara saran dibuat, ditampilkan ke pemain. Hasil UAT: pemain baru percaya
/// saran kalau alasannya jelas.
const racketMethod = <({String title, String body})>[
  (
    title: 'Berat',
    body: 'Ikut level. Makin baru mulai, makin ringan (5U) supaya mudah dikontrol.',
  ),
  (
    title: 'Titik berat',
    body: 'Ikut gaya main. Berat di kepala untuk smash, ringan untuk reaksi cepat.',
  ),
  (
    title: 'Kelenturan',
    body: 'Ikut level. Batang lentur membantu pukulan jauh tanpa tenaga besar.',
  ),
  (title: 'Posisi main', body: 'Ikut dihitung kalau kamu memilihnya.'),
];

const shoeMethod = <({String title, String body})>[
  (title: 'Ukuran', body: 'Hanya sepatu yang punya ukuranmu yang ditampilkan.'),
  (title: 'Stok', body: 'Sepatu yang stoknya ada diutamakan.'),
  (
    title: 'Coba dulu',
    body: 'Ukuran tiap merek bisa sedikit beda, jadi coba di toko sebelum membeli.',
  ),
];

/// Penasihat perlengkapan berbasis aturan. Tidak memakai AI: setiap saran
/// bisa ditelusuri ke aturan di [racketMethod] dan [shoeMethod].
class GearAdvisor {
  const GearAdvisor();

  List<Suggestion> rackets(
    List<Product> products, {
    required SkillGroup skill,
    required PlayStyle style,
    required CourtPosition position,
  }) {
    final strings = products.where(
      (p) => p.category == GearCategory.senar && p.stringType != null,
    );
    final tip = _stringTip(skill, style, strings);

    final result = <Suggestion>[];
    for (final p in products) {
      final spec = p.racket;
      if (p.category != GearCategory.raket || spec == null) continue;
      result.add(
        Suggestion(
          product: p,
          reasons: [
            _weightReason(spec.weight, skill),
            _balanceReason(spec.balance, style),
            _flexReason(spec.flex, skill),
            if (position != CourtPosition.belumTahu)
              _positionReason(spec.balance, position),
          ],
          stringTip: tip,
        ),
      );
    }
    return _rank(result);
  }

  List<Suggestion> shoes(List<Product> products, {required int size}) {
    final result = <Suggestion>[];
    for (final p in products) {
      if (p.category != GearCategory.sepatu) continue;
      if (!p.shoeSizes.contains(size)) continue;
      result.add(
        Suggestion(
          product: p,
          reasons: [
            Reason(
              true,
              'Tersedia di toko ini.',
              label: 'Ukuran (EU)',
              options: [for (final s in p.shoeSizes) '$s'],
              chosen: p.shoeSizes.indexOf(size),
            ),
            Reason(
              p.inStock,
              p.inStock
                  ? 'Stoknya ada di toko.'
                  : 'Sedang habis. Tanya toko kapan datang lagi.',
              label: 'Stok',
            ),
          ],
        ),
      );
    }
    return _rank(result);
  }

  /// Urut dari kriteria paling cocok, lalu yang stoknya ada, lalu termurah.
  static List<Suggestion> _rank(List<Suggestion> list) => list
    ..sort((a, b) {
      final byScore = (b.matched / b.total).compareTo(a.matched / a.total);
      if (byScore != 0) return byScore;
      if (a.product.inStock != b.product.inStock) {
        return a.product.inStock ? -1 : 1;
      }
      return a.product.price.compareTo(b.product.price);
    });

  static Reason _weightReason(RacketWeight w, SkillGroup skill) {
    final (ok, text) = switch ((skill, w)) {
      (SkillGroup.pemula, RacketWeight.u5) => (
        true,
        'Ringan, enak untuk yang baru mulai.',
      ),
      (SkillGroup.pemula, RacketWeight.u4) => (
        false,
        'Sedikit lebih berat dari yang enak untuk pemula.',
      ),
      (SkillGroup.pemula, RacketWeight.u3) => (
        false,
        'Terasa berat, tangan cepat capek.',
      ),
      (SkillGroup.menengah, RacketWeight.u5) => (
        true,
        'Ringan dan mudah diayun.',
      ),
      (SkillGroup.menengah, RacketWeight.u4) => (
        true,
        'Pas antara ringan dan bertenaga.',
      ),
      (SkillGroup.menengah, RacketWeight.u3) => (
        false,
        'Terasa berat, tangan cepat capek.',
      ),
      (SkillGroup.mahir, RacketWeight.u5) => (
        false,
        'Lebih ringan dari yang biasa dipakai pemain mahir.',
      ),
      (SkillGroup.mahir, RacketWeight.u4) => (
        true,
        'Pas antara cepat dan bertenaga.',
      ),
      (SkillGroup.mahir, RacketWeight.u3) => (
        true,
        'Bobotnya menambah tenaga pukulan.',
      ),
    };
    return Reason(
      ok,
      text,
      label: 'Berat',
      options: RacketWeight.scale,
      chosen: w.index,
    );
  }

  static Reason _balanceReason(RacketBalance b, PlayStyle style) {
    final ideal = switch (style) {
      PlayStyle.menyerang => RacketBalance.headHeavy,
      PlayStyle.bertahan => RacketBalance.headLight,
      PlayStyle.seimbang || PlayStyle.belumTahu => RacketBalance.even,
    };
    final ok = b == ideal;
    return Reason(
      ok,
      switch (b) {
        RacketBalance.headHeavy when ok => 'Membantu smash lebih bertenaga.',
        RacketBalance.headHeavy => 'Lebih pas untuk yang suka smash.',
        RacketBalance.headLight when ok => 'Cepat diayun saat bertahan.',
        RacketBalance.headLight => 'Lebih pas untuk yang sering bertahan.',
        RacketBalance.even when style == PlayStyle.belumTahu =>
          'Aman kalau belum tahu gaya mainmu.',
        RacketBalance.even when ok => 'Pas untuk menyerang dan bertahan.',
        RacketBalance.even when style == PlayStyle.menyerang =>
          'Tenaga smash-nya tidak sekuat yang berat di kepala.',
        RacketBalance.even => 'Ayunannya tidak secepat yang ringan di kepala.',
      },
      label: 'Titik berat',
      options: RacketBalance.scale,
      chosen: b.index,
    );
  }

  static Reason _flexReason(RacketFlex f, SkillGroup skill) {
    final (ok, text) = switch ((skill, f)) {
      (SkillGroup.mahir, RacketFlex.flexible) => (
        false,
        'Kurang cepat merespons untuk pemain mahir.',
      ),
      (_, RacketFlex.flexible) => (true, 'Membantu pukulan jauh.'),
      (SkillGroup.pemula, RacketFlex.medium) => (
        true,
        'Masih mudah dipakai pemula.',
      ),
      (_, RacketFlex.medium) => (true, 'Pas antara tenaga dan arah pukulan.'),
      (SkillGroup.pemula, RacketFlex.stiff) => (
        false,
        'Butuh teknik dan tenaga lebih.',
      ),
      (_, RacketFlex.stiff) => (true, 'Arah pukulan lebih terjaga.'),
    };
    return Reason(
      ok,
      text,
      label: 'Batang',
      options: RacketFlex.scale,
      chosen: f.index,
    );
  }

  static Reason _positionReason(RacketBalance b, CourtPosition pos) {
    final ideal = switch (pos) {
      CourtPosition.depan => RacketBalance.headLight,
      CourtPosition.belakang => RacketBalance.headHeavy,
      _ => RacketBalance.even,
    };
    return Reason(b == ideal, switch (pos) {
      CourtPosition.depan => 'Di depan net butuh raket yang cepat diayun.',
      CourtPosition.belakang =>
        'Di belakang banyak smash dan lob, butuh raket berat di kepala.',
      _ => 'Main tunggal butuh raket yang seimbang.',
    }, label: 'Posisi');
  }

  static StringTip _stringTip(
    SkillGroup skill,
    PlayStyle style,
    Iterable<Product> strings,
  ) {
    final type = style == PlayStyle.menyerang && skill != SkillGroup.pemula
        ? StringType.tipis
        : StringType.tebal;
    final tension = switch (skill) {
      SkillGroup.pemula => '20–22 lbs',
      SkillGroup.menengah => '22–25 lbs',
      SkillGroup.mahir => '25–28 lbs',
    };
    final why = skill == SkillGroup.pemula
        ? 'Tarikan rendah membuat bola lebih mudah melambung jauh, dan senar tebal tidak cepat putus.'
        : type == StringType.tipis
        ? 'Senar tipis memberi pantulan dan rasa pukulan yang tajam untuk menyerang.'
        : 'Senar tebal lebih awet untuk yang sering main.';
    final candidates = strings.where((s) => s.stringType == type).toList()
      ..sort((a, b) {
        if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
        return a.price.compareTo(b.price);
      });
    return StringTip(
      type: type,
      tension: tension,
      why: why,
      product: candidates.firstOrNull,
    );
  }
}
