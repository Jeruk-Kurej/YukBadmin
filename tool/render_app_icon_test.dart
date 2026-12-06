// Menggambar ikon app dari logo YukBadmin (YbLogoMark) ke PNG 1024×1024.
// Bukan tes biasa; jalankan saat logo atau ikon berubah:
//
//   ICON_OUT=/folder/tujuan flutter test tool/render_app_icon_test.dart
//
// Hasil: icon-night.png (latar biru malam) dan icon-light.png (latar
// terang). Ukuran lain untuk iOS dan Android dibuat dari file 1024 itu.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';

void main() {
  final out = Platform.environment['ICON_OUT'];

  Future<void> render(
    WidgetTester tester, {
    required String name,
    required Color background,
    required bool onDark,
  }) async {
    final key = GlobalKey();
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: background,
            child: Center(
              // Logo 64 % lebar ikon: aman dari sudut membulat iOS dan
              // masker bulat Android.
              child: YbLogoMark(width: 1024 * 0.64, onDark: onDark),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('gambar ikon app', (tester) async {
    YbColors.use(Brightness.light);
    await render(
      tester,
      name: 'icon-night',
      background: YbColors.night,
      onDark: true,
    );
    await render(
      tester,
      name: 'icon-light',
      background: YbColors.bg,
      onDark: false,
    );
  }, skip: out == null); // Lewati kalau ICON_OUT kosong.
}
