import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Skala huruf app. Isi mengikuti ukuran huruf HP sepenuhnya, sedangkan judul
/// hanya bertambah sebanyak isinya: kalau isi 17 menjadi 34, judul 32 menjadi
/// 49, bukan 64. Huruf bawaan iPhone dan Android 14 juga begitu. Tanpa ini,
/// judul yang sudah besar patah di tengah kata.
class YbTextScaler extends TextScaler {
  const YbTextScaler(this.phone);

  /// Skala dari pengaturan HP.
  final TextScaler phone;

  static const _body = 17.0;

  @override
  double scale(double fontSize) {
    final wanted = phone.scale(fontSize);
    final added = phone.scale(_body) - _body;
    return fontSize <= _body || added <= 0
        ? wanted
        : math.min(wanted, fontSize + added);
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => phone.textScaleFactor;

  @override
  bool operator ==(Object other) =>
      other is YbTextScaler && other.phone == phone;

  @override
  int get hashCode => phone.hashCode;
}

/// [size] yang ikut membesar bersama tulisan isi, untuk lebar kolom atau
/// tinggi kotak yang memuat tulisan. Jangan memakai `textScaler.scale(180)`:
/// itu dianggap huruf berukuran 180, yang hampir tidak dibesarkan.
double ybWithText(BuildContext context, double size) =>
    size * MediaQuery.textScalerOf(context).scale(15) / 15;

/// Layar kecil, atau huruf HP yang dibesarkan, sampai isi baris tidak muat
/// berdampingan. Isi sampingnya lalu turun ke bawah tulisan.
bool ybCompact(BuildContext context) => _room(context) < 280;

/// Huruf HP yang dibesarkan sekitar dua kali. Kolom dan tombol yang biasanya
/// bersebelahan disusun ke bawah, supaya katanya tidak patah.
bool ybStacked(BuildContext context) => _room(context) < 220;

/// Layar yang agak sempit: HP kecil atau tulisan sedang besar. Nama dan harga
/// atau nama dan jam tidak lagi muat bersebelahan.
bool ybNarrow(BuildContext context) => _room(context) < 300;

double _room(BuildContext context) =>
    MediaQuery.sizeOf(context).width /
    MediaQuery.textScalerOf(context).scale(1);

/// Ukuran huruf (piksel layar, sudah mengikuti ukuran teks HP) yang membuat
/// semua [texts] muat dalam [width], paling kecil [min].
///
/// Dipakai juga untuk pilihan segmen dan kepala tabel, supaya semua tulisan
/// yang bersebelahan tetap sama besar.
double ybFitSize(
  BuildContext context,
  Iterable<String> texts,
  TextStyle style,
  double width, {
  required double min,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  final real = DefaultTextStyle.of(context).style.merge(style);
  final size = scaler.scale(real.fontSize!);
  if (!width.isFinite) return size;
  // Jarak antarhuruf tidak ikut mengecil bersama hurufnya.
  final gap = real.letterSpacing ?? 0;
  var ratio = 1.0;
  for (final text in texts) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: real),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final letters = painter.width - gap * text.length;
    if (painter.width > width && letters > 0) {
      ratio = math.min(ratio, (width - 0.5 - gap * text.length) / letters);
    }
    painter.dispose();
  }
  return math.min(size, math.max(min, size * ratio));
}

/// Lebar kata terpanjang di [texts], dalam piksel layar dan mengikuti ukuran
/// teks HP. Untuk memilih antara berdampingan dan bersusun, supaya tidak ada
/// kata yang patah di tengah.
double ybWordWidth(
  BuildContext context,
  Iterable<String> texts,
  TextStyle style,
) {
  final real = DefaultTextStyle.of(context).style.merge(style);
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );
  var widest = 0.0;
  for (final text in texts) {
    painter
      ..text = TextSpan(text: text, style: real)
      ..layout();
    widest = math.max(widest, painter.minIntrinsicWidth);
  }
  painter.dispose();
  return widest;
}

/// Ukuran huruf (piksel layar) yang membuat seluruh [text] muat dalam
/// [maxLines] baris selebar [width]. Mulai dari [from], paling kecil [min].
double ybFitLines(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  required int maxLines,
  required double from,
  required double min,
}) {
  final real = DefaultTextStyle.of(context).style.merge(style);
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    maxLines: maxLines,
  );
  bool fits(double size) {
    painter
      ..text = TextSpan(
        text: text,
        style: real.copyWith(fontSize: size),
      )
      ..layout(maxWidth: width);
    return !painter.didExceedMaxLines;
  }

  var size = from;
  while (size > min && !fits(size)) {
    size = math.max(min, size - 0.5);
  }
  painter.dispose();
  return size;
}

/// Tulisan tombol: satu baris, mengecil kalau tombolnya sempit. Untuk tulisan
/// yang tetap dan pendek; judul yang bisa panjang memakai [YbFitText].
class YbFitLabel extends StatelessWidget {
  const YbFitLabel(this.text, {super.key, this.style});

  final String text;

  /// Null: gaya tulisan tombolnya.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, style: style, softWrap: false),
  );
}

/// Judul yang mengecil sedikit kalau tidak muat, paling kecil [minSize].
///
/// Seluruh tulisannya dibuat muat dalam [maxLines] baris tanpa kata yang patah
/// di tengah ("Memb/er"), baru dipotong kalau masih kepanjangan.
///
/// Tidak bisa dipakai di dalam `IntrinsicHeight` (misalnya isi tiket).
class YbFitText extends StatelessWidget {
  const YbFitText(
    this.text, {
    super.key,
    required this.style,
    required this.minSize,
    this.maxLines = 1,
    this.textAlign,
    this.semanticsLabel,
  });

  final String text;
  final TextStyle style;
  final double minSize;
  final int maxLines;
  final TextAlign? textAlign;

  /// Yang dibaca pembaca layar, kalau beda dari [text].
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      var size = ybFitSize(
        context,
        maxLines == 1 ? [text] : text.split(RegExp(r'\s+')),
        style,
        box.maxWidth,
        min: minSize,
      );
      if (maxLines > 1 && box.hasBoundedWidth) {
        size = ybFitLines(
          context,
          text,
          style,
          box.maxWidth,
          maxLines: maxLines,
          from: size,
          min: minSize,
        );
      }
      return Text(
        text,
        semanticsLabel: semanticsLabel,
        style: style.copyWith(fontSize: size),
        textScaler: TextScaler.noScaling,
        maxLines: maxLines,
        textAlign: textAlign,
        overflow: TextOverflow.ellipsis,
      );
    },
  );
}

/// Tulisan yang sebisanya satu baris: mengecil sedikit kalau hampir muat. Di
/// layar sempit atau huruf besar, turun baris dengan ukuran semula. Tidak
/// pernah terpotong, jadi cocok untuk tanggal dan jam.
///
/// Tidak bisa dipakai di dalam `IntrinsicHeight`, sama seperti [YbFitText].
class YbOneLine extends StatelessWidget {
  const YbOneLine(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final full = MediaQuery.textScalerOf(context).scale(style.fontSize!);
      final size = ybFitSize(context, [text], style, box.maxWidth, min: 0);
      if (size < full * 0.88) {
        // "19.00–21.00" tidak dipatahkan di tengah.
        return Text(
          text.replaceAll('–', '\u2060–\u2060'),
          semanticsLabel: text,
          style: style,
        );
      }
      return Text(
        text,
        style: style.copyWith(fontSize: size),
        textScaler: TextScaler.noScaling,
        softWrap: false,
      );
    },
  );
}
