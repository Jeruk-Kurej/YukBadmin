import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/platform.dart' show ybOverlay;
import '../../app/theme.dart';
import '../../core/widgets/batch_paint.dart' show dashedPath;
import '../../core/widgets/yb_brand.dart' show YbArcHero, paintShuttle;
import '../club/data/club_models.dart' show Membership;
import '../club/pages/session_ticket.dart' show SessionTicket, TicketEntry;
import '../manage/data/manage_models.dart' show Rsvp, SessionEvent;
import '../manage/pages/manage_widgets.dart' show PbNumbers;
import '../pb/data/pb_models.dart';
import '../pb/pages/pb_card.dart' show PbListCard;

/// Tiga kata pengenalan. Titik huruf "i"-nya adalah kok, yang meloncat ke kata
/// berikutnya saat halaman digeser.
enum IntroWord {
  cari('Carı', dot: 3, lean: -100, onLight: true, sampleHeight: 88),
  main('Maın', dot: 2, lean: -114, onLight: false, sampleHeight: 187),
  rapi('Rapı', dot: 3, lean: -98, onLight: true, sampleHeight: 88);

  const IntroWord(
    this.text, {
    required this.dot,
    required this.lean,
    required this.onLight,
    required this.sampleHeight,
  });

  /// Memakai "ı" tanpa titik, karena titiknya digambar sebagai kok.
  final String text;

  /// Letak huruf "i" di dalam [text].
  final int dot;

  /// Arah bulu kok saat hinggap, dalam derajat (-90 tegak lurus ke atas).
  final double lean;

  /// Latarnya terang, jadi tulisan di atasnya gelap.
  final bool onLight;

  /// Ruang ke bawah untuk contoh isi app, di HP selebar 360. Kalau contohnya
  /// ternyata lebih tinggi, ia mengecil sendiri.
  final double sampleHeight;

  /// Warna "Lewati" di atas poster ini.
  Color get ink => onLight ? YbPalette.light.night : Colors.white;

  /// Warna penanda langkah di atas poster ini.
  Color get mark => onLight ? YbPalette.light.night : YbPalette.light.accent;
}

/// Poster satu halaman pengenalan: satu kata besar di tempatnya masing-masing,
/// dan di depannya contoh isi app. "Cari" berdiri di peta dengan kartu PB,
/// "Main" di balik net dengan tiket sesi, dan "Rapi" di papan skor dengan
/// angka ringkas PB. Setelah kok mendarat semuanya diam, supaya HP lama tidak
/// terus menggambar ulang.
class IntroPoster extends StatefulWidget {
  const IntroPoster({
    super.key,
    required this.word,
    required this.page,
    required this.landing,
    required this.topInset,
  });

  final IntroWord word;

  /// Posisi geser pengenalan: 0 di kata pertama, 1 di kata kedua, dan
  /// pecahannya selama digeser.
  final ValueListenable<double> page;

  /// Kok jatuh ke kata pertama saat app baru dibuka (0–1).
  final Animation<double> landing;

  /// Tinggi yang ditempati status bar, penanda langkah, dan "Lewati".
  final double topInset;

  /// Tinggi terkecil: katanya masih besar, dan keterangan di bawahnya tetap
  /// terlihat utuh di layar pendek dengan huruf besar.
  static double minHeight(double topInset) => topInset + 188;

  @override
  State<IntroPoster> createState() => _IntroPosterState();
}

class _IntroPosterState extends State<IntroPoster> {
  late _Stage _stage = _Stage(widget.topInset);

  @override
  void didUpdateWidget(IntroPoster old) {
    super.didUpdateWidget(old);
    if (old.topInset != widget.topInset) _stage = _Stage(widget.topInset);
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.word;
    // Dengan "kurangi gerakan", kok diam di katanya dan kartu sudah rapi.
    final moves = !MediaQuery.disableAnimationsOf(context);
    final page = moves
        ? widget.page
        : AlwaysStoppedAnimation(word.index.toDouble());
    return YbArcHero.art(
      depth: _Layout.arc,
      child: AnnotatedRegion(
        value: ybOverlay(lightStatus: !word.onLight, lightNav: YbColors.isDark),
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  painter: switch (word) {
                    IntroWord.cari => _MapPainter(_stage),
                    IntroWord.main => _MainPainter(_stage),
                    IntroWord.rapi => _RapiPainter(_stage, page),
                  },
                ),
              ),
              if (word == IntroWord.cari)
                CustomPaint(painter: _CariPainter(_stage, widget.landing)),
              CustomSingleChildLayout(
                delegate: _SampleSpot(_stage, word),
                child: _Sample(word: word, page: page, landing: widget.landing),
              ),
              CustomPaint(
                painter: _ShuttlePainter(
                  _stage,
                  word,
                  page: page,
                  landing: widget.landing,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Menghitung [_Layout] tiap kata sekali untuk tiap ukuran poster.
class _Stage {
  _Stage(this.top);

  final double top;
  final _made = <IntroWord, _Layout>{};

  _Layout at(IntroWord word, Size size) {
    final last = _made[word];
    if (last != null && last.size == size) return last;
    return _made[word] = _Layout(word, size, top);
  }
}

abstract class _PosterPainter extends CustomPainter {
  _PosterPainter(this.stage, this.word, {super.repaint});

  final _Stage stage;
  final IntroWord word;

  void draw(Canvas canvas, _Layout on);

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.isEmpty) draw(canvas, stage.at(word, size));
  }

  @override
  bool shouldRepaint(covariant _PosterPainter old) => old.stage != stage;
}

/// Ukuran dan letak isi poster [word]. Ketiga poster berukuran sama, jadi
/// masing-masing bisa menghitung di mana kok hinggap di poster sebelahnya.
class _Layout {
  _Layout(this.word, this.size, double top)
    : unit = math.max(
        0.1,
        math.min(
          size.width / 390,
          (size.height - top - arc) / (_headroom + _footroom(word)),
        ),
      ) {
    final used = (_headroom + _footroom(word)) * unit;
    final spare = size.height - top - arc - used;
    feet = top + _headroom * unit + spare * 0.45;
    final gap = _gap * unit + math.min(20 * unit, spare * 0.2);
    sample =
        Offset(middle - _sampleWidth / 2 * unit, feet + gap) &
        Size(_sampleWidth, _sampleHeight(word)) * unit;
  }

  /// Bagian bawah poster yang terpotong busur.
  static const arc = 30.0;

  /// Ruang di atas garis kaki huruf, dalam satuan gambar.
  static const _headroom = 232.0;

  /// Jarak contoh isi app dari garis kaki huruf, lebarnya, dan tingginya.
  static const _gap = 18.0;
  static const _sampleWidth = 312.0;
  static double _sampleHeight(IntroWord word) =>
      word.sampleHeight * _sampleWidth / _Sample.width;

  static double _footroom(IntroWord word) => _gap + _sampleHeight(word) + 4;

  final IntroWord word;
  final Size size;

  /// Satu satuan gambar; 1 di layar selebar 390.
  final double unit;

  /// Garis kaki huruf.
  late final double feet;

  /// Letak contoh isi app, di depan katanya.
  late final Rect sample;

  double get middle => size.width / 2;

  /// Setengah lebar layar di garis kaki huruf, dalam satuan [_Ground].
  double get halfSpan => size.width / 60 / unit;

  late final ground = _Ground(this);
  late final letters = _Word.fit(
    word,
    (word == IntroWord.main ? 326 : 312) * unit,
  );

  /// Papan skor: empat kartu, satu huruf tiap kartu.
  late final card = Size(76 * unit, 142 * unit);
  late final cardLetters = [
    for (final letter in IntroWord.rapi.text.split(''))
      _letter(letter, _cardLetter * unit, YbPalette.light.night),
  ];
  late final cardLabels = [
    for (final label in const ['MEMBER', 'JADWAL', 'HADIR', 'IURAN'])
      TextPainter(
        text: TextSpan(
          text: label,
          style: YbText.score(size: 17 * unit, color: YbPalette.light.night),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  static const _cardLetter = 108.0;

  /// Garis kaki huruf di dalam kartu, dari tepi atasnya.
  static const cardBase = 89.0;

  Rect cardAt(int i) {
    final step = card.width + 7 * unit;
    return Offset(
          middle - (4 * step - 7 * unit) / 2 + i * step,
          feet - 174 * unit,
        ) &
        card;
  }

  /// Ujung gabus kok saat hinggap di huruf "i".
  late final perch = word == IntroWord.rapi
      ? Offset(
          cardAt(word.dot).center.dx,
          cardAt(word.dot).top + (cardBase - _cardLetter * _xHeight - 8) * unit,
        )
      : Offset(
          middle - letters.width / 2 + letters.centerOf(word.dot),
          feet - letters.size * _xHeight - 8 * unit,
        );

  late final shuttleWidth = (word == IntroWord.rapi ? 112 : 132) * unit;
}

/// Tinggi huruf kecil Bricolage Grotesque, bagian dari ukuran hurufnya.
const _xHeight = 0.528;

TextPainter _letter(String text, double size, Color color) => TextPainter(
  text: TextSpan(
    text: text,
    style: YbText.hero(
      size: size,
      color: color,
    ).copyWith(height: 1, letterSpacing: 0),
  ),
  textDirection: TextDirection.ltr,
)..layout();

/// Menggambar [letter] berdiri di [feet], ujung kiri garis kakinya.
void _stand(Canvas canvas, TextPainter letter, Offset feet) => letter.paint(
  canvas,
  feet.translate(
    0,
    -letter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
  ),
);

/// Kata yang hurufnya dijajarkan satu per satu: huruf lain rapat, tetapi "ı"
/// diberi jarak supaya tidak menyatu dengan tetangganya.
class _Word {
  _Word(this.word, this.size) {
    var x = 0.0;
    for (var i = 0; i < word.text.length; i++) {
      if (i > 0) {
        x += size * (i == word.dot || i == word.dot + 1 ? 0.035 : -0.03);
      }
      final letter = _letter(
        word.text[i],
        size,
        word.onLight ? YbPalette.light.night : YbPalette.light.accent,
      );
      _letters.add((letter, x));
      x += letter.width;
    }
    width = x;
  }

  factory _Word.fit(IntroWord word, double width) =>
      _Word(word, 100 * width / _Word(word, 100).width);

  final IntroWord word;
  final double size;
  final _letters = <(TextPainter, double)>[];
  late final double width;

  double centerOf(int i) => _letters[i].$2 + _letters[i].$1.width / 2;

  void paint(Canvas canvas, Offset feet) {
    for (final (letter, x) in _letters) {
      _stand(canvas, letter, feet.translate(x, 0));
    }
  }
}

/// Bidang tanah dalam perspektif. Titik (0, 0) ada di tengah garis kaki huruf;
/// z ke arah cakrawala, z negatif ke arah pembaca.
class _Ground {
  const _Ground(this.on);

  final _Layout on;

  Offset at(double x, double z) {
    final near = 10 / (z + 10);
    final depth = 170 * on.unit;
    return Offset(
      on.middle + x * 30 * on.unit * near,
      on.feet - depth + depth * near,
    );
  }

  Path block(double x1, double z1, double x2, double z2) =>
      Path()
        ..addPolygon([at(x1, z1), at(x2, z1), at(x2, z2), at(x1, z2)], true);

  /// Garis selebar [width] dari (x1, z1) ke (x2, z2).
  Path line(double x1, double z1, double x2, double z2, double width) {
    final along = Offset(x2 - x1, z2 - z1);
    final side = Offset(-along.dy, along.dx) / along.distance * width / 2;
    return Path()..addPolygon([
      at(x1 + side.dx, z1 + side.dy),
      at(x2 + side.dx, z2 + side.dy),
      at(x2 - side.dx, z2 - side.dy),
      at(x1 - side.dx, z1 - side.dy),
    ], true);
  }

  /// Garis melintang di [z] yang sampai ke kedua tepi layar.
  Path across(double z, double width) {
    final half = on.halfSpan * (z + 10) / 10 + 1;
    return line(-half, z, half, z, width);
  }
}

Paint _pen(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width;

/// Peta kota di bawah kata "Cari". Terpisah dari [_CariPainter] supaya tidak
/// digambar ulang selagi kok jatuh.
class _MapPainter extends _PosterPainter {
  _MapPainter(_Stage stage) : super(stage, IntroWord.cari);

  static const _parks = [
    (-6.0, -3.4, -1.6, -1.3),
    (-12.0, 6.0, -6.5, 14.0),
    (-1.0, -6.0, 2.5, -4.0),
    (2.9, 2.2, 6.2, 7.0),
  ];

  /// Jalan melintang (letak z, lebar), lalu jalan ke arah cakrawala (x, lebar).
  static const _across = [
    (-3.8, 0.34),
    (-1.0, 0.48),
    (1.9, 0.34),
    (7.4, 0.6),
    (15.0, 0.6),
  ];
  static const _away = [
    (-21.0, 0.4),
    (-14.0, 0.4),
    (-9.6, 0.4),
    (-1.3, 0.48),
    (2.7, 0.3),
    (6.5, 0.48),
    (11.0, 0.34),
    (18.0, 0.4),
  ];

  static Path _river(_Ground ground) {
    final left = <Offset>[];
    final right = <Offset>[];
    for (var z = -5.8; z < 60; z += z < 6 ? 0.3 : 1.5) {
      final x = -6.6 + 2.1 * math.sin(z * 0.42 + 0.4) + z * 0.12;
      left.add(ground.at(x - 0.8, z));
      right.add(ground.at(x + 0.8, z));
    }
    return Path()..addPolygon([...left, ...right.reversed], true);
  }

  @override
  void draw(Canvas canvas, _Layout on) {
    final u = on.unit;
    final ground = on.ground;
    final field = YbPalette.light.accent;
    canvas.drawRect(Offset.zero & on.size, Paint()..color = field);

    final park = Paint()..color = YbBrand.limeDot.withValues(alpha: 0.7);
    for (final (x1, z1, x2, z2) in _parks) {
      canvas.drawPath(ground.block(x1, z1, x2, z2), park);
    }
    canvas.drawPath(
      _river(ground),
      Paint()..color = YbBrand.featherBlueLightOnDark,
    );
    final road = Paint()..color = Colors.white;
    for (final (z, width) in _across) {
      canvas.drawPath(ground.across(z, width), road);
    }
    for (final (x, width) in _away) {
      canvas.drawPath(ground.line(x, -6, x, 60, width), road);
    }
    // Peta memudar ke cakrawala.
    final far = Rect.fromLTRB(0, 0, on.size.width, on.feet);
    canvas.drawRect(
      far,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(0, 1 - 340 * u / on.feet),
          end: Alignment.bottomCenter,
          colors: [field, field.withValues(alpha: 0)],
        ).createShader(far),
    );
  }
}

/// "Cari" dengan cincin di tempat kok jatuh. Cincinnya melebar satu per satu
/// begitu kok mendarat.
class _CariPainter extends _PosterPainter {
  _CariPainter(_Stage stage, this.landing)
    : super(stage, IntroWord.cari, repaint: landing);

  final Animation<double> landing;

  @override
  void draw(Canvas canvas, _Layout on) {
    final u = on.unit;
    final night = YbPalette.light.night;
    final spot = Offset(on.perch.dx, on.feet - 2 * u);
    Rect ring(double radius) => Rect.fromCenter(
      center: spot,
      width: 2 * radius * u,
      height: 0.84 * radius * u,
    );
    double grown(int i) => Curves.easeOutCubic.transform(
      ((landing.value - _Fall.end - i * 0.08) / 0.36).clamp(0.0, 1.0),
    );
    canvas.drawOval(ring(38 * grown(0)), Paint()..color = Colors.white);
    for (final (i, (radius, alpha)) in const [
      (38.0, 1.0),
      (84.0, 0.7),
      (140.0, 0.4),
    ].indexed) {
      if (grown(i) == 0) continue;
      canvas.drawOval(
        ring(radius * grown(i)),
        _pen(night.withValues(alpha: alpha), 3 * u),
      );
    }

    on.letters.paint(canvas, Offset(on.middle - on.letters.width / 2, on.feet));
  }
}

/// "Main" di lapangan, di balik net. Lintasan kok memantul dari huruf ke huruf.
class _MainPainter extends _PosterPainter {
  _MainPainter(_Stage stage) : super(stage, IntroWord.main);

  @override
  void draw(Canvas canvas, _Layout on) {
    final u = on.unit;
    final ground = on.ground;
    canvas.drawRect(
      Offset.zero & on.size,
      Paint()..color = YbPalette.light.night,
    );
    final half = on.halfSpan * 1.4 + 1;
    canvas.drawPath(
      ground.block(-half, -7, half, 3.4),
      Paint()..color = YbPalette.light.primary,
    );
    final line = Paint()..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawPath(ground.across(3.4, 0.14), line);
    canvas.drawPath(ground.across(-3.4, 0.14), line);
    canvas.drawPath(ground.line(0, -7, 0, -3.4, 0.14), line);

    final letters = on.letters;
    final left = on.middle - letters.width / 2;
    letters.paint(canvas, Offset(left, on.feet));
    _drawNet(canvas, on);

    // Memantul dari huruf M, lalu turun ke arah bulu kok.
    final bounce = Offset(
      left + letters.centerOf(0),
      on.feet - letters.size * 0.66 - 10 * u,
    );
    final lean = Offset.fromDirection(word.lean * math.pi / 180);
    final tail = on.perch + lean * 132 * u;
    final into = tail + lean * 52 * u;
    final path = Path()
      ..moveTo(-10, bounce.dy - 46 * u)
      ..quadraticBezierTo(
        bounce.dx - 24 * u,
        bounce.dy - 62 * u,
        bounce.dx,
        bounce.dy,
      )
      ..cubicTo(
        bounce.dx + 12 * u,
        bounce.dy - 84 * u,
        into.dx,
        into.dy,
        tail.dx,
        tail.dy,
      );
    final dash = _pen(Colors.white, 4 * u);
    canvas.drawPath(dashedPath(path, dash: 9 * u, step: 18 * u), dash);
  }

  void _drawNet(Canvas canvas, _Layout on) {
    final u = on.unit;
    final width = on.size.width;
    final top = on.feet - 34 * u;
    final bottom = on.feet + 32 * u;
    // Net sedikit melendut di tengah.
    double sag(double x) =>
        8 * u * (1 - math.pow(2 * x / width - 1, 2).toDouble());
    Path across(double y) {
      final path = Path()..moveTo(-4, y + sag(0));
      for (var x = 0.0; x <= width + 10; x += 10) {
        path.lineTo(x, y + sag(x));
      }
      return path;
    }

    final mesh = _pen(Colors.white.withValues(alpha: 0.62), 1.2 * u);
    for (var x = 5 * u; x < width; x += 11 * u) {
      canvas.drawLine(
        Offset(x, top + sag(x)),
        Offset(x, bottom + sag(x)),
        mesh,
      );
    }
    for (var y = top + 11 * u; y <= bottom + 1; y += 11 * u) {
      canvas.drawPath(across(y), mesh);
    }
    canvas.drawPath(across(top), _pen(YbPalette.light.night, 17 * u));
    canvas.drawPath(across(top), _pen(Colors.white, 12 * u));
  }
}

/// "Rapi" di papan skor. Kartunya masih miring saat halaman mulai digeser ke
/// sini, lalu lurus satu per satu.
class _RapiPainter extends _PosterPainter {
  _RapiPainter(_Stage stage, this.page)
    : super(stage, IntroWord.rapi, repaint: page);

  final ValueListenable<double> page;

  /// Kemiringan tiap kartu sebelum dirapikan, dalam derajat.
  static const _messy = [-13.0, 9.0, -7.0, 15.0];

  @override
  void draw(Canvas canvas, _Layout on) {
    final u = on.unit;
    final ground = on.ground;
    final night = YbPalette.light.night;
    canvas.drawRect(
      Offset.zero & on.size,
      Paint()..color = YbBrand.featherBlueLightOnDark,
    );
    final half = on.halfSpan * 1.1 + 1;
    canvas.drawPath(
      ground.block(-half, -7, half, 0.6),
      Paint()..color = YbBrand.featherBlueOnDark,
    );
    final line = Paint()..color = Colors.white;
    canvas.drawPath(ground.across(-4, 0.18), line);
    canvas.drawPath(ground.line(-2.4, -4, -3.4, -7, 0.18), line);

    final first = on.cardAt(0);
    final board = Rect.fromLTRB(
      first.left - 11 * u,
      first.top - 18 * u,
      on.cardAt(3).right + 11 * u,
      first.bottom + 11 * u,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(on.middle, on.feet + 9 * u),
        width: board.width,
        height: 24 * u,
      ),
      Paint()..color = night.withValues(alpha: 0.18),
    );
    final leg = _pen(night, 9 * u);
    for (final x in [board.left + 44 * u, board.right - 44 * u]) {
      final foot = Offset(x, on.feet + 8 * u);
      canvas.drawLine(Offset(x, board.bottom - 4 * u), foot, leg);
      canvas.drawLine(
        foot.translate(-18 * u, 0),
        foot.translate(18 * u, 0),
        leg,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(board, Radius.circular(20 * u)),
      Paint()..color = night,
    );
    for (var i = 0; i < _messy.length; i++) {
      _drawCard(canvas, on, i, hook: board.top - 7 * u);
    }
  }

  void _drawCard(Canvas canvas, _Layout on, int i, {required double hook}) {
    final u = on.unit;
    final card = on.cardAt(i);
    final arrived = ((page.value - 1 - i * 0.09) / 0.7).clamp(0.0, 1.0);
    final tilt = _messy[i] * (1 - Curves.easeOutCubic.transform(arrived));
    canvas.save();
    // Kartu berayun di gantungannya.
    canvas.translate(card.center.dx, card.top);
    canvas.rotate(tilt * math.pi / 180);
    canvas.translate(-card.center.dx, -card.top);

    final shape = RRect.fromRectAndRadius(card, Radius.circular(12 * u));
    canvas.drawRRect(shape, Paint()..color = Colors.white);
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      Rect.fromLTRB(card.left, card.bottom - 30 * u, card.right, card.bottom),
      Paint()..color = YbPalette.light.accent,
    );
    canvas.restore();
    final letter = on.cardLetters[i];
    _stand(
      canvas,
      letter,
      Offset(
        card.center.dx - letter.width / 2,
        card.top + _Layout.cardBase * u,
      ),
    );
    final label = on.cardLabels[i];
    label.paint(
      canvas,
      Offset(
        card.center.dx - label.width / 2,
        card.bottom - 15 * u - label.height / 2,
      ),
    );
    for (final x in [card.left + 20 * u, card.right - 20 * u]) {
      final from = Offset(x, hook);
      final to = Offset(x, card.top + 8 * u);
      canvas.drawLine(from, to, _pen(YbPalette.light.night, 10 * u));
      canvas.drawLine(from, to, _pen(Colors.white, 5 * u));
    }
    canvas.restore();
  }
}

/// Bagian-bagian jatuhnya kok ke kata pertama.
abstract final class _Fall {
  /// Kok menyentuh huruf.
  static const end = 0.38;

  /// Pantulan kecil sesudahnya selesai.
  static const settled = 0.62;
}

/// Kok yang menjadi titik huruf "i". Saat halaman digeser, posisinya di layar
/// dihitung sama di kedua poster yang terlihat, jadi masing-masing menggambar
/// potongannya sendiri dan kok tampak meloncat melewati batas halaman.
class _ShuttlePainter extends _PosterPainter {
  _ShuttlePainter(
    super.stage,
    super.word, {
    required this.page,
    required this.landing,
  }) : super(repaint: Listenable.merge([page, landing]));

  final ValueListenable<double> page;
  final Animation<double> landing;

  @override
  void draw(Canvas canvas, _Layout on) {
    final at = page.value.clamp(0.0, IntroWord.values.length - 1.0);
    final from = IntroWord.values[at.floor()];
    final to = IntroWord.values[at.ceil()];
    if (from == to) {
      if (from != word) return;
      final u = on.unit;
      var tip = on.perch;
      var lean = word.lean;
      if (word == IntroWord.cari && landing.value < _Fall.settled) {
        final t = landing.value / _Fall.end;
        if (t < 1) {
          tip = tip.translate(
            -90 * u * (1 - t),
            -(tip.dy + 40 * u) * (1 - t * t),
          );
          lean -= 26 * (1 - t);
        } else {
          final s = (landing.value - _Fall.end) / (_Fall.settled - _Fall.end);
          tip = tip.translate(0, -16 * u * 4 * s * (1 - s));
        }
      }
      _shuttle(
        canvas,
        tip,
        lean,
        on.shuttleWidth,
        rim: word.onLight ? 1 : 0,
        flutter: landing.value,
      );
      return;
    }

    final t = at - at.floor();
    final a = stage.at(from, on.size);
    final b = stage.at(to, on.size);
    canvas.save();
    canvas.translate((at - word.index) * on.size.width, 0);
    _shuttle(
      canvas,
      Offset(
        lerpDouble(a.perch.dx, b.perch.dx, t)!,
        lerpDouble(a.perch.dy, b.perch.dy, t)! - 4 * t * (1 - t) * 120 * a.unit,
      ),
      // Berputar sekali ke arah loncatannya.
      lerpDouble(from.lean, to.lean, t)! +
          (b.perch.dx < a.perch.dx ? -360 : 360) *
              Curves.easeInOut.transform(t),
      lerpDouble(a.shuttleWidth, b.shuttleWidth, t)!,
      rim: lerpDouble(from.onLight ? 1 : 0, to.onLight ? 1 : 0, t)!,
      flutter: t,
    );
    canvas.restore();
  }

  /// Kok dengan ujung gabus di [tip] dan bulu ke arah [lean]. [rim] adalah
  /// kejelasan tepi gelapnya, yang hanya perlu di latar terang.
  void _shuttle(
    Canvas canvas,
    Offset tip,
    double lean,
    double width, {
    required double rim,
    required double flutter,
  }) {
    final scale = width / 200;
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    // Di gambar aslinya bulu kok mengarah ke -32 derajat, dengan ujung gabus di
    // (34, 143) dari kotak 200 × 170.
    canvas.rotate((lean + 32) * math.pi / 180);
    canvas.translate(-34 * scale, -143 * scale);
    paintShuttle(
      canvas,
      width,
      flutter: flutter,
      outline: YbPalette.light.night.withValues(alpha: rim),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShuttlePainter old) =>
      super.shouldRepaint(old) || old.page != page;
}

/// Menaruh contoh isi app di [_Layout.sample].
class _SampleSpot extends SingleChildLayoutDelegate {
  const _SampleSpot(this.stage, this.word);

  final _Stage stage;
  final IntroWord word;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) =>
      BoxConstraints.tight(stage.at(word, box.biggest).sample.size);

  @override
  Offset getPositionForChild(Size size, Size child) =>
      stage.at(word, size).sample.topLeft;

  @override
  bool shouldRelayout(_SampleSpot old) => old.stage != stage;
}

/// Contoh isi app di depan tiap kata. Yang tampil adalah kartu yang sama dengan
/// di halaman aslinya, hanya datanya contoh, jadi tampilannya selalu ikut kalau
/// halaman aslinya diubah.
///
/// Muncul setelah kok mendarat, dan saat digeser bergerak sedikit lebih cepat
/// dari latarnya supaya terasa lebih dekat.
class _Sample extends StatelessWidget {
  const _Sample({
    required this.word,
    required this.page,
    required this.landing,
  });

  /// Kartu disusun seperti di HP selebar 360, lalu membesar atau mengecil
  /// bersama posternya.
  static const _phone = Size(360, 800);
  static final width = _phone.width - 32;

  final IntroWord word;
  final ValueListenable<double> page;
  final Animation<double> landing;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([page, landing]),
    builder: (_, child) => FractionalTranslation(
      translation: Offset((word.index - page.value) * 0.3, 0),
      child: Transform.scale(
        // Membesar dari titik jatuhnya kok, di atas kanan kartu.
        alignment: const Alignment(0.86, -1.3),
        scale: Curves.easeOutBack.transform(
          ((landing.value - _Fall.end) / 0.32).clamp(0.0, 1.0),
        ),
        child: child,
      ),
    ),
    // Hanya gambar: tidak bisa ditekan atau dipilih.
    child: ExcludeFocus(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: FittedBox(
            alignment: Alignment.topCenter,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(size: _phone, textScaler: TextScaler.noScaling),
              child: SizedBox(
                width: width,
                child: switch (word) {
                  IntroWord.cari => const PbListCard(pb: _pb),
                  IntroWord.main => SessionTicket(entry: _ticket, large: true),
                  IntroWord.rapi => const PbNumbers([
                    ('24', 'Member'),
                    ('18', 'Hadir Rabu'),
                    ('75%', 'Iuran lunas'),
                  ]),
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Data contoh, bukan PB sungguhan.
const _pb = Pb(
  id: 'contoh',
  name: 'PB Garuda Muda',
  venue: 'GOR Sukolilo',
  district: 'Sukolilo',
  area: 'Surabaya Timur',
  memberCount: 24,
  quota: 30,
  minLevel: Level.f,
  maxLevel: Level.d,
  memberTypes: {MemberType.tetap},
  feePerSession: 35000,
  sessions: [
    PbSession(
      weekday: DateTime.wednesday,
      startHour: 19,
      startMinute: 0,
      endHour: 21,
      endMinute: 0,
      venue: 'GOR Sukolilo',
    ),
  ],
  about: '',
  rules: [],
  manager: PbManager(name: '', whatsapp: ''),
  openForNewMembers: true,
  artSeed: 2,
);

final TicketEntry _ticket = (
  membership: const Membership(
    pbId: 'contoh',
    memberId: '0',
    type: MemberType.tetap,
  ),
  pb: _pb,
  event: SessionEvent(
    id: 'contoh',
    title: 'Latihan rutin',
    start: DateTime(2026, 7, 15, 19),
    durationMinutes: 120,
    venue: _pb.venue,
    rsvps: {for (var i = 0; i < 12; i++) '$i': Rsvp.ikut},
  ),
);
